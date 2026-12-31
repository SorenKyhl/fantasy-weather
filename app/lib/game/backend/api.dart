import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'source.dart';

/// A call to the API that failed, in the API's own error contract
/// (backend/docs/flutter-contract.md): [code] is stable, [userMessage] can
/// be shown as it is, and [ref] is what support asks for.
class ApiFailure implements Exception {
  const ApiFailure({
    required this.code,
    required this.userMessage,
    required this.ref,
    required this.status,
    required this.route,
  });

  final String code, userMessage, ref, route;

  /// 0 when no answer came.
  final int status;

  /// The sign-in is gone and a new token did not help.
  bool get signedOut => code == 'auth/invalid_token';

  /// The person must sign in with Google first.
  bool get needsGoogle => code == 'auth/google_required';

  @override
  String toString() => 'ApiFailure($code, $status, $ref, $route)';
}

/// "C-" and 8 characters: the reference of a problem that the app found.
String clientRef([math.Random? random]) {
  const letters = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  final from = random ?? math.Random.secure();
  return 'C-${[for (var i = 0; i < 8; i++) letters[from.nextInt(letters.length)]].join()}';
}

const _answerSeconds = 15;
const _patience = Duration(seconds: _answerSeconds);

/// fs-api: every change to a league goes through it. JSON in, JSON out.
class ApiClient {
  ApiClient({
    required this.base,
    required this.token,
    http.Client? client,
    this.onFailure,
    this.headers,
  }) : _client = client ?? http.Client();

  /// "http://127.0.0.1:8090".
  final Uri base;

  /// The Firebase ID token. [fresh] asks for a new one.
  final Future<String?> Function({bool fresh}) token;
  final http.Client _client;

  /// What every call says about the app: its session and its build (the
  /// contract's "Headers on every call"). The tracker gives them.
  Map<String, String> Function()? headers;

  /// Every failure, for the tracker.
  final void Function(ApiFailure failure)? onFailure;

  /// With [as], the call goes out with that ID token and no other: for a
  /// record that must not go out as another person.
  Future<Map<String, dynamic>> post(String route, [Object? body, String? as]) =>
      _send('POST', route, body, as: as);

  Future<Map<String, dynamic>> delete(String route) =>
      _send('DELETE', route, null);

  Future<Map<String, dynamic>> put(String route, Object body) =>
      _send('PUT', route, body);

  Future<Map<String, dynamic>> _send(
    String method,
    String route,
    Object? body, {
    bool again = false,
    String? as,
  }) async {
    final http.Response answer;
    final String? id;
    try {
      id = as ?? await token(fresh: again);
    } on AccountGone {
      throw _failed(
        ApiFailure(
          code: 'auth/invalid_token',
          userMessage: 'Sign in again to continue.',
          ref: clientRef(),
          status: 401,
          route: '$method $route',
        ),
      );
    } on Offline {
      throw _failed(_noAnswer('$method $route'));
    } on Exception {
      // The server refused the token that the phone had, and no new one
      // can be had for a reason that is not the connection: the sign-in
      // is gone. Before the server said so, it is only no answer.
      throw _failed(
        again
            ? ApiFailure(
                code: 'auth/invalid_token',
                userMessage: 'Sign in again to continue.',
                ref: clientRef(),
                status: 401,
                route: '$method $route',
              )
            : _noAnswer('$method $route'),
      );
    }
    try {
      final request = http.Request(method, base.resolve(route));
      request.headers.addAll(headers?.call() ?? const {});
      if (id != null) request.headers['Authorization'] = 'Bearer $id';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      answer = await http.Response.fromStream(
        await _client.send(request).timeout(_patience),
      );
    } on Exception {
      throw _failed(_noAnswer('$method $route'));
    }
    Map<String, dynamic> json = const {};
    try {
      // The API answers in UTF-8, whatever the header says.
      if (jsonDecode(utf8.decode(answer.bodyBytes))
          case final Map<String, dynamic> map) {
        json = map;
      }
    } on FormatException {
      // Not JSON: the status alone decides.
    }
    if (answer.statusCode < 400) return json;
    final code = json['code'] as String? ?? 'server/internal';
    // An expired token: a new one, and one more try.
    if (code == 'auth/invalid_token' && !again && as == null) {
      return _send(method, route, body, again: true);
    }
    throw _failed(
      ApiFailure(
        code: code,
        userMessage: json['userMessage'] as String? ?? 'Something went wrong.',
        ref: json['ref'] as String? ?? clientRef(),
        status: answer.statusCode,
        route: '$method $route',
      ),
    );
  }

  static ApiFailure _noAnswer(String route) => ApiFailure(
    code: 'client/no_answer',
    userMessage: noAnswer,
    ref: clientRef(),
    status: 0,
    route: route,
  );

  /// What a person reads when the server gave no answer.
  static const noAnswer = 'Couldn’t reach the server. Check the connection.';

  ApiFailure _failed(ApiFailure failure) {
    onFailure?.call(failure);
    return failure;
  }

  void close() => _client.close();
}

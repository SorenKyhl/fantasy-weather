import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'source.dart';

/// Where the backend is. The one place that knows a project or a port.
class BackendConfig {
  const BackendConfig({
    required this.api,
    required this.options,
    this.emulatorHost,
    this.googleClientId,
  });

  /// The emulators of `make dev` in backend/, on [host]: 127.0.0.1 for a
  /// simulator, the Mac's address for a phone on the same Wi-Fi.
  factory BackendConfig.emulator(String host) => BackendConfig(
    api: Uri.parse('http://$host:$_apiPort'),
    emulatorHost: host,
    options: const FirebaseOptions(
      // Not a key: the emulators check nothing, and the iOS SDK only wants
      // 39 characters that start with A.
      apiKey: 'A00000-emulator-only-not-a-key-00000000',
      appId: '1:1234567890:ios:0123456789abcdef',
      messagingSenderId: '1234567890',
      projectId: 'demo-fantasy-snowfall',
    ),
  );

  static const _apiPort = 8090, _firestorePort = 8188, _authPort = 9199;

  /// The dev project, `fantasy-snowfall-dev`. Its Firebase settings come
  /// from the build (`--dart-define=FIREBASE_API_KEY=…` and the three
  /// beside it, read from the project's GoogleService-Info.plist by the
  /// build script), so no key is in the repository. With none given, the
  /// app's own plist is used, if the project has one.
  static final dev = BackendConfig(
    api: Uri.parse('https://fs-api-fppwffcgxa-uc.a.run.app'),
    options: const String.fromEnvironment('FIREBASE_API_KEY').isEmpty
        ? null
        : const FirebaseOptions(
            apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
            appId: String.fromEnvironment('FIREBASE_APP_ID'),
            messagingSenderId: String.fromEnvironment('FIREBASE_SENDER_ID'),
            projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
            iosBundleId: String.fromEnvironment('FIREBASE_BUNDLE_ID'),
          ),
    // The client id of the project's iOS app. Without it the project has
    // no Google sign-in yet.
    googleClientId: const String.fromEnvironment('GOOGLE_CLIENT_ID').isEmpty
        ? null
        : const String.fromEnvironment('GOOGLE_CLIENT_ID'),
  );

  /// Set at build time: `--dart-define=BACKEND_EMULATOR=127.0.0.1` for the
  /// emulators, `--dart-define=BACKEND=dev` for the dev project. Null runs
  /// the app on its bundled sample league, with no network.
  static BackendConfig? get fromBuild {
    const host = String.fromEnvironment('BACKEND_EMULATOR');
    if (emulatorBuild) return BackendConfig.emulator(host);
    return const String.fromEnvironment('BACKEND') == 'dev' ? dev : null;
  }

  /// True only in a build for the emulators. A constant of the build: the
  /// compiler leaves everything behind it out of every other build, so
  /// no test person and no emulator setting is in a build for people.
  static const emulatorBuild = String.fromEnvironment('BACKEND_EMULATOR') != '';

  final Uri api;

  /// Null takes the settings of the app's own plist.
  final FirebaseOptions? options;
  final String? emulatorHost, googleClientId;
}

/// The Firebase SDK behind [BackendSource]. The only file that imports it,
/// for iOS now and for Android later.
class FirebaseSource implements BackendSource {
  FirebaseSource._(this.config);

  static Future<FirebaseSource> start(BackendConfig config) async {
    await Firebase.initializeApp(options: config.options);
    final host = config.emulatorHost;
    if (BackendConfig.emulatorBuild && host != null) {
      FirebaseFirestore.instance.useFirestoreEmulator(
        host,
        BackendConfig._firestorePort,
      );
      await FirebaseAuth.instance.useAuthEmulator(
        host,
        BackendConfig._authPort,
      );
    }
    return FirebaseSource._(config);
  }

  final BackendConfig config;
  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _store => FirebaseFirestore.instance;
  bool _google = false;

  @override
  Stream<Account?> account() => _auth.userChanges().map(
    (user) => user == null
        ? null
        : Account(
            uid: user.uid,
            anonymous: user.isAnonymous,
            password:
                user.providerData.isNotEmpty &&
                user.providerData.every(
                  (provider) => provider.providerId == 'password',
                ),
            // A linked account keeps its name with its provider.
            name:
                user.displayName ??
                user.providerData
                    .map((provider) => provider.displayName)
                    .whereType<String>()
                    .firstOrNull,
            photo:
                user.photoURL ??
                user.providerData
                    .map((provider) => provider.photoURL)
                    .whereType<String>()
                    .firstOrNull,
          ),
  );

  @override
  Future<String?> token({bool fresh = false}) async {
    try {
      return await _auth.currentUser?.getIdToken(fresh);
    } on FirebaseAuthException catch (error) {
      // A lost connection says nothing about the account.
      if (error.code == 'network-request-failed') throw const Offline();
      // These say that the account itself is gone. The SDK reports some
      // of them only in the message of an "internal" error.
      const gone = {
        'user-not-found',
        'user-disabled',
        'user-token-expired',
        'invalid-user-token',
      };
      final said = '${error.code} ${error.message}'.toUpperCase();
      if (gone.contains(error.code) ||
          said.contains('USER_NOT_FOUND') ||
          said.contains('USER_DISABLED') ||
          said.contains('TOKEN_EXPIRED') ||
          said.contains('INVALID_REFRESH_TOKEN')) {
        throw const AccountGone();
      }
      rethrow;
    }
  }

  @override
  Future<void> signInAnonymously() => _auth.signInAnonymously();

  @override
  Future<bool> signInWithGoogle() async {
    // The Auth emulator takes a Google token that nobody signed: a test
    // person, with no Google account and no network.
    if (BackendConfig.emulatorBuild && config.emulatorHost != null) {
      final sub = DateTime.now().microsecondsSinceEpoch;
      return _withGoogle(
        GoogleAuthProvider.credential(
          idToken:
              '{"sub":"$sub","email":"player$sub@example.test",'
              '"email_verified":true,"name":"Test Player"}',
        ),
      );
    }
    final GoogleSignInAccount person;
    try {
      if (!_google) {
        await GoogleSignIn.instance.initialize(clientId: config.googleClientId);
        _google = true;
      }
      person = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return false;
      rethrow;
    }
    return _withGoogle(
      GoogleAuthProvider.credential(idToken: person.authentication.idToken),
    );
  }

  Future<bool> _withGoogle(OAuthCredential credential) async {
    final user = _auth.currentUser;
    if (user != null && user.isAnonymous) {
      try {
        // The same uid: what the person looked at stays theirs.
        await user.linkWithCredential(credential);
        return true;
      } on FirebaseAuthException catch (error) {
        // This Google account has an account already: sign in to it.
        if (error.code != 'credential-already-in-use') rethrow;
      }
    }
    await _auth.signInWithCredential(credential);
    return true;
  }

  @override
  Future<void> signInWithEmail(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email, password: password);

  @override
  Future<void> signOut() async {
    // Google's own sign-out too, so the next sign-in offers the choice of
    // an account and does not take the last one.
    if (_google) {
      try {
        await GoogleSignIn.instance.signOut();
      } on Exception {
        // The app's own sign-out is what counts.
      }
    }
    await _auth.signOut();
  }

  /// A Timestamp is a [DateTime] for the game.
  static Object? _plain(Object? value) => switch (value) {
    Timestamp() => value.toDate().toUtc(),
    // A picture: its bytes.
    Blob() => value.bytes,
    Map() => {
      for (final entry in value.entries)
        entry.key as String: _plain(entry.value),
    },
    List() => [for (final item in value) _plain(item)],
    _ => value,
  };

  static Map<String, dynamic> _fields(Map<String, dynamic> data) =>
      _plain(data)! as Map<String, dynamic>;

  static List<Doc> _docs(QuerySnapshot<Map<String, dynamic>> found) => [
    for (final doc in found.docs) (id: doc.id, data: _fields(doc.data())),
  ];

  @override
  Stream<Map<String, dynamic>?> document(String path) => _store
      .doc(path)
      .snapshots()
      .map((doc) => doc.data() == null ? null : _fields(doc.data()!));

  @override
  Stream<List<Doc>> collection(String path) =>
      _store.collection(path).snapshots().map(_docs);

  @override
  Future<Map<String, dynamic>?> getDocument(String path) async {
    final doc = await _store.doc(path).get();
    return doc.data() == null ? null : _fields(doc.data()!);
  }

  @override
  Future<List<Doc>> getCollection(String path) async =>
      _docs(await _store.collection(path).get());

  @override
  Stream<List<Map<String, dynamic>>> readings(
    String city,
    String first,
    String last,
  ) => _store
      .collection('cities/$city/readings')
      .where('date', isGreaterThanOrEqualTo: first)
      .where('date', isLessThanOrEqualTo: last)
      .snapshots()
      .map((found) => [for (final doc in _docs(found)) doc.data]);
}

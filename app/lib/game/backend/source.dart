import 'dart:async';

/// One document: its id and its fields. A Timestamp is a [DateTime] here.
typedef Doc = ({String id, Map<String, dynamic> data});

/// Who uses the app now.
class Account {
  const Account({
    required this.uid,
    required this.anonymous,
    this.password = false,
    this.name,
    this.photo,
  });

  final String uid;

  /// A look around with no sign-in: it reads the sample league and can
  /// neither start nor join a league.
  final bool anonymous;

  /// Signed in with an email and a password: a test account.
  final bool password;

  /// How the person signed in, as the backend's events name it.
  String get provider => anonymous
      ? 'anonymous'
      : password
      ? 'password'
      : 'google';
  final String? name, photo;
}

/// The account that the phone kept is gone on the backend, or its sign-in
/// can never be renewed. Not thrown for a lost connection.
class AccountGone implements Exception {
  const AccountGone();
}

/// No connection: the request never reached the backend. It says nothing
/// about the account.
class Offline implements Exception {
  const Offline();
}

/// What the app reads from the backend and how it signs in, with no word
/// about Firebase. The game depends on this, so tests run on plain maps and
/// one file holds the Firebase SDK (firebase_source.dart).
abstract interface class BackendSource {
  /// The account now, then each change. Null when nobody is signed in.
  Stream<Account?> account();

  /// The ID token for a call to the API. [fresh] asks for a new one.
  /// Throws [AccountGone] when the account no longer exists, and
  /// [Offline] when there is no connection.
  Future<String?> token({bool fresh = false});

  Future<void> signInAnonymously();

  /// Links the anonymous account to Google, or signs in with Google. False
  /// when the person closed the sheet.
  Future<bool> signInWithGoogle();

  /// Debug builds and the emulators only.
  Future<void> signInWithEmail(String email, String password);
  Future<void> signOut();

  /// One document, then each change. Null while it does not exist.
  Stream<Map<String, dynamic>?> document(String path);

  /// Every document of a collection, then each change.
  Stream<List<Doc>> collection(String path);
  Future<Map<String, dynamic>?> getDocument(String path);
  Future<List<Doc>> getCollection(String path);

  /// One city's daily reports from [first] to [last] (ISO dates), then
  /// each change.
  Stream<List<Map<String, dynamic>>> readings(
    String city,
    String first,
    String last,
  );
}

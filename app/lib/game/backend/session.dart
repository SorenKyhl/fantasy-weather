import '../repository.dart';
import 'api.dart';
import 'backend_repository.dart';
import 'firebase_source.dart';
import 'source.dart';

/// The sample league on the backend, which anyone may read.
const sampleLeagueId = 'fisher-hall';

/// Starts the backend and opens the person's league: their first league,
/// or the sample league for a look around. With no account yet, the app
/// signs in with no name, as the contract says.
Future<LeagueRepository> openBackend(BackendConfig config) async {
  final BackendSource source = await FirebaseSource.start(config);
  var account = await source.account().first;
  // Debug builds and agents only: an account of the emulators' seed.
  const email = String.fromEnvironment('BACKEND_EMAIL');
  const password = String.fromEnvironment('BACKEND_PASSWORD');
  if (email.isNotEmpty && (account == null || account.anonymous)) {
    await source.signInWithEmail(email, password);
    account = await source.account().first;
  } else if (account == null) {
    await source.signInAnonymously();
    account = await source.account().first;
  }
  final mine =
      (await source.getDocument('users/${account!.uid}'))?['leagues']
          as Map<String, dynamic>?;
  final first = mine?.entries.firstOrNull;
  return BackendLeagueRepository(
    source: source,
    api: ApiClient(base: config.api, token: source.token),
    leagueId: first?.key ?? sampleLeagueId,
    // A look around shows the sample league as its first team.
    myTeam:
        (first?.value as Map<String, dynamic>?)?['team_id'] as String? ??
        'team-1',
    seen: SeenResults.onDevice(),
  );
}

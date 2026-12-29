# fs-api: the Fantasy Snowfall backend

One Fastify service on Firebase Auth and Firestore. It runs on the Firebase emulators on this Mac. No cloud project exists yet.

```
make dev        # emulators + API + the sample league "Fisher Hall"
make test       # lint, typecheck, unit tests, emulator tests
make dev-stop
```

| Read | For |
| --- | --- |
| [docs/architecture.md](docs/architecture.md) | How it fits together, and what changed from the proposal |
| [docs/data-model.md](docs/data-model.md) | Every Firestore document |
| [docs/events.md](docs/events.md) | Every event and log line |
| [docs/runbook.md](docs/runbook.md) | How to run it and how to find an error by its ref |
| [docs/flutter-contract.md](docs/flutter-contract.md) | What the app calls, reads and tracks |
| [docs/deploy.md](docs/deploy.md) | The steps Michael must approve before anything reaches the cloud. Nothing there has been run. |

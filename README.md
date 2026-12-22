# Fieldnote

Log shop visits on Android or iOS without waiting for a network connection. The journal shows today's visits in local time. The queue covers all dates.

## What the app does

- **Today’s visits** shows each shop, outcome, note, local visit time and sync status, newest first.
- **Log a visit** requires a shop name and an outcome. The note is optional. Saving commits to SQLite before returning to the journal.
- **Recovery** keeps unsent visits on the phone across restarts. An unavailable endpoint does not prevent another visit from being saved.

## Run

Use Flutter 3.38.5 with one configured Android device, emulator or iOS simulator. From the project root run

```sh
flutter run
```

No credentials or backend are required. Use sample data only.

## Try offline recovery

1. Enable **Simulate offline**, select **Log visit**, enter a shop, choose an outcome and optionally add a note. Tap **Save visit**. The new visit appears as **Pending**.
2. Disable the switch. The local endpoint acknowledges the visit and the badge changes to **Synced**. Airplane mode does not affect this in-process demo.
3. Save another visit offline. Once it appears, terminate and reopen the app. The switch defaults to online and pending rows are retried.

## How it works

- [Composition](lib/core/visits_feature.dart) injects storage and upload behavior. [VisitsCubit](lib/features/visits/presentation/visits_cubit.dart) publishes immutable snapshots, discards stale reads and refreshes at local midnight and on resume.
- [Domain](lib/features/visits/domain) defines validation, retry timing and separate journal and outbox contracts. Widgets have no SQL or transport dependencies.
- [SQLite](lib/features/visits/data/sqlite_visits.dart) inserts the visit and pending flag in one statement. The row is the outbox entry. A transaction reads today's rows and all-day queue counts consistently.
- [SyncQueue](lib/features/visits/data/sync_queue.dart) shares one active drain across requests. It scans in ID order in pages of 32. Failed rows remain eligible for later runs without blocking the next page.

A five-second timeout or I/O failure leaves the visit pending. While active, the app retries with jitter in the upper 20% of windows capped at 15, 30, 60 and then 120 seconds. Manual retry and resume can trigger earlier attempts. The simulation switch pauses automatic uploads. A permanent rejection requires **Retry rejected visits**, which requeues rejected rows across all dates. The default stub accepts all online visits. Tests inject rejection and timeout responses.

## Trade-offs

The stub stores acknowledged IDs in memory. A synced badge records an acknowledgement, not a remote backup. A timeout cannot cancel a remote commit. Replaying the same SQLite ID is safe within this one-device simulation. For production, assign a globally unique ID on insert and enforce uniqueness on the server.

The app loads one day of visits into memory. There is no background worker or app-level database encryption. Unsaved form input survives a failed write but not process termination.

## Checks

Host tests use temporary SQLite files. Linux hosts need libsqlite3-dev.

```sh
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test --coverage
flutter build apk --debug
```

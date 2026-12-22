import 'dart:async';
import 'dart:math';

import 'package:bloc/bloc.dart';

import '../domain/retry.dart';
import '../domain/visit.dart';

enum VisitPhase { loading, ready, syncing, failed }

class VisitsState {
  final Journal? journal;
  final bool offline;
  final VisitPhase phase;
  const VisitsState({
    required this.offline,
    this.journal,
    this.phase = VisitPhase.loading,
  });
  List<Visit>? get visits => journal?.visits;
  int get pending => journal?.pending ?? 0;
  int get rejected => journal?.rejected ?? 0;
  bool get busy => phase == VisitPhase.syncing;
  bool get failed => phase == VisitPhase.failed;
  String get status => switch (phase) {
    VisitPhase.failed => 'Refresh failed. Check storage and retry.',
    VisitPhase.loading => 'Opening…',
    VisitPhase.syncing => 'Syncing…',
    VisitPhase.ready when pending > 0 => '$pending pending across all days',
    VisitPhase.ready when rejected > 0 => 'Sync needs attention',
    VisitPhase.ready => 'All caught up',
  };
}

class VisitsCubit extends Cubit<VisitsState> {
  final VisitRepository repository;
  final Future<void> Function() drain;
  final DemoConnection connection;
  final DateTime Function() clock;
  final double Function() _sample;
  VisitsCubit(
    this.repository,
    this.drain,
    this.connection, {
    this.clock = DateTime.now,
    double Function()? sample,
  }) : _sample = sample ?? Random().nextDouble,
       super(VisitsState(offline: connection.offline));

  Timer? _retry;
  Timer? _midnight;
  int _revision = 0;
  int _attempt = 0;
  bool _paused = false;

  Future<void> save(String shop, String outcome, String note) async {
    await repository.add(shop, outcome, note, clock());
    // Returning after commit prevents a network failure from triggering a duplicate save.
    unawaited(refresh());
  }

  void simulateOffline(bool value) {
    connection.offline = value;
    emit(
      VisitsState(offline: value, journal: state.journal, phase: state.phase),
    );
    unawaited(refresh());
  }

  void pause() {
    _paused = true;
    _retry?.cancel();
    _midnight?.cancel();
  }

  void resume() {
    _paused = false;
    unawaited(refresh());
  }

  void _schedule() {
    if (_paused || isClosed) return;
    _retry?.cancel();
    if ((state.pending > 0 && !state.offline) || state.failed) {
      _retry = Timer(retryDelay(_attempt++, sample: _sample()), refresh);
    } else {
      _attempt = 0;
    }
    _midnight?.cancel();
    final now = clock();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      refresh,
    );
  }

  Future<void> retryRejected() => refresh(includeRejected: true);

  Future<void> refresh({bool includeRejected = false}) async {
    if (isClosed) return;
    _retry?.cancel();
    final revision = ++_revision;
    bool current() => !isClosed && revision == _revision;
    try {
      if (includeRejected) await repository.retryRejected();
      final snapshot = await repository.journal(clock());
      if (!current()) return;
      final send = snapshot.pending > 0 && !connection.offline && !_paused;
      emit(
        VisitsState(
          journal: snapshot,
          offline: connection.offline,
          phase: send ? VisitPhase.syncing : VisitPhase.ready,
        ),
      );
      if (!send) return;
      await drain();
      if (!current()) return;
      final updated = await repository.journal(clock());
      if (current()) {
        emit(
          VisitsState(
            journal: updated,
            offline: connection.offline,
            phase: VisitPhase.ready,
          ),
        );
      }
    } on Exception {
      if (current()) {
        emit(
          VisitsState(
            journal: state.journal,
            offline: connection.offline,
            phase: VisitPhase.failed,
          ),
        );
      }
    } finally {
      if (current()) _schedule();
    }
  }

  @override
  Future<void> close() {
    pause();
    _revision++;
    return super.close();
  }
}

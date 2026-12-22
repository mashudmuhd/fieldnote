import 'dart:async';

import 'package:fieldnote/features/visits/domain/retry.dart';
import 'package:fieldnote/features/visits/domain/visit.dart';
import 'package:fieldnote/features/visits/presentation/visits_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

final day = DateTime(2026, 12, 18, 9);
final visit = (
  id: 1,
  shop: 'Maple',
  outcome: 'Closed',
  note: '',
  time: day,
  delivery: Delivery.pending,
);

class MemoryVisits implements VisitRepository, DemoConnection {
  @override
  bool offline = false;
  int count = 0;
  Future<List<Visit>> Function() read = () async => [visit];
  @override
  Future<Journal> journal(DateTime now) async => (
    visits: List<Visit>.unmodifiable(await read()),
    pending: count,
    rejected: 0,
  );
  @override
  Future<void> retryRejected() async {}
  @override
  Future<int> add(
    String shop,
    String outcome,
    String note,
    DateTime now,
  ) async => ++count;
}

void main() {
  late MemoryVisits repo;
  late VisitsCubit cubit;
  late Completer<void> upload;
  setUp(() {
    repo = MemoryVisits();
    upload = Completer<void>();
    cubit = VisitsCubit(
      repo,
      () async {
        await upload.future;
        repo.count = 0;
      },
      repo,
      clock: () => day,
    );
  });
  tearDown(() async {
    if (!cubit.isClosed) await cubit.close();
  });
  test(
    'emits local results before the acknowledgement and then clears pending',
    () async {
      final phases = <VisitPhase>[];
      final sub = cubit.stream.listen((s) => phases.add(s.phase));
      await cubit.save('Maple', 'Closed', '');
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.pending, 1);
      expect(cubit.state.busy, isTrue);
      upload.complete();
      await Future<void>.delayed(Duration.zero);
      expect(phases, [VisitPhase.syncing, VisitPhase.ready]);
      expect(cubit.state.pending, 0);
      await sub.cancel();
    },
  );
  test('older read cannot overwrite a newer result', () async {
    final gate = Completer<List<Visit>>();
    repo.read = () => gate.future;
    final first = cubit.refresh();
    repo.read = () async => [visit];
    await cubit.refresh();
    gate.complete([]);
    await first;
    expect(cubit.state.visits, [visit]);
  });
  test('failure keeps the last good state and manual retry recovers', () async {
    await cubit.refresh();
    repo.read = () async => throw Exception('storage unavailable');
    await cubit.refresh();
    expect(cubit.state.failed, isTrue);
    expect(cubit.state.visits, [visit]);
    repo.read = () async => [];
    await cubit.refresh();
    expect(cubit.state.phase, VisitPhase.ready);
    expect(cubit.state.visits, isEmpty);
  });
  test('closing during a pending read discards the result', () async {
    final gate = Completer<List<Visit>>();
    repo.read = () => gate.future;
    final reading = cubit.refresh();
    await cubit.close();
    gate.complete([visit]);
    await reading;
    expect(cubit.state.phase, VisitPhase.loading);
  });
  test('retry delay increases and is capped at two minutes', () {
    expect(List.generate(6, (i) => retryDelay(i).inSeconds), [
      15,
      30,
      60,
      120,
      120,
      120,
    ]);
  });
  test('paused refresh saves locally and resume drains pending work', () async {
    cubit.pause();
    await cubit.save('Maple', 'Closed', '');
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.pending, 1);
    expect(cubit.state.busy, isFalse);
    cubit.resume();
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.busy, isTrue);
    upload.complete();
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.pending, 0);
  });
  test('published snapshots cannot be modified by the view', () async {
    await cubit.refresh();
    expect(() => cubit.state.visits!.clear(), throwsUnsupportedError);
  });
}

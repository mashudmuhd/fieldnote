import 'dart:async';
import 'dart:io';

import 'package:fieldnote/core/failure.dart';
import 'package:fieldnote/core/visits_feature.dart';
import 'package:fieldnote/features/visits/data/demo_server.dart';
import 'package:fieldnote/features/visits/data/sqlite_visits.dart';
import 'package:fieldnote/features/visits/data/sync_queue.dart';
import 'package:fieldnote/features/visits/domain/visit.dart';
import 'package:fieldnote/features/visits/presentation/visit_form.dart';
import 'package:fieldnote/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final factory = createDatabaseFactoryFfi(noIsolate: true);
  final day = DateTime(2026, 12, 18);
  late SqliteVisits store;
  late Directory dir;
  Future<SqliteVisits> open() =>
      SqliteVisits.open(factory, '${dir.path}/test.db');
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    store = await open();
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  test(
    'rejection survives restart, only an explicit retry requeues it',
    () async {
      final id = await store.add('A', 'Closed', '', day);
      await store.add('B', 'Closed', '', day);
      await SyncQueue(store, (v) async {
        if (v.id == id) throw Failure.rejected;
      }).drain();
      await store.close();
      store = await open();
      final snapshot = await store.journal(day);
      expect(snapshot.rejected, 1);
      expect(snapshot.pending, 0);
      expect(snapshot.visits.last.delivery, Delivery.rejected);
      final calls = <int>[];
      final queue = SyncQueue(store, (v) async {
        calls.add(v.id);
      });
      await queue.drain();
      expect(calls, isEmpty);
      await store.retryRejected();
      await queue.drain();
      expect(calls, [id]);
      expect((await store.journal(day)).rejected, 0);
    },
  );

  test(
    'overlapping requests cannot immediately repeat a failed send',
    () async {
      await store.add('A', 'Closed', '', day);
      var calls = 0;
      final entered = Completer<void>();
      final gate = Completer<void>();
      final queue = SyncQueue(store, (v) async {
        calls++;
        if (!entered.isCompleted) entered.complete();
        await gate.future;
        throw const SocketException('offline');
      });
      final first = queue.drain();
      await entered.future;
      final second = queue.drain();
      gate.complete();
      await Future.wait([first, second]);
      expect(calls, 1);
      expect((await store.journal(day)).pending, 1);
    },
  );

  test('a failed first page cannot starve later visits', () async {
    for (var i = 0; i < 35; i++) {
      await store.add('Shop $i', 'Closed', '', day);
    }
    var requests = 0;
    await SyncQueue(store, (v) async {
      if (++requests <= 32) throw TimeoutException('timeout');
    }).drain();
    expect(requests, 35);
    expect((await store.journal(day)).pending, 32);
  });

  testWidgets('manual retry recovers a rejected visit', (t) async {
    await t.runAsync(() async {
      final id = await store.add('Main Road', 'Closed', '', DateTime.now());
      await store.mark(id, Delivery.rejected);
    });
    await t.pumpWidget(MaterialApp(home: visitsFeature(store, DemoServer())));
    await t.pumpAndSettle();
    expect(find.text('Rejected'), findsOneWidget);
    await t.tap(find.text('Retry rejected visits'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.text('Synced'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('startup failure retries and restores the saved journal', (
    t,
  ) async {
    await t.runAsync(() async {
      await store.add('Hill Shop', 'Closed', '', DateTime.now());
    });
    var attempts = 0;
    await t.pumpWidget(
      app.Fieldnote(
        openStore: () async {
          if (++attempts == 1) throw Failure.storage;
          return store;
        },
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Try again'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.text('Hill Shop'), findsOneWidget);
    expect(find.text('Synced'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async {
      store = await open();
    });
  });

  testWidgets('empty journal offers a labelled action at large text sizes', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: visitsFeature(store, DemoServer()),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('No visits yet'), findsOneWidget);
    expect(find.bySemanticsLabel('Log visit'), findsOneWidget);
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    await t.pumpWidget(const SizedBox());
  });
  test('shop punctuation and Unicode round-trip as bound data', () async {
    const shop = "Baker's & Co. – കോഴിക്കോട്";
    await store.add(shop, 'Closed', '100% _ ?', day);
    final row = ((await store.journal(day)).visits).single;
    expect(row.shop, shop);
    expect(row.note, '100% _ ?');
  });
  test('invalid records never enter the local queue', () async {
    for (final fields in [
      (' ', 'Closed', ''),
      ('A', 'Invalid', ''),
      ('x' * 121, 'Closed', ''),
      ('A', 'Closed', 'x' * 1001),
    ]) {
      expect(
        () => store.add(fields.$1, fields.$2, fields.$3, day),
        throwsFormatException,
      );
    }
    expect((await store.journal(day)).pending, 0);
  });
  test(
    'failed visit survives restart and retries even after midnight',
    () async {
      final id = await store.add(' A ', 'Closed', 'return', day);
      await SyncQueue(
        store,
        (_) async => throw const SocketException('offline'),
      ).drain();
      await store.close();
      store = await open();
      expect((await store.journal(DateTime(2026, 12, 19))).visits, isEmpty);
      expect((await store.pending()).single.id, id);
      final calls = <int>[];
      final queue = SyncQueue(store, (v) async {
        calls.add(v.id);
      });
      await queue.drain();
      await queue.drain();
      expect(calls, [id]);
      expect(
        ((await store.journal(day)).visits).single.delivery,
        Delivery.synced,
      );
    },
  );
  test(
    'save during upload gets a second pass without duplicate sends',
    () async {
      final gate = Completer<void>(), started = Completer<void>();
      final calls = <String>[];
      final queue = SyncQueue(store, (v) async {
        calls.add(v.shop);
        if (!started.isCompleted) started.complete();
        await gate.future;
      });
      await store.add('A', 'Closed', '', day);
      final running = queue.drain();
      await started.future;
      await store.add('B', 'Closed', '', day);
      expect(queue.drain(), same(running));
      gate.complete();
      await running;
      expect(calls, ['A', 'B']);
    },
  );
  test('one timeout does not block the next row', () async {
    await store.add('A', 'Closed', '', day);
    await store.add('B', 'Closed', '', day);
    await SyncQueue(store, (v) async {
      if (v.shop == 'A') throw TimeoutException('late');
    }).drain();
    expect((await store.pending()).single.shop, 'A');
  });
  testWidgets('empty shop rejected, offline save visible, then synced', (
    tester,
  ) async {
    final server = DemoServer()..offline = true;
    await tester.pumpWidget(MaterialApp(home: visitsFeature(store, server)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log visit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save visit'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a shop name'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'North Market');
    await tester.tap(find.text('Save visit'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('North Market'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    await tester.tap(find.text('Simulate offline'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Synced'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('timer retries without another user action', (tester) async {
    await tester.runAsync(() async {
      await store.add('Old Road', 'Closed', '', DateTime.now());
    });
    final server = FlakyServer();
    await tester.pumpWidget(MaterialApp(home: visitsFeature(store, server)));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Pending'), findsOneWidget);
    server.available = true;
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Synced'), findsOneWidget);
    expect(server.accepted.length, 1);
    await tester.pumpWidget(const SizedBox());
  });
  test(
    'local calendar day includes midnight, excludes next day and sorts ties',
    () async {
      await store.add(
        'before',
        'Closed',
        '',
        day.subtract(const Duration(milliseconds: 1)),
      );
      await store.add(' A ', 'Follow up', ' tomorrow ', day);
      await store.add('B', 'Closed', '', day);
      await store.add('next', 'Closed', '', DateTime(2026, 12, 19));
      final rows = (await store.journal(day)).visits;
      expect(rows.map((v) => v.shop), ['B', 'A']);
      expect(rows.last.note, 'tomorrow');
      expect((await store.journal(day)).pending, 4);
    },
  );
  test('lost acknowledgement retries same server key', () async {
    final accepted = <int>{};
    await store.add('A', 'Closed', '', day);
    var attempts = 0;
    final queue = SyncQueue(store, (v) async {
      accepted.add(v.id);
      if (++attempts == 1) throw const SocketException('response lost');
    });
    await queue.drain();
    expect((await store.journal(day)).pending, 1);
    await queue.drain();
    expect(attempts, 2);
    expect(accepted.length, 1);
    expect((await store.journal(day)).pending, 0);
  });
  testWidgets(
    'double tap writes once and failure preserves form on a small phone',
    (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final gate = Completer<void>();
      var calls = 0;
      await t.pumpWidget(
        MaterialApp(
          home: VisitForm((shop, outcome, note) async {
            calls++;
            await gate.future;
            throw Failure.storage;
          }),
        ),
      );
      await t.enterText(find.byType(TextFormField).first, 'Hill Road');
      await t.enterText(find.byType(TextFormField).last, 'Revisit');
      final button = find.text('Save visit');
      await t.ensureVisible(button);
      await t.pumpAndSettle();
      await t.tap(button);
      await t.tap(button);
      await t.pump();
      expect(calls, 1);
      gate.complete();
      await t.pumpAndSettle();
      expect(find.textContaining('Could not save'), findsOneWidget);
      expect(find.text('Hill Road'), findsOneWidget);
      expect(find.text('Revisit'), findsOneWidget);
    },
  );
  testWidgets('timer does not reschedule a slow failed batch', (t) async {
    await t.runAsync(() async {
      for (var i = 0; i < 4; i++) {
        await store.add('A', 'Closed', '', DateTime.now());
      }
    });
    final server = SlowServer();
    await t.pumpWidget(MaterialApp(home: visitsFeature(store, server)));
    await t.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(seconds: 5));
    }
    await t.pumpAndSettle();
    expect(server.calls, 4);
    expect(find.text('Retry'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}

class SlowServer extends DemoServer {
  int calls = 0;
  @override
  Future<void> put(Visit v) async {
    calls++;
    await Completer<void>().future;
  }
}

class FlakyServer extends DemoServer {
  bool available = false;
  @override
  Future<void> put(Visit v) async {
    if (!available) throw const SocketException('unavailable');
    await super.put(v);
  }
}

import 'package:sqflite/sqflite.dart';

import '../../../core/failure.dart';
import '../domain/visit.dart';

// Preserve the existing 0/1 encoding and reserve 2 for rejected uploads.
// Do not persist enum ordinals, which change when members are reordered.
const _codes = {Delivery.pending: 0, Delivery.synced: 1, Delivery.rejected: 2};

Visit _decode(Map<String, Object?> row) => (
  id: row['id'] as int,
  shop: row['shop'] as String,
  outcome: row['outcome'] as String,
  note: row['note'] as String,
  time: DateTime.fromMillisecondsSinceEpoch(row['created'] as int),
  delivery: switch (row['synced']) {
    0 => Delivery.pending,
    1 => Delivery.synced,
    2 => Delivery.rejected,
    _ => throw Failure.storage,
  },
);

Future<T> _persist<T>(Future<T> Function() action) async {
  try {
    return await action();
  } on DatabaseException {
    throw Failure.storage;
  }
}

class SqliteVisits implements VisitRepository, VisitOutbox {
  final Database _db;
  SqliteVisits._(this._db);
  Future<void> close() => _db.close();

  static Future<SqliteVisits> open(DatabaseFactory factory, String path) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE visits (
              id INTEGER PRIMARY KEY,
              shop TEXT NOT NULL,
              outcome TEXT NOT NULL,
              note TEXT NOT NULL,
              created INTEGER NOT NULL,
              synced INTEGER NOT NULL DEFAULT 0
            )''');
          await db.execute('CREATE INDEX pending ON visits(synced,id)');
          await db.execute('CREATE INDEX timeline ON visits(created)');
        },
      ),
    );
    return SqliteVisits._(db);
  }

  @override
  Future<int> add(String shop, String outcome, String note, DateTime now) {
    validateVisit(shop, outcome, note);
    return _persist(
      () => _db.insert('visits', {
        'shop': shop.trim(),
        'outcome': outcome,
        'note': note.trim(),
        'created': now.millisecondsSinceEpoch,
      }),
    );
  }

  @override
  Future<Journal> journal(DateTime now) => _persist(
    () => _db.transaction((tx) async {
      final start = DateTime(now.year, now.month, now.day);
      final end = DateTime(now.year, now.month, now.day + 1);
      final rows = await tx.query(
        'visits',
        where: 'created >= ? AND created < ?',
        whereArgs: [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
        orderBy: 'created DESC, id DESC',
      );
      final counts = await tx.rawQuery('''
      SELECT synced, COUNT(*) AS total FROM visits
      WHERE synced IN (0, 2) GROUP BY synced''');
      final totals = {
        for (final row in counts) row['synced']: row['total'] as int,
      };
      return (
        visits: List<Visit>.unmodifiable(rows.map(_decode)),
        pending: totals[0] ?? 0,
        rejected: totals[2] ?? 0,
      );
    }),
  );

  @override
  Future<List<Visit>> pending({int afterId = 0}) => _persist(() async {
    final rows = await _db.query(
      'visits',
      where: 'synced = 0 AND id > ?',
      whereArgs: [afterId],
      orderBy: 'id',
      limit: 32,
    );
    return rows.map(_decode).toList(growable: false);
  });

  @override
  Future<void> mark(int id, Delivery result) => _persist(() async {
    await _db.update(
      'visits',
      {'synced': _codes[result]},
      where: 'id = ? AND synced = 0',
      whereArgs: [id],
    );
  });

  @override
  Future<void> retryRejected() => _persist(() async {
    await _db.update('visits', {'synced': 0}, where: 'synced = 2');
  });
}

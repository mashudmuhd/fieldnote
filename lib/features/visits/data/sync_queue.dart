import 'dart:async';
import 'dart:io';

import '../../../core/failure.dart';
import '../domain/visit.dart';

class SyncQueue {
  final VisitOutbox store;
  final Future<void> Function(Visit) put;
  SyncQueue(this.store, this.put);
  Future<void>? _active;
  bool _again = false;

  Future<void> drain() {
    _again = true;
    return _active ??= _run();
  }

  Future<Delivery> _send(Visit visit) async {
    try {
      await put(visit).timeout(const Duration(seconds: 5));
      return Delivery.synced;
    } on IOException {
      return Delivery.pending;
    } on TimeoutException {
      return Delivery.pending;
    } on Failure catch (failure) {
      if (failure != Failure.rejected) rethrow;
      return Delivery.rejected;
    }
  }

  Future<void> _run() async {
    try {
      var cursor = 0;
      do {
        _again = false;
        // A cursor keeps a failed early row from starving later pages.
        while (true) {
          final batch = await store.pending(afterId: cursor);
          if (batch.isEmpty) break;
          for (final visit in batch) {
            cursor = visit.id;
            final result = await _send(visit);
            if (result != Delivery.pending) await store.mark(visit.id, result);
          }
        }
      } while (_again);
    } finally {
      _active = null;
    }
  }
}

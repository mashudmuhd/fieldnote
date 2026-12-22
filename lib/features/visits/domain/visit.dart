import 'package:characters/characters.dart';

enum Delivery { pending, synced, rejected }

typedef Visit = ({
  int id,
  String shop,
  String outcome,
  String note,
  DateTime time,
  Delivery delivery,
});

typedef Journal = ({List<Visit> visits, int pending, int rejected});

const outcomes = ['Order placed', 'Follow up', 'No order', 'Closed'];
const shopLimit = 120;
const noteLimit = 1000;

void validateVisit(String shop, String outcome, String note) {
  if (shop.trim().isEmpty ||
      shop.characters.length > shopLimit ||
      note.characters.length > noteLimit ||
      !outcomes.contains(outcome)) {
    throw const FormatException('Invalid visit');
  }
}

abstract interface class VisitRepository {
  Future<int> add(String shop, String outcome, String note, DateTime now);
  Future<Journal> journal(DateTime now);
  Future<void> retryRejected();
}

abstract interface class VisitOutbox {
  Future<List<Visit>> pending({int afterId = 0});
  Future<void> mark(int id, Delivery result);
}

abstract interface class DemoConnection {
  bool get offline;
  set offline(bool value);
}

import 'dart:io';
import '../domain/visit.dart';

class DemoServer implements DemoConnection {
  @override
  bool offline = false;
  final accepted = <int>{};
  Future<void> put(Visit visit) async {
    if (offline) throw const SocketException("Demo offline");
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (offline) throw const SocketException('Demo offline');
    accepted.add(visit.id);
  }
}

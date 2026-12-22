import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import 'core/visits_feature.dart';
import 'features/visits/data/demo_server.dart';
import 'features/visits/data/sqlite_visits.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    Fieldnote(
      openStore: () async => SqliteVisits.open(
        databaseFactory,
        '${await getDatabasesPath()}/fieldnote.db',
      ),
    ),
  );
}

class Fieldnote extends StatefulWidget {
  final Future<SqliteVisits> Function() openStore;
  const Fieldnote({super.key, required this.openStore});

  @override
  State<Fieldnote> createState() => _FieldnoteState();
}

class _FieldnoteState extends State<Fieldnote> {
  SqliteVisits? _store;
  Widget? _home;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final store = await widget.openStore();
      if (!mounted) {
        await store.close();
        return;
      }
      _store = store;
      _home = visitsFeature(store, DemoServer());
    } on Exception {
      // Keep the original database intact. Only retry on a user request.
      _home = null;
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  void dispose() {
    unawaited(_store?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Fieldnote',
    debugShowCheckedModeBanner: false,
    theme: fieldTheme(),
    home:
        _home ??
        Scaffold(
          body: SafeArea(
            child: Center(
              child: _opening
                  ? const CircularProgressIndicator(
                      semanticsLabel: 'Opening visits',
                    )
                  : FilledButton(
                      onPressed: _open,
                      child: const Text('Storage unavailable · Try again'),
                    ),
            ),
          ),
        ),
  );
}

ThemeData fieldTheme() => ThemeData(
  colorSchemeSeed: const Color(0xff105949),
  scaffoldBackgroundColor: const Color(0xfff3f6f1),
  appBarTheme: const AppBarTheme(backgroundColor: Color(0xfff3f6f1)),
  inputDecorationTheme: const InputDecorationTheme(
    border: OutlineInputBorder(),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(minimumSize: const Size(120, 54)),
  ),
);

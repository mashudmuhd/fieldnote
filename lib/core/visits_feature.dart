import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../features/visits/data/sync_queue.dart';
import '../features/visits/presentation/visits_cubit.dart';
import '../features/visits/data/demo_server.dart';
import '../features/visits/data/sqlite_visits.dart';
import '../features/visits/presentation/visits_page.dart';

Widget visitsFeature(SqliteVisits store, DemoServer server) {
  final queue = SyncQueue(store, server.put);
  return BlocProvider(
    create: (_) => VisitsCubit(store, queue.drain, server)..refresh(),
    child: const VisitsPage(),
  );
}

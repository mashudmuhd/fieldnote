import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'visits_cubit.dart';
import 'visit_card.dart';
import 'visit_form.dart';

class VisitsPage extends StatefulWidget {
  const VisitsPage({super.key});
  @override
  State<VisitsPage> createState() => _VisitsPageState();
}

class _VisitsPageState extends State<VisitsPage> {
  late final AppLifecycleListener lifecycle;
  @override
  void initState() {
    super.initState();
    final cubit = context.read<VisitsCubit>();
    lifecycle = AppLifecycleListener(
      onResume: cubit.resume,
      onPause: cubit.pause,
    );
  }

  @override
  void dispose() {
    lifecycle.dispose();
    super.dispose();
  }

  void logVisit() {
    final cubit = context.read<VisitsCubit>();
    Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => VisitForm(cubit.save)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.read<VisitsCubit>();
    final state = context.watch<VisitsCubit>().state;
    final rows = state.visits;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fieldnote'),
        leading: const Icon(Icons.explore_outlined),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: logVisit,
        icon: const Icon(Icons.add),
        label: const Text('Log visit'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: controller.refresh,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 100),
            itemCount: 1 + (rows?.length ?? 0),
            itemBuilder: (_, index) =>
                index == 0 ? _Summary(state) : VisitCard(rows![index - 1]),
          ),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final VisitsState state;
  const _Summary(this.state);
  @override
  Widget build(BuildContext context) {
    final controller = context.read<VisitsCubit>();
    final rows = state.visits;
    final date = MaterialLocalizations.of(
      context,
    ).formatMediumDate(DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xff103f39),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(date, style: const TextStyle(color: Color(0xffade4ce))),
              const SizedBox(height: 10),
              Text(
                "Today's visits   ${rows?.length ?? '–'}",
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Divider(color: Colors.white24, height: 30),
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        state.status,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                  if (state.failed || (!state.offline && state.pending > 0))
                    TextButton(
                      onPressed: state.busy ? null : controller.refresh,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Retry'),
                    ),
                ],
              ),
            ],
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Simulate offline'),
          subtitle: Text(
            state.offline
                ? 'Offline · Saves stay on this phone'
                : 'Local demo server',
          ),
          value: state.offline,
          onChanged: controller.simulateOffline,
        ),
        if (state.rejected > 0)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(
                    '${state.rejected} rejected across all days. Saved locally. Retry only after the server issue is resolved.',
                  ),
                  TextButton(
                    onPressed: state.busy || state.offline
                        ? null
                        : controller.retryRejected,
                    child: const Text('Retry rejected visits'),
                  ),
                ],
              ),
            ),
          ),
        if (rows != null && rows.isEmpty && !state.failed)
          const Padding(
            padding: EdgeInsets.only(top: 56),
            child: Column(
              children: [
                Icon(
                  Icons.storefront_outlined,
                  size: 54,
                  color: Color(0xff246b59),
                ),
                SizedBox(height: 14),
                Text(
                  'No visits yet',
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w600),
                ),
                Text('Tap Log visit at your first stop.'),
              ],
            ),
          ),
      ],
    );
  }
}

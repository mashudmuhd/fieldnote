import 'package:flutter/material.dart';

import '../domain/visit.dart';

class VisitCard extends StatelessWidget {
  final Visit visit;
  const VisitCard(this.visit, {super.key});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (visit.delivery) {
      Delivery.pending => ('Pending', const Color(0xff924800)),
      Delivery.synced => ('Synced', const Color(0xff13634d)),
      Delivery.rejected => ('Rejected', Theme.of(context).colorScheme.error),
    };
    return MergeSemantics(
      child: Card(
        color: Colors.white,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(visit.shop, style: Theme.of(context).textTheme.titleLarge),
              Text(visit.outcome),
              if (visit.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(visit.note),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                children: [
                  Text(TimeOfDay.fromDateTime(visit.time).format(context)),
                  Text(
                    label,
                    style: TextStyle(fontWeight: FontWeight.bold, color: color),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../domain/visit.dart';

class VisitForm extends StatefulWidget {
  final Future<void> Function(String, String, String) save;
  const VisitForm(this.save, {super.key});
  @override
  State<VisitForm> createState() => _VisitFormState();
}

class _VisitFormState extends State<VisitForm> {
  final form = GlobalKey<FormState>();
  String shop = '', note = '', outcome = 'Order placed';
  bool saving = false;
  Future<void> submit() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      await widget.save(shop, outcome, note);
      if (mounted) Navigator.pop(context, true);
    } on Exception {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save. Check device storage and try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(title: const Text('Log a visit')),
      body: SafeArea(
        child: Form(
          key: form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  enabled: !saving,
                  decoration: const InputDecoration(labelText: 'Shop name'),
                  maxLength: shopLimit,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (v) => shop = v,
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Enter a shop name'
                      : null,
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<String>(
                  initialValue: outcome,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Outcome'),
                  items: [
                    for (final v in outcomes)
                      DropdownMenuItem(value: v, child: Text(v)),
                  ],
                  onChanged: saving ? null : (v) => outcome = v!,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  enabled: !saving,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    alignLabelWithHint: true,
                  ),
                  maxLines: 4,
                  maxLength: noteLimit,
                  onChanged: (v) => note = v,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: saving ? null : submit,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(saving ? 'Saving…' : 'Save visit'),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Saved on this phone first. Sync retries automatically while the app is open.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

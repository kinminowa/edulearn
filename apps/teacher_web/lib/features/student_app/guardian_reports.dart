import 'package:flutter/material.dart';
import '../../data/student_app_repository.dart';

class GuardianReports extends StatelessWidget {
  const GuardianReports({super.key, required this.repo, required this.classId});
  final StudentAppRepository repo;
  final String classId;
  Future<void> contact(BuildContext context) async {
    final number = TextEditingController(), email = TextEditingController();
    bool consent = false;
    final form = GlobalKey<FormState>();
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Guardian report contact'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: number,
                    decoration: const InputDecoration(
                      labelText: 'Official student number',
                    ),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Required' : null,
                  ),
                  TextFormField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Guardian email',
                    ),
                    validator: (v) =>
                        v == null ||
                            !RegExp(r'^\S+@\S+\.\S+$').hasMatch(v.trim())
                        ? 'Enter an email address'
                        : null,
                  ),
                  CheckboxListTile(
                    value: consent,
                    onChanged: (v) => update(() => consent = v ?? false),
                    title: const Text('Guardian consent has been confirmed'),
                  ),
                  const Text(
                    'Reports are previewed locally. Email delivery is not configured.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: !consent
                  ? null
                  : () {
                      if (form.currentState!.validate()) {
                        Navigator.pop(dialog, {
                          'classId': classId,
                          'studentNumber': number.text.trim(),
                          'email': email.text.trim(),
                          'consent': true,
                        });
                      }
                    },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 350));
    number.dispose();
    email.dispose();
    if (values != null) await repo.call('setGuardianContact', values);
  }

  Future<void> perform(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Report action failed. Check the roster number and connection, then retry.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Guardian weekly reports',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text(
            'Preview only · no emails are sent. Reports summarize recorded data and are generated once per student per week.',
          ),
          Wrap(
            spacing: 12,
            children: [
              TextButton(
                onPressed: () => perform(context, () => contact(context)),
                child: const Text('Set guardian contact'),
              ),
              TextButton(
                onPressed: () => perform(context, () async {
                  await repo.call('previewGuardianReports', {
                    'classId': classId,
                  });
                }),
                child: const Text('Generate this week’s previews'),
              ),
            ],
          ),
          StreamBuilder(
            stream: repo.guardianReports(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Report previews could not load.');
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final docs = snapshot.data!.docs
                  .where((d) => d.data()['classId'] == classId)
                  .toList();
              if (docs.isEmpty) {
                return const Text(
                  'No report previews yet. Add a guardian contact, then generate a preview.',
                );
              }
              return Column(
                children: [
                  for (final doc in docs)
                    ExpansionTile(
                      title: Text(
                        '${doc.data()['to']} · week ${doc.data()['week']}',
                      ),
                      subtitle: const Text('Preview · not sent'),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: SelectableText('${doc.data()['text']}'),
                        ),
                      ],
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

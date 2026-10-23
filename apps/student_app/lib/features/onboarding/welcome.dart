import 'package:flutter/material.dart';
import '../../core/student_store.dart';
import '../../core/theme.dart';
import '../character/character_selection.dart';
import '../../core/firebase_backend.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.store,
    this.restoreError,
    this.onJoin,
    this.onSwitchAccount,
  });
  final StudentStore? store;
  final Future<void> Function(String name, String studentNumber, String code)?
  onJoin;
  final Future<void> Function()? onSwitchAccount;
  final String? restoreError;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.store?.name ?? '');
  late final code = TextEditingController(
    text: widget.onJoin == null ? 'DEMO' : '',
  );
  final studentNumber = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    code.dispose();
    studentNumber.dispose();
    super.dispose();
  }

  Future<void> enter() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (widget.onJoin != null) {
        await widget.onJoin!(name.text, studentNumber.text, code.text);
        return;
      }
      await widget.store!.enter(name.text);
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => CharacterSelectionScreen(store: widget.store!),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => error = backendMessage(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: loginTypographyTheme(Theme.of(context)),
    child: Builder(
      builder: (context) => Scaffold(
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Brand(large: true),
                    const SizedBox(height: 8),
                    const Text(
                      'Learn. Play. Grow.\nYour adventure starts here.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 38),
                    Text(
                      'Kumusta, learner?',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: name,
                      maxLength: 40,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Name',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Please enter your name.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    if (widget.onJoin != null) ...[
                      TextFormField(
                        controller: studentNumber,
                        maxLength: 64,
                        decoration: const InputDecoration(
                          labelText: 'Student number',
                          prefixIcon: Icon(Icons.badge_outlined),
                        ),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Enter your student number.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: code,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Student join code',
                        prefixIcon: Icon(Icons.school_outlined),
                      ),
                      validator: (v) => widget.onJoin != null
                          ? (v == null || v.trim().isEmpty
                                ? 'Enter the code from your teacher.'
                                : null)
                          : v?.trim().toUpperCase() != 'DEMO'
                          ? 'Use DEMO for this preview. Real classes are not connected yet.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.onJoin != null
                          ? 'Use your student number and personal join code from your teacher.'
                          : 'Preview mode • Your progress stays on this device.\nUse class code DEMO to explore.',
                      style: TextStyle(fontSize: 12, color: forest),
                    ),
                    if (widget.restoreError != null) Text(widget.restoreError!),
                    if (error != null)
                      Text(error!, style: const TextStyle(color: Colors.red)),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: busy || widget.restoreError != null
                          ? null
                          : enter,
                      child: Text(busy ? 'Getting ready…' : "Let’s Go!"),
                    ),
                    const SizedBox(height: 36),
                    if (widget.onSwitchAccount != null)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () async {
                                try {
                                  await widget.onSwitchAccount!();
                                } catch (e) {
                                  if (mounted) {
                                    setState(() => error = backendMessage(e));
                                  }
                                }
                              },
                        child: const Text('Use another student account'),
                      ),
                    TextButton(
                      onPressed: () => showDialog(
                        context: context,
                        builder: (_) => AlertDialog(
                          title: const Text('Need a little help?'),
                          content: Text(
                            widget.onJoin != null
                                ? 'Your teacher will give you a personal join code tied to your student number. A working internet connection is required to join and save progress.'
                                : 'Enter your name and the code DEMO to explore the local preview.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Got it'),
                            ),
                          ],
                        ),
                      ),
                      child: const Text(
                        'Need help? Ask your teacher or parent',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

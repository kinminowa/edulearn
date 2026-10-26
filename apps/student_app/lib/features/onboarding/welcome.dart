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
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Theme(
      data: loginTypographyTheme(Theme.of(context)),
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            toolbarHeight: MediaQuery.viewInsetsOf(context).bottom > 0
                ? 32
                : 40,
          ),
          body: SafeArea(
            child: Center(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final keyboard = keyboardOpen;
                  final compact = constraints.maxHeight < 640;
                  final gap = keyboard
                      ? 4.0
                      : compact
                      ? 8.0
                      : 12.0;
                  return Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 16 : 28,
                      vertical: keyboard ? 4 : 12,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: SizedBox(
                        width: (constraints.maxWidth - (compact ? 32 : 56))
                            .clamp(0, 440),
                        child: Form(
                          key: form,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!keyboard) Brand(large: !compact),
                              if (!keyboard) SizedBox(height: gap),
                              if (!keyboard)
                                const Text(
                                  'Learn. Play. Grow.\nYour adventure starts here.',
                                  textAlign: TextAlign.center,
                                ),
                              SizedBox(height: gap * 2),
                              Text(
                                'Kumusta, learner?',
                                style: keyboard
                                    ? const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                      )
                                    : Theme.of(
                                        context,
                                      ).textTheme.headlineMedium,
                              ),
                              SizedBox(height: gap),
                              ValueListenableBuilder<TextEditingValue>(
                                key: const ValueKey('login-name'),
                                valueListenable: name,
                                builder: (context, value, _) => TextFormField(
                                  controller: name,
                                  textInputAction: TextInputAction.next,
                                  buildCounter:
                                      (
                                        context, {
                                        required currentLength,
                                        required isFocused,
                                        maxLength,
                                      }) => null,
                                  maxLength: 40,
                                  textCapitalization: TextCapitalization.words,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: keyboard ? 10 : 14,
                                    ),
                                    suffixText: '${value.text.length}/40',
                                    labelText: 'Name',
                                    prefixIcon: Icon(Icons.person_outline),
                                  ),
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                      ? 'Please enter your name.'
                                      : null,
                                ),
                              ),
                              SizedBox(height: gap),
                              if (widget.onJoin != null) ...[
                                ValueListenableBuilder<TextEditingValue>(
                                  key: const ValueKey('login-student-number'),
                                  valueListenable: studentNumber,
                                  builder: (context, value, _) => TextFormField(
                                    controller: studentNumber,
                                    textInputAction: TextInputAction.next,
                                    buildCounter:
                                        (
                                          context, {
                                          required currentLength,
                                          required isFocused,
                                          maxLength,
                                        }) => null,
                                    maxLength: 64,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: keyboard ? 10 : 14,
                                      ),
                                      suffixText: '${value.text.length}/64',
                                      labelText: 'Student number',
                                      prefixIcon: Icon(Icons.badge_outlined),
                                    ),
                                    validator: (v) =>
                                        v == null || v.trim().isEmpty
                                        ? 'Enter your student number.'
                                        : null,
                                  ),
                                ),
                                SizedBox(height: gap),
                              ],
                              TextFormField(
                                key: const ValueKey('login-join-code'),
                                controller: code,
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) {
                                  if (!busy && widget.restoreError == null) {
                                    enter();
                                  }
                                },
                                textCapitalization:
                                    TextCapitalization.characters,
                                decoration: InputDecoration(
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: keyboard ? 10 : 14,
                                  ),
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
                              SizedBox(height: gap),
                              if (!keyboard)
                                Text(
                                  widget.onJoin != null
                                      ? 'Use your student number and personal join code from your teacher.'
                                      : 'Preview mode • Your progress stays on this device.\nUse class code DEMO to explore.',
                                  style: TextStyle(fontSize: 12, color: forest),
                                ),
                              if (widget.restoreError != null)
                                Text(widget.restoreError!),
                              if (error != null)
                                Text(
                                  error!,
                                  style: const TextStyle(color: Colors.red),
                                ),
                              SizedBox(height: gap),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  minimumSize: Size.fromHeight(
                                    keyboard ? 44 : 54,
                                  ),
                                ),
                                onPressed: busy || widget.restoreError != null
                                    ? null
                                    : enter,
                                child: Text(
                                  busy ? 'Getting ready…' : "Let’s Go!",
                                ),
                              ),
                              SizedBox(height: gap),
                              if (widget.onSwitchAccount != null)
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () async {
                                          try {
                                            await widget.onSwitchAccount!();
                                          } catch (e) {
                                            if (mounted) {
                                              setState(
                                                () => error = backendMessage(e),
                                              );
                                            }
                                          }
                                        },
                                  child: const Text(
                                    'Use another student account',
                                  ),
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
                                child: Text(
                                  keyboard
                                      ? 'Need help?'
                                      : 'Need help? Ask your teacher or parent',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

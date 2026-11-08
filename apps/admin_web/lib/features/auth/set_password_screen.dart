import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/navigation.dart';
import '../../providers/core_providers.dart';

/// `/set-password` — shown after a password-reset link signs the user in.
class SetPasswordScreen extends ConsumerStatefulWidget {
  const SetPasswordScreen({super.key});

  @override
  ConsumerState<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends ConsumerState<SetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(adminSessionProvider)
          .completePasswordReset(_password.text);
      showToast('Your new password is saved.');
    } on AuthException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.statusCode == '422'
              ? 'Choose a different, stronger password.'
              : 'This reset link has expired. Request a new one from the sign-in page.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not save the password. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    await ref.read(adminSessionProvider).signOut();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Choose a new password', style: AppText.greeting),
                  const SizedBox(height: 6),
                  Text(
                    'Use at least 8 characters.',
                    style: AppText.meta.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 26),
                  // Name the field itself; the visible label is a separate widget.
                  const ExcludeSemantics(child: FieldLabel('New password')),
                  Semantics(
                    label: 'New password',
                    child: TextFormField(
                      key: const Key('new-password'),
                      controller: _password,
                      obscureText: true,
                      autofillHints: const [AutofillHints.newPassword],
                      validator: (v) => (v == null || v.length < 8)
                          ? 'Use at least 8 characters.'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Name the field itself; the visible label is a separate widget.
                  const ExcludeSemantics(
                    child: FieldLabel('Confirm new password'),
                  ),
                  Semantics(
                    label: 'Confirm new password',
                    child: TextFormField(
                      key: const Key('confirm-password'),
                      controller: _confirm,
                      obscureText: true,
                      autofillHints: const [AutofillHints.newPassword],
                      onFieldSubmitted: (_) => _save(),
                      validator: (v) => v != _password.text
                          ? 'The passwords do not match.'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_error != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.redSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppColors.red),
                      ),
                    ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: _busy ? null : _save,
                    child: Text(_busy ? 'Saving…' : 'Save password'),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _cancel,
                    child: const Text('Cancel and sign out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

import 'package:flutter/material.dart';
import 'main.dart';
import 'services/backend.dart';
import 'ui.dart';

/// Password box with a show / hide (eye) button.
class PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final VoidCallback? onSubmit;
  const PasswordField(this.controller, {super.key, this.label = 'Password', this.onSubmit});
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool hidden = true;

  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controller,
    obscureText: hidden,
    autocorrect: false,
    enableSuggestions: false,
    onSubmitted: (_) => widget.onSubmit?.call(),
    decoration: fieldDecoration(
      widget.label,
      icon: Icons.lock_outline,
      suffix: IconButton(
        tooltip: hidden ? 'Show password' : 'Hide password',
        icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
        onPressed: () => setState(() => hidden = !hidden),
      ),
    ),
  );
}

/// Lets a logged-in student, faculty or admin set a new password.
Future<void> changePasswordDialog(BuildContext context) async {
  final first = TextEditingController(), second = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Change password'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        PasswordField(first, label: 'New password'),
        const SizedBox(height: 8),
        PasswordField(second, label: 'Confirm new password'),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  if (first.text.length < 6) return toast(context, 'Password must be at least 6 characters');
  if (first.text != second.text) return toast(context, 'The two passwords do not match');
  try {
    await Backend.changePassword(first.text);
    if (context.mounted) toast(context, 'Password updated');
  } catch (e) {
    if (context.mounted) toast(context, e);
  }
}

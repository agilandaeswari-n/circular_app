import 'package:flutter/material.dart';
import '../main.dart';
import '../class_picker.dart';
import '../models.dart';
import '../services/backend.dart';
import '../ui.dart';
import '../widgets.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Split-screen login: illustration on the left (wide screens), form on the right.
/// A switch at the top of the form picks the Student login or the Staff / Admin login.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginState();
}

class _LoginState extends State<LoginScreen> {
  bool staff = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 900;
      return Row(children: [
        if (wide) const Expanded(flex: 11, child: _HeroPanel()),
        Expanded(
          flex: 9,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: c.maxWidth < 480 ? 20 : 40, vertical: 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (!wide) ...[
                      const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        BrandMark(size: 44),
                        SizedBox(width: 12),
                        Text('Smart Circular', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.navy)),
                      ]),
                      const SizedBox(height: 6),
                      const Text('Every notice. Every student. On time.',
                          textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                      const SizedBox(height: 28),
                    ],
                    _Switch(staff: staff, onChanged: (v) => setState(() => staff = v)),
                    const SizedBox(height: 24),
                    _LoginForm(key: ValueKey(staff), staff: staff),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]);
    }),
  );
}

class _Switch extends StatelessWidget {
  final bool staff;
  final ValueChanged<bool> onChanged;
  const _Switch({required this.staff, required this.onChanged});

  Widget option(String text, IconData icon, bool value) {
    final selected = staff == value;
    return Expanded(
      child: Material(
        color: selected ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        elevation: selected ? 1.5 : 0,
        shadowColor: AppColors.navy.withValues(alpha: 0.2),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => onChanged(value),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 18, color: selected ? AppColors.royal : AppColors.muted),
              const SizedBox(width: 8),
              Flexible(
                child: Text(text, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: selected ? AppColors.navy : AppColors.muted)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: AppColors.sky, borderRadius: BorderRadius.circular(14)),
    child: Row(children: [
      option('Student', Icons.school_outlined, false),
      option('Staff / Admin', Icons.admin_panel_settings_outlined, true),
    ]),
  );
}

/// Left side: college-themed visual of digital circular management.
class _HeroPanel extends StatelessWidget {
  const _HeroPanel();

  Widget feature(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(children: [
      Container(
        width: 36, height: 36,
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: Colors.white, size: 19),
      ),
      const SizedBox(width: 12),
      Expanded(child: Text(text, style: const TextStyle(color: Colors.white70, fontSize: 14))),
    ]),
  );

  @override
  Widget build(BuildContext context) => Container(
    color: AppColors.navy,
    child: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              const Row(children: [
                BrandMark(size: 46),
                SizedBox(width: 14),
                Text('Smart Circular', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 28),
              const Text('Every notice. Every student. On time.',
                  style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700, height: 1.2, letterSpacing: -0.5)),
              const SizedBox(height: 12),
              const Text('Digital circular management for BHC Computer Science: publish, read, listen and acknowledge in one place.',
                  style: TextStyle(color: Colors.white70, fontSize: 15, height: 1.5)),
              const SizedBox(height: 28),
              const _Illustration(),
              const SizedBox(height: 28),
              feature(Icons.translate, 'Listen to circulars in English and Tamil'),
              feature(Icons.auto_awesome_outlined, 'AI gist from the typed text and attached files'),
              feature(Icons.verified_outlined, 'Acknowledgement tracking for every circular'),
            ]),
          ),
        ),
      ),
    ),
  );
}

class _Illustration extends StatelessWidget {
  const _Illustration();

  Widget bar(double width, {Color color = AppColors.sky}) =>
      Container(height: 8, width: width, margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)));

  Widget mock({required String tag, required Color tagColor, required String title}) => Container(
    width: 300,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 10))],
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Pill(tag, tagColor),
      const SizedBox(height: 10),
      Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.navy)),
      const SizedBox(height: 10),
      bar(260),
      bar(200),
    ]),
  );

  @override
  Widget build(BuildContext context) => FittedBox(
    alignment: Alignment.centerLeft,
    fit: BoxFit.scaleDown,
    child: SizedBox(
    width: 440, height: 250,
    child: Stack(children: [
      Positioned(left: 110, top: 0, child: Transform.rotate(angle: 0.05, child: mock(tag: 'Examination', tagColor: AppColors.amber, title: 'Internal test timetable'))),
      Positioned(left: 20, top: 70, child: Transform.rotate(angle: -0.04, child: mock(tag: 'Urgent', tagColor: AppColors.red, title: 'Fee payment last date'))),
      Positioned(
        left: 70, top: 150,
        child: Container(
          width: 300,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 10))]),
          child: Row(children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(color: AppColors.royal.withValues(alpha: 0.1), shape: BoxShape.circle),
              child: const Icon(Icons.volume_up_outlined, color: AppColors.royal, size: 20),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Read aloud', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.navy)),
                Text('English  |  தமிழ்', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ]),
            ),
            const Pill('Acknowledged', AppColors.green, icon: Icons.check),
          ]),
        ),
      ),
    ]),
  ));
}

/// One form used by both logins. The Backend rejects the wrong kind of account for each login.
class _LoginForm extends StatefulWidget {
  final bool staff;
  const _LoginForm({super.key, required this.staff});
  @override
  State<_LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<_LoginForm> {
  final name = TextEditingController(), email = TextEditingController(), pass = TextEditingController();
  bool signup = false, busy = false;
  String cls = allClassKeys.first;

  @override
  void dispose() {
    for (final t in [name, email, pass]) { t.dispose(); }
    super.dispose();
  }

  Future<void> submit() async {
    final n = name.text.trim(), e = email.text.trim(), p = pass.text;
    final problem = signup && n.isEmpty ? 'Please enter your name'
        : !_emailPattern.hasMatch(e) ? 'Enter a valid email address'
        : p.isEmpty ? 'Enter your password'
        : signup && p.length < 6 ? 'Password must be at least 6 characters'
        : null;
    if (problem != null) return toast(context, problem);
    setState(() => busy = true);
    try {
      if (signup) {
        final msg = await Backend.register(n, e, p, widget.staff ? 'ALL' : cls, staff: widget.staff);
        if (msg != null && mounted) {
          toast(context, msg);
          setState(() => signup = false);
        }
      } else {
        await Backend.login(e, p, staff: widget.staff);
      }
    } catch (err) {
      if (mounted) toast(context, err);
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final staff = widget.staff;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(signup ? (staff ? 'Request staff access' : 'Create your account') : 'Welcome back',
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
      const SizedBox(height: 6),
      Text(
        signup
            ? (staff ? 'The admin will approve your request.' : 'Register with your college email and class.')
            : (staff ? 'Log in to publish and manage circulars.' : 'Log in to read your circulars.'),
        style: const TextStyle(color: AppColors.muted),
      ),
      const SizedBox(height: 24),
      if (signup) ...[
        TextField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          decoration: fieldDecoration('Full name', icon: Icons.person_outline),
        ),
        const SizedBox(height: 14),
      ],
      TextField(
        controller: email,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        decoration: fieldDecoration('Email', icon: Icons.mail_outline),
      ),
      const SizedBox(height: 14),
      PasswordField(pass, onSubmit: busy ? null : submit),
      if (signup && !staff) ...[
        const SizedBox(height: 14),
        SingleClassSelect(value: cls, onChanged: (v) => setState(() => cls = v)),
      ],
      const SizedBox(height: 22),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
        onPressed: busy ? null : submit,
        child: busy
            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : Text(signup ? (staff ? 'Send request' : 'Create student account') : 'Log in'),
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: busy ? null : () => setState(() => signup = !signup),
        child: Text(signup ? 'I already have an account' : (staff ? 'New staff? Request access' : 'New student? Register')),
      ),
      if (staff)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'Staff accounts must be approved by the admin before they can log in here.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ),
    ]);
  }
}

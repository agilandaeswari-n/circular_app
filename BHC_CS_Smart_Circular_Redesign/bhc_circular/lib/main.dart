import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/secrets.dart';
import 'models.dart';
import 'services/backend.dart';
import 'screens/login.dart';
import 'screens/student.dart';
import 'screens/staff.dart';
import 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Secrets.supabaseUrl.contains('YOUR_PROJECT_REF') || Secrets.supabaseKey.startsWith('YOUR_')) {
    runApp(const SetupNeeded());
    return;
  }
  try {
    await Supabase.initialize(url: Secrets.supabaseUrl, anonKey: Secrets.supabaseKey);
  } catch (e) {
    runApp(SetupNeeded(message: 'Could not connect to Supabase: $e'));
    return;
  }
  if (!kIsWeb && !Secrets.firebaseApiKey.startsWith('YOUR_')) {
    try {
      await Firebase.initializeApp(options: const FirebaseOptions(
        apiKey: Secrets.firebaseApiKey, appId: Secrets.firebaseAppId,
        messagingSenderId: Secrets.firebaseSenderId, projectId: Secrets.firebaseProjectId));
      Backend.pushReady = true;
    } catch (e) {
      debugPrint('Push disabled: $e');
    }
  }
  runApp(MaterialApp(
    title: 'BHC CS Smart Circular',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: const AuthGate(),
  ));
}

/// Shown instead of a blank or crashing screen when the keys have not been added.
class SetupNeeded extends StatelessWidget {
  final String message;
  const SetupNeeded({
    super.key,
    this.message = 'Add your Supabase URL and key in lib/config/secrets.dart '
        '(or the SUPABASE_URL and SUPABASE_KEY build variables), then run the app again.',
  });

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.settings, size: 48),
            const SizedBox(height: 12),
            const Text('Setup needed', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
          ]),
        ),
      ),
    ),
  );
}

/// Logged out (or still checking which login the account belongs to) = login screen.
/// While Backend.checking is true the login screen stays on screen, so its error messages are not lost.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: Backend.checking,
    builder: (context, checking, child) => StreamBuilder<AuthState>(
      stream: Backend.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final user = Backend.auth.currentUser;
        return checking || user == null ? const LoginScreen() : ProfileGate(user.id, key: ValueKey(user.id));
      },
    ),
  );
}

class ProfileGate extends StatefulWidget {
  final String uid;
  const ProfileGate(this.uid, {super.key});
  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  late final stream = Backend.user(widget.uid);
  @override
  Widget build(BuildContext context) => StreamBuilder<AppUser?>(
    stream: stream,
    builder: (_, u) {
      if (u.data != null) return u.data!.isStaff ? StaffHome(u.data!) : StudentHome(u.data!);
      return Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (!u.hasError) const CircularProgressIndicator(),
        const SizedBox(height: 16),
        Text(u.hasError ? 'Could not load profile: ${u.error}' : 'Loading your profile...', textAlign: TextAlign.center),
        TextButton(onPressed: Backend.logout, child: const Text('Log out')),
      ]))));
    });
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

/// Shows a short message; turns Supabase errors into plain text.
void toast(BuildContext c, Object m) {
  final text = m is AuthException ? m.message
      : m is PostgrestException ? m.message
      : m is StorageException ? m.message
      : '$m';
  if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(text)));
}

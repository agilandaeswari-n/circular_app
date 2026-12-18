import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';

typedef DbRow = Map<String, dynamic>;

class Backend {
  static SupabaseClient get db => Supabase.instance.client;
  static GoTrueClient get auth => db.auth;
  static String get uid => auth.currentUser!.id;
  static bool pushReady = false;

  /// True while a login or sign-up is being checked, so the login screen stays visible until it is done.
  static final checking = ValueNotifier<bool>(false);

  static Future<String?> _role() async {
    final p = await db.from('profiles').select('role').eq('id', uid).maybeSingle();
    return p?['role'] as String?;
  }

  /// Student login (staff: false) only lets students in. Staff / Admin login (staff: true) only lets faculty and admin in.
  static Future<void> login(String email, String pass, {required bool staff}) async {
    checking.value = true;
    try {
      await auth.signInWithPassword(email: email, password: pass);
      final role = await _role();
      if (role == null) throw 'Your profile was not found. Please contact the administrator.';
      final isStaff = role == 'faculty' || role == 'admin';
      if (isStaff != staff) {
        throw staff
            ? 'This account is not approved as staff yet. Use the Student login, or ask the admin for staff access.'
            : 'This is a staff account. Please use the Staff / Admin login.';
      }
    } catch (_) {
      if (auth.currentUser != null) await auth.signOut();
      rethrow;
    } finally {
      checking.value = false;
    }
  }

  /// The database trigger creates the profile and sets the role to student (only the admin email starts as admin).
  /// Returns a message to show, or null when the student is signed in and can continue.
  /// Staff sign-ups (staff: true) are never signed in: the admin must approve them first.
  static Future<String?> register(String name, String email, String pass, String cls, {required bool staff}) async {
    checking.value = true;
    try {
      final r = await auth.signUp(email: email, password: pass, data: {'name': name, 'class_name': cls});
      if (r.session == null) {
        return staff
            ? 'Request sent. Confirm your email, then ask the admin to approve your staff access.'
            : 'Account created. Confirm your email, then log in.';
      }
      if (staff) {
        await auth.signOut();
        return 'Request sent. Once the admin approves your staff access, log in here.';
      }
      final role = await _role();
      if (role == 'faculty' || role == 'admin') {
        await auth.signOut();
        return 'This email belongs to a staff account. Please use the Staff / Admin login.';
      }
      return null;
    } catch (_) {
      if (auth.currentUser != null) await auth.signOut();
      rethrow;
    } finally {
      checking.value = false;
    }
  }

  static Future<void> changePassword(String password) => auth.updateUser(UserAttributes(password: password));

  /// Admin screen: every profile, newest changes live.
  static Stream<List<AppUser>> users() => db.from('profiles').stream(primaryKey: ['id']).order('name', ascending: true)
      .map((rows) => rows.map((m) => AppUser('${m['id']}', m)).toList());

  /// A student saves their own class and section (needs the SQL patch that lets a student update their own class).
  static Future<void> setMyClass(String cls) async {
    final rows = await db.from('profiles').update({'class_name': cls}).eq('id', uid).select('id');
    if (rows.isEmpty) throw 'Could not save your class. Ask the admin to run the class and section SQL patch.';
  }

  static Future<void> setRole(String id, String role) => db.from('profiles').update({'role': role}).eq('id', id);

  /// Offline cache: shows saved rows first, then live rows, and retries if the connection drops.
  static Stream<List<DbRow>> _cached(String key, Stream<List<DbRow>> Function() live) async* {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(key);
    var have = saved != null;
    if (saved != null) yield List<DbRow>.from(jsonDecode(saved));
    while (auth.currentUser != null) {
      try {
        await for (final rows in live()) {
          have = true;
          await prefs.setString(key, jsonEncode(rows));
          yield rows;
        }
      } catch (_) {
        if (!have) rethrow;
      }
      await Future.delayed(const Duration(seconds: 5));
    }
  }

  static Stream<AppUser?> user(String id) => _cached('profile_$id',
          () => db.from('profiles').stream(primaryKey: ['id']).eq('id', id))
      .map((r) => r.isEmpty ? null : AppUser(id, r.first));

  static Future<void> registerDevice() async {
    if (!pushReady) return;
    final m = FirebaseMessaging.instance;
    await m.requestPermission();
    Future<void> save(String t) => db.rpc('register_token', params: {'p_token': t});
    final token = await m.getToken();
    if (token != null) await save(token);
    m.onTokenRefresh.listen((t) { if (auth.currentUser != null) save(t); });
  }

  static Future<void> logout() async {
    if (pushReady) {
      try {
        final t = await FirebaseMessaging.instance.getToken();
        if (t != null) await db.from('device_tokens').delete().eq('token', t);
      } catch (_) {}
    }
    await auth.signOut();
  }

  static Stream<List<Circular>> circulars() => _cached('circulars_$uid',
          () => db.from('circulars').stream(primaryKey: ['id']).order('date', ascending: false))
      .map((r) => r.map(Circular.fromMap).toList());

  /// Returns false if the circular was saved but the push notification failed.
  static Future<bool> save(Circular c) async {
    if (c.id.isNotEmpty) {
      await db.from('circulars').update(c.toMap()).eq('id', c.id);
      return true;
    }
    final row = await db.from('circulars').insert({...c.toMap(), 'created_by': uid}).select('id').single();
    try {
      await db.functions.invoke('notify', body: {'id': row['id']});
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> delete(String id) => db.from('circulars').delete().eq('id', id);

  static Future<String> upload(String name, Uint8List bytes) async {
    final path = '${DateTime.now().millisecondsSinceEpoch}_${name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}';
    await db.storage.from('attachments').uploadBinary(path, bytes);
    return path;
  }

  static Future<String> signedUrl(String path) => db.storage.from('attachments').createSignedUrl(path, 3600);

  /// The attachment's bytes, so the AI can read the file.
  static Future<Uint8List> downloadAttachment(String path) => db.storage.from('attachments').download(path);

  /// status: opened | listened | acknowledged. These rows are also the analytics data.
  static Future<void> track(String circularId, String status) => db.from('acknowledgements').upsert({
    'circular_id': circularId, 'student_id': uid, status: true,
    if (status == 'acknowledged') 'acknowledged_at': DateTime.now().toUtc().toIso8601String(),
  }, onConflict: 'circular_id,student_id');

  static Stream<Map<String, DbRow>> myStatus() => _cached('status_$uid',
          () => db.from('acknowledgements').stream(primaryKey: ['circular_id', 'student_id']).eq('student_id', uid))
      .map((r) => {for (final d in r) d['circular_id'] as String: d});

  /// Staff only: every acknowledgement row, used for the dashboard statistics and reports.
  static Future<List<DbRow>> allAcknowledgements() async {
    final rows = await db.from('acknowledgements').select();
    return List<DbRow>.from(rows);
  }

  static Future<Map<String, int>> stats(Circular c) async {
    final acks = await db.from('acknowledgements').select().eq('circular_id', c.id);
    final students = await db.from('profiles').select().eq('role', 'student');
    int n(String k) => acks.where((d) => d[k] == true).length;
    return {
      'Targeted': students.where((d) => c.visibleTo(AppUser(d['id'], d))).length,
      'Opened': n('opened'), 'Listened': n('listened'), 'Acknowledged': n('acknowledged'),
    };
  }
}

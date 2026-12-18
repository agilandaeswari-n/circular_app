import 'dart:async';
import 'package:flutter/material.dart';
import '../models.dart';
import '../services/backend.dart';
import '../shell.dart';
import '../ui.dart';
import 'analytics.dart';
import 'dashboards.dart';
import 'editor.dart';
import 'manage.dart';
import 'staff_data.dart';
import 'users.dart';

/// Faculty and admin home. Same sidebar and top bar as the student side.
class StaffHome extends StatefulWidget {
  final AppUser user;
  const StaffHome(this.user, {super.key});
  @override
  State<StaffHome> createState() => _StaffState();
}

class _StaffState extends State<StaffHome> {
  int tab = 0;
  Circular? editing;
  int editorRun = 0; // changes every time the editor opens, so it starts clean
  List<Circular>? circulars;
  List<AppUser>? users;
  List<DbRow> acks = [];
  Object? error;
  StreamSubscription<List<Circular>>? circularSub;
  StreamSubscription<List<AppUser>>? userSub;

  bool get admin => widget.user.role == 'admin';

  // Page positions: 0 dashboard, 1 manage, 2 create, and for the admin 3 users, 4 analytics.
  List<NavItem> get items => [
    const NavItem(Icons.dashboard_outlined, 'Dashboard'),
    const NavItem(Icons.folder_copy_outlined, 'Manage circulars'),
    const NavItem(Icons.add_circle_outline, 'Create circular'),
    if (admin) const NavItem(Icons.manage_accounts_outlined, 'User management'),
    if (admin) const NavItem(Icons.insights_outlined, 'Analytics and reports'),
  ];

  @override
  void initState() {
    super.initState();
    circularSub = Backend.circulars().listen(
      (v) {
        if (!mounted) return;
        setState(() => circulars = v);
        loadAcks();
      },
      onError: (Object e) { if (mounted) setState(() => error = e); },
    );
    userSub = Backend.users().listen(
      (v) { if (mounted) setState(() => users = v); },
      onError: (Object e) { if (mounted) setState(() => users = <AppUser>[]); },
    );
  }

  @override
  void dispose() {
    circularSub?.cancel();
    userSub?.cancel();
    super.dispose();
  }

  Future<void> loadAcks() async {
    try {
      final rows = await Backend.allAcknowledgements();
      if (mounted) setState(() => acks = rows);
    } catch (_) {}
  }

  void goCreate([Circular? c]) => setState(() {
    editing = c;
    editorRun++;
    tab = 2;
  });

  void goManage() => setState(() {
    editing = null;
    tab = 1;
  });

  StaffData get data {
    final all = circulars ?? <Circular>[];
    final mine = admin ? all : all.where((c) => c.createdBy == widget.user.uid).toList();
    return StaffData(mine, users ?? <AppUser>[], acks);
  }

  Widget page() {
    if (error != null && circulars == null) {
      return EmptyState(icon: Icons.cloud_off_outlined, title: 'Could not load circulars', message: '$error');
    }
    // The editor does not need the lists, so it opens at once.
    if (tab == 2) {
      return CircularEditor(widget.user, editing, key: ValueKey('editor$editorRun'), onDone: goManage);
    }
    if (circulars == null) return const Center(child: CircularProgressIndicator());
    final d = data;
    switch (tab) {
      case 0:
        return admin
            ? AdminDashboard(
                user: widget.user, data: d, onCreate: goCreate, onManage: goManage, onEdit: goCreate,
                onUsers: () => setState(() => tab = 3), onAnalytics: () => setState(() => tab = 4))
            : FacultyDashboard(user: widget.user, data: d, onCreate: goCreate, onManage: goManage, onEdit: goCreate);
      case 1:
        return ManageView(data: d, onCreate: goCreate, onEdit: goCreate);
      case 3:
        return UsersView(widget.user, users);
      case 4:
        return AnalyticsView(data: d);
      default:
        return const SizedBox();
    }
  }

  @override
  Widget build(BuildContext context) => AppShell(
    user: widget.user,
    items: items,
    index: tab,
    onSelect: (i) => i == 2 ? goCreate() : setState(() => tab = i),
    bellTip: admin ? 'Staff requests' : 'Notifications',
    bellCount: admin ? (users ?? <AppUser>[]).where((u) => u.role == 'student' && u.className == 'ALL').length : 0,
    onBell: admin ? () => setState(() => tab = 3) : null,
    actions: [
      IconButton(tooltip: 'Refresh statistics', icon: const Icon(Icons.refresh_rounded), onPressed: loadAcks),
    ],
    body: page(),
  );
}

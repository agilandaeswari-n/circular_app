import 'package:flutter/material.dart';
import '../main.dart';
import '../models.dart';
import '../services/backend.dart';
import '../ui.dart';

/// Admin only: approve staff and change roles.
class UsersView extends StatefulWidget {
  final AppUser me;
  final List<AppUser>? users; // null while loading
  const UsersView(this.me, this.users, {super.key});
  @override
  State<UsersView> createState() => _UsersState();
}

class _UsersState extends State<UsersView> {
  final search = TextEditingController();
  String filter = 'All';

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> change(AppUser u, String role) async {
    try {
      await Backend.setRole(u.uid, role);
      if (mounted) toast(context, '${u.name.isEmpty ? u.email : u.name} is now $role');
    } catch (e) {
      if (mounted) toast(context, e);
    }
  }

  bool awaiting(AppUser u) => u.role == 'student' && u.className == 'ALL';

  Color roleColor(String r) => r == 'admin' ? AppColors.amber : r == 'faculty' ? AppColors.navy : AppColors.royal;

  Widget roleMenu(AppUser u) => DropdownButtonHideUnderline(
    child: DropdownButton<String>(
      value: u.role,
      borderRadius: BorderRadius.circular(12),
      items: const [
        DropdownMenuItem(value: 'student', child: Text('Student')),
        DropdownMenuItem(value: 'faculty', child: Text('Faculty')),
        DropdownMenuItem(value: 'admin', child: Text('Admin')),
      ],
      // An admin cannot change their own role, so the system always keeps at least one admin.
      onChanged: u.uid == widget.me.uid ? null : (v) { if (v != null && v != u.role) change(u, v); },
    ),
  );

  Widget tile(AppUser u) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(children: [
      Avatar(u, size: 40),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(u.name.isEmpty ? u.email : u.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(u.email, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
          const SizedBox(height: 4),
          Wrap(spacing: 6, children: [
            if (awaiting(u)) const Pill('Awaiting staff approval', AppColors.amber) else Pill(classLabel(u.className), roleColor(u.role)),
            if (u.uid == widget.me.uid) const Pill('You', AppColors.green),
          ]),
        ]),
      ),
      const SizedBox(width: 8),
      roleMenu(u),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final users = widget.users;
    if (users == null) return const Center(child: CircularProgressIndicator());
    final q = search.text.toLowerCase().trim();
    final list = users.where((u) {
      final okFilter = filter == 'All' || (filter == 'Awaiting approval' ? awaiting(u) : u.role == filter.toLowerCase());
      return okFilter && (q.isEmpty || '${u.name} ${u.email} ${u.role}'.toLowerCase().contains(q));
    }).toList();
    return PageScroll(children: [
      const PageHeader('User management', subtitle: 'Approve staff requests and change roles. Change a person from Student to Faculty to approve them.'),
      AutoGrid(minWidth: 200, children: [
        StatCard(icon: Icons.school_outlined, label: 'Students', value: '${users.where((u) => u.role == 'student').length}'),
        StatCard(icon: Icons.badge_outlined, label: 'Faculty', value: '${users.where((u) => u.role == 'faculty').length}', color: AppColors.navy),
        StatCard(icon: Icons.admin_panel_settings_outlined, label: 'Admins', value: '${users.where((u) => u.role == 'admin').length}', color: AppColors.amber),
        StatCard(icon: Icons.hourglass_empty, label: 'Awaiting approval', value: '${users.where(awaiting).length}', color: AppColors.red),
      ]),
      const SizedBox(height: 20),
      TextField(
        controller: search,
        onChanged: (_) => setState(() {}),
        decoration: fieldDecoration('Search name, email or role', icon: Icons.search),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final f in const ['All', 'Student', 'Faculty', 'Admin', 'Awaiting approval'])
          ChoiceChip(
            label: Text(f),
            selected: filter == f,
            selectedColor: AppColors.royal,
            labelStyle: TextStyle(color: filter == f ? Colors.white : AppColors.ink, fontWeight: FontWeight.w600),
            showCheckmark: false,
            onSelected: (_) => setState(() => filter = f),
          ),
      ]),
      const SizedBox(height: 16),
      if (list.isEmpty)
        const AppCard(child: EmptyState(icon: Icons.person_search_outlined, title: 'No users found', message: 'Try a different search or filter.'))
      else
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (var i = 0; i < list.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              tile(list[i]),
            ],
          ]),
        ),
    ]);
  }
}

import 'package:flutter/material.dart';
import '../models.dart';
import '../ui.dart';
import 'manage.dart';
import 'staff_data.dart';

Widget _panel(String title, Widget child, {Widget? trailing}) => AppCard(
  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [SectionTitle(title, trailing: trailing), child]),
);

/// Acknowledgement progress for the latest circulars that need one.
Widget ackStats(StaffData d, {int take = 5}) {
  final list = d.ackCirculars.take(take).toList();
  if (list.isEmpty) {
    return const Text('No circular needs an acknowledgement yet. Turn on "Acknowledgement required" when creating one.',
        style: TextStyle(color: AppColors.muted));
  }
  return Column(children: [
    for (final c in list)
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ProgressRow(c.title, d.count(c, 'acknowledged').toDouble(), d.targeted(c).toDouble(),
              trailing: '${d.count(c, 'acknowledged')} / ${d.targeted(c)} acknowledged'),
          Text('Opened ${d.count(c, 'opened')}  |  Listened ${d.count(c, 'listened')}', style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
        ]),
      ),
  ]);
}

Widget _recentList(StaffData d, ValueChanged<Circular> onEdit, {int take = 5}) {
  final list = d.recent.take(take).toList();
  if (list.isEmpty) return const Text('No circulars yet.', style: TextStyle(color: AppColors.muted));
  return Column(children: [
    for (var i = 0; i < list.length; i++) ...[
      if (i > 0) const Divider(height: 1),
      MiniCircularRow(list[i], onEdit: () => onEdit(list[i])),
    ],
  ]);
}

class FacultyDashboard extends StatelessWidget {
  final AppUser user;
  final StaffData data;
  final VoidCallback onCreate, onManage;
  final ValueChanged<Circular> onEdit;
  const FacultyDashboard({super.key, required this.user, required this.data, required this.onCreate, required this.onManage, required this.onEdit});

  @override
  Widget build(BuildContext context) => PageScroll(children: [
    PageHeader('Welcome, ${firstName(user)}', subtitle: 'Your circulars and how students are responding.', actions: [
      FilledButton.icon(onPressed: onCreate, icon: const Icon(Icons.add), label: const Text('Create New Circular')),
    ]),
    AutoGrid(minWidth: 210, children: [
      StatCard(icon: Icons.article_outlined, label: 'Total created', value: '${data.circulars.length}'),
      StatCard(icon: Icons.check_circle_outline, label: 'Published', value: '${data.active.length}', hint: 'Visible to students', color: AppColors.green),
      StatCard(icon: Icons.inventory_2_outlined, label: 'Archived', value: '${data.archived.length}', hint: 'Expired / unpublished', color: AppColors.muted),
      StatCard(icon: Icons.task_alt, label: 'Acknowledgement rate', value: '${(data.ackRate * 100).round()}%', hint: '${data.pendingTotal} pending', color: AppColors.amber),
    ]),
    const SizedBox(height: 20),
    twoColumns(
      _panel('Manage circulars', _recentList(data, onEdit),
          trailing: TextButton(onPressed: onManage, child: const Text('View all'))),
      _panel('Student acknowledgement statistics', ackStats(data)),
      leftFlex: 3, rightFlex: 2,
    ),
  ]);
}

class AdminDashboard extends StatelessWidget {
  final AppUser user;
  final StaffData data;
  final VoidCallback onCreate, onManage, onUsers, onAnalytics;
  final ValueChanged<Circular> onEdit;
  const AdminDashboard({super.key, required this.user, required this.data, required this.onCreate, required this.onManage, required this.onUsers, required this.onAnalytics, required this.onEdit});

  Widget activityFeed() {
    final list = recentActivities(data);
    if (list.isEmpty) return const Text('Nothing has happened yet.', style: TextStyle(color: AppColors.muted));
    return Column(children: [
      for (final a in list)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 34, height: 34,
              decoration: BoxDecoration(color: (a.isAck ? AppColors.green : AppColors.royal).withValues(alpha: 0.1), shape: BoxShape.circle),
              child: Icon(a.isAck ? Icons.task_alt : Icons.campaign_outlined, size: 17, color: a.isAck ? AppColors.green : AppColors.royal),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                Text(ago(a.time), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ]),
            ),
          ]),
        ),
    ]);
  }

  Widget monthly() {
    final months = data.lastMonths(6);
    return ColumnChart(labels: [for (final m in months) monthName(m.month)], values: [for (final v in data.monthlyCounts(6)) v.toDouble()]);
  }

  Widget priorityMix() {
    final segs = [
      for (final p in priorities) Segment(p, data.circulars.where((c) => c.priority == p).length.toDouble(), priorityColor(p)),
    ];
    return Column(children: [
      DonutChart(segments: segs, centerValue: '${data.circulars.length}', centerLabel: 'circulars'),
      const SizedBox(height: 16),
      Legend(segs),
    ]);
  }

  Widget userSummary() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    ProgressRow('Students', data.students.length.toDouble(), data.users.length.toDouble(), trailing: '${data.students.length}'),
    ProgressRow('Faculty', data.facultyCount.toDouble(), data.users.length.toDouble(), color: AppColors.navy, trailing: '${data.facultyCount}'),
    ProgressRow('Admins', data.adminCount.toDouble(), data.users.length.toDouble(), color: AppColors.amber, trailing: '${data.adminCount}'),
    const SizedBox(height: 8),
    if (data.awaiting > 0) Pill('${data.awaiting} awaiting staff approval', AppColors.amber, icon: Icons.hourglass_empty),
    const SizedBox(height: 12),
    OutlinedButton.icon(onPressed: onUsers, icon: const Icon(Icons.manage_accounts_outlined, size: 18), label: const Text('Open user management')),
  ]);

  @override
  Widget build(BuildContext context) => PageScroll(children: [
    PageHeader('Admin dashboard', subtitle: 'Users, circulars and engagement at a glance.', actions: [
      OutlinedButton.icon(onPressed: onAnalytics, icon: const Icon(Icons.insights_outlined, size: 18), label: const Text('Analytics and reports')),
      FilledButton.icon(onPressed: onCreate, icon: const Icon(Icons.add), label: const Text('Create New Circular')),
    ]),
    AutoGrid(minWidth: 220, children: [
      StatCard(icon: Icons.school_outlined, label: 'Total students', value: '${data.students.length}'),
      StatCard(icon: Icons.badge_outlined, label: 'Total faculty', value: '${data.facultyCount}', hint: data.awaiting > 0 ? '${data.awaiting} awaiting approval' : null, color: AppColors.navy),
      StatCard(icon: Icons.article_outlined, label: 'Total circulars', value: '${data.circulars.length}', hint: '${data.active.length} published', color: AppColors.green),
      StatCard(icon: Icons.pending_actions_outlined, label: 'Pending acknowledgements', value: '${data.pendingTotal}', hint: 'On active circulars', color: AppColors.red),
    ]),
    const SizedBox(height: 20),
    twoColumns(
      _panel('Circulars per month', monthly()),
      _panel('Priority mix', priorityMix()),
      leftFlex: 3, rightFlex: 2,
    ),
    const SizedBox(height: 20),
    twoColumns(
      _panel('Recent activities', activityFeed()),
      _panel('Circular management', _recentList(data, onEdit), trailing: TextButton(onPressed: onManage, child: const Text('Manage all'))),
      leftFlex: 1, rightFlex: 1,
    ),
    const SizedBox(height: 20),
    twoColumns(
      _panel('User management', userSummary()),
      _panel('Acknowledgement statistics', ackStats(data), trailing: TextButton(onPressed: onAnalytics, child: const Text('Reports'))),
      leftFlex: 2, rightFlex: 3,
    ),
  ]);
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart';
import '../models.dart';
import '../ui.dart';
import 'dashboards.dart';
import 'staff_data.dart';

/// Admin: charts and a report that can be copied into Excel or Google Sheets.
class AnalyticsView extends StatelessWidget {
  final StaffData data;
  const AnalyticsView({super.key, required this.data});

  String csvCell(String v) => '"${v.replaceAll('"', '""')}"';

  String report() {
    final rows = <String>[
      'Title,Category,Priority,Department,Class,Date,Status,Targeted,Opened,Listened,Acknowledged',
      for (final c in data.recent)
        [
          csvCell(c.title), csvCell(c.category), c.priority, deptLabel(c.department), csvCell(describeTarget(c.targetClass)), fmt(c.date), statusOf(c),
          '${data.targeted(c)}', '${data.count(c, 'opened')}', '${data.count(c, 'listened')}', '${data.count(c, 'acknowledged')}',
        ].join(','),
    ];
    return rows.join('\n');
  }

  Future<void> copyReport(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: report()));
    if (context.mounted) toast(context, 'Report copied. Paste it into Excel or Google Sheets.');
  }

  Widget panel(String title, Widget child) => AppCard(
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [SectionTitle(title), child]),
  );

  @override
  Widget build(BuildContext context) {
    final cs = data.circulars;
    final months = data.lastMonths(6);
    var targeted = 0, opened = 0, listened = 0, acked = 0;
    for (final c in cs) {
      targeted += data.targeted(c);
      opened += data.count(c, 'opened');
      listened += data.count(c, 'listened');
      acked += data.count(c, 'acknowledged');
    }
    final segs = [for (final p in priorities) Segment(p, cs.where((c) => c.priority == p).length.toDouble(), priorityColor(p))];
    final byCategory = [for (final k in categories) MapEntry(k, cs.where((c) => c.category == k).length)];
    return PageScroll(children: [
      PageHeader('Analytics and reports', subtitle: 'Circular activity and student engagement.', actions: [
        FilledButton.icon(onPressed: () => copyReport(context), icon: const Icon(Icons.copy_all_outlined, size: 18), label: const Text('Copy report (CSV)')),
      ]),
      AutoGrid(minWidth: 210, children: [
        StatCard(icon: Icons.article_outlined, label: 'Circulars', value: '${cs.length}', hint: '${data.active.length} active'),
        StatCard(icon: Icons.visibility_outlined, label: 'Opened', value: targeted == 0 ? '0%' : '${(opened / targeted * 100).round()}%', hint: '$opened of $targeted', color: AppColors.green),
        StatCard(icon: Icons.volume_up_outlined, label: 'Listened', value: targeted == 0 ? '0%' : '${(listened / targeted * 100).round()}%', hint: '$listened of $targeted', color: AppColors.navy),
        StatCard(icon: Icons.task_alt, label: 'Acknowledgement rate', value: '${(data.ackRate * 100).round()}%', hint: '${data.pendingTotal} pending', color: AppColors.amber),
      ]),
      const SizedBox(height: 20),
      twoColumns(
        panel('Circulars per month', ColumnChart(labels: [for (final m in months) monthName(m.month)], values: [for (final v in data.monthlyCounts(6)) v.toDouble()])),
        panel('Priority mix', Column(children: [
          DonutChart(segments: segs, centerValue: '${cs.length}', centerLabel: 'circulars'),
          const SizedBox(height: 16),
          Legend(segs),
        ])),
        leftFlex: 3, rightFlex: 2,
      ),
      const SizedBox(height: 20),
      twoColumns(
        panel('Engagement funnel', Column(children: [
          ProgressRow('Targeted students', targeted.toDouble(), targeted.toDouble(), color: AppColors.navy, trailing: '$targeted'),
          ProgressRow('Opened', opened.toDouble(), targeted.toDouble(), trailing: '$opened'),
          ProgressRow('Listened', listened.toDouble(), targeted.toDouble(), color: AppColors.amber, trailing: '$listened'),
          ProgressRow('Acknowledged', acked.toDouble(), targeted.toDouble(), color: AppColors.green, trailing: '$acked'),
        ])),
        panel('Circulars by category', Column(children: [
          for (final e in byCategory) ProgressRow(e.key, e.value.toDouble(), cs.length.toDouble(), trailing: '${e.value}'),
        ])),
        leftFlex: 1, rightFlex: 1,
      ),
      const SizedBox(height: 20),
      panel('Acknowledgement by circular', ackStats(data, take: 10)),
    ]);
  }
}

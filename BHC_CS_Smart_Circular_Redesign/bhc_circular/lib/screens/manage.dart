import 'package:flutter/material.dart';
import '../main.dart';
import '../models.dart';
import '../services/backend.dart';
import '../ui.dart';
import 'detail.dart';
import 'staff_data.dart';

// ---------- actions shared by the dashboards and the Manage page ----------

void previewCircular(BuildContext context, Circular c) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => DetailScreen(c, preview: true)));

Future<void> confirmDelete(BuildContext context, Circular c) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Delete circular?'),
      content: Text('"${c.title}" will be removed for all students. This cannot be undone.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.red), onPressed: () => Navigator.pop(d, true), child: const Text('Delete')),
      ],
    ),
  );
  if (yes != true) return;
  try {
    await Backend.delete(c.id);
    if (context.mounted) toast(context, 'Deleted');
  } catch (e) {
    if (context.mounted) toast(context, e);
  }
}

/// Unpublish = archive (the circular expires and students stop seeing it as active). Publish again = valid for 30 more days.
Future<void> toggleArchive(BuildContext context, Circular c) async {
  final wasArchived = c.expired;
  final u = c.copy();
  u.expiryDate = wasArchived ? DateTime.now().add(const Duration(days: 30)) : DateTime.now().subtract(const Duration(days: 2));
  try {
    await Backend.save(u);
    if (context.mounted) toast(context, wasArchived ? 'Published again (valid for 30 days)' : 'Archived');
  } catch (e) {
    if (context.mounted) toast(context, e);
  }
}

Future<void> showStats(BuildContext context, Circular c) => showModalBottomSheet(
  context: context,
  backgroundColor: Colors.white,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
  builder: (sheet) => FutureBuilder<Map<String, int>>(
    future: Backend.stats(c),
    builder: (_, s) => Padding(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        const Text('Student statistics', style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 16),
        if (s.hasError) Text('${s.error}')
        else if (!s.hasData) const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
        else ...[
          for (final e in s.data!.entries)
            ProgressRow(e.key, e.value.toDouble(), (s.data!['Targeted'] ?? 0).toDouble(), trailing: '${e.value}'),
        ],
      ]),
    ),
  ),
);

// ---------- compact row used on the dashboards ----------

class MiniCircularRow extends StatelessWidget {
  final Circular c;
  final VoidCallback onEdit;
  const MiniCircularRow(this.c, {super.key, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final st = statusOf(c);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => previewCircular(context, c),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(color: AppColors.sky, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.article_outlined, color: AppColors.royal, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${c.category}  |  ${fmt(c.date)}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
            ]),
          ),
          const SizedBox(width: 8),
          Pill(st, statusColor(st)),
          IconButton(tooltip: 'Edit', iconSize: 20, visualDensity: VisualDensity.compact, icon: const Icon(Icons.edit_outlined), onPressed: onEdit),
        ]),
      ),
    );
  }
}

// ---------- Manage circulars ----------

class ManageView extends StatefulWidget {
  final StaffData data;
  final VoidCallback onCreate;
  final ValueChanged<Circular> onEdit;
  const ManageView({super.key, required this.data, required this.onCreate, required this.onEdit});
  @override
  State<ManageView> createState() => _ManageState();
}

class _ManageState extends State<ManageView> {
  final search = TextEditingController();
  String status = 'All', category = 'All';

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  List<Circular> get filtered {
    final q = search.text.toLowerCase().trim();
    return widget.data.recent.where((c) {
      if (status != 'All' && statusOf(c) != status) return false;
      if (category != 'All' && c.category != category) return false;
      return q.isEmpty || '${c.title} ${c.content} ${c.category} ${describeTarget(c.targetClass)} ${deptLabel(c.department)}'.toLowerCase().contains(q);
    }).toList();
  }

  Widget actions(Circular c) => Row(mainAxisSize: MainAxisSize.min, children: [
    IconButton(tooltip: 'Preview', iconSize: 20, visualDensity: VisualDensity.compact, icon: const Icon(Icons.visibility_outlined), onPressed: () => previewCircular(context, c)),
    IconButton(tooltip: 'Edit', iconSize: 20, visualDensity: VisualDensity.compact, icon: const Icon(Icons.edit_outlined), onPressed: () => widget.onEdit(c)),
    IconButton(tooltip: 'Statistics', iconSize: 20, visualDensity: VisualDensity.compact, icon: const Icon(Icons.bar_chart_rounded), onPressed: () => showStats(context, c)),
    IconButton(
      tooltip: c.expired ? 'Publish again' : 'Unpublish (archive)',
      iconSize: 20, visualDensity: VisualDensity.compact,
      icon: Icon(c.expired ? Icons.unarchive_outlined : Icons.archive_outlined),
      onPressed: () => toggleArchive(context, c)),
    IconButton(tooltip: 'Delete', iconSize: 20, visualDensity: VisualDensity.compact, icon: const Icon(Icons.delete_outline, color: AppColors.red), onPressed: () => confirmDelete(context, c)),
  ]);

  Widget tableRow(Circular c) {
    final st = statusOf(c);
    return InkWell(
      onTap: () => previewCircular(context, c),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          Expanded(
            flex: 5,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${c.category}  |  ${c.priority}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
            ]),
          ),
          Expanded(flex: 3, child: Text(describeTarget(c.targetClass), maxLines: 2, overflow: TextOverflow.ellipsis)),
          Expanded(flex: 2, child: Text(fmt(c.date))),
          SizedBox(width: 110, child: Align(alignment: Alignment.centerLeft, child: Pill(st, statusColor(st)))),
          SizedBox(width: 212, child: Align(alignment: Alignment.centerRight, child: actions(c))),
        ]),
      ),
    );
  }

  Widget header() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: const BoxDecoration(color: AppColors.bg, border: Border(bottom: BorderSide(color: AppColors.line))),
    child: const Row(children: [
      Expanded(flex: 5, child: Text('CIRCULAR', style: _head)),
      Expanded(flex: 3, child: Text('AUDIENCE', style: _head)),
      Expanded(flex: 2, child: Text('DATE', style: _head)),
      SizedBox(width: 110, child: Text('STATUS', style: _head)),
      SizedBox(width: 212, child: Align(alignment: Alignment.centerRight, child: Text('ACTIONS', style: _head))),
    ]),
  );

  Widget card(Circular c) {
    final st = statusOf(c);
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
          const SizedBox(width: 8),
          Pill(st, statusColor(st)),
        ]),
        const SizedBox(height: 6),
        Text('${c.category}  |  ${c.priority}  |  ${fmt(c.date)}\n${describeTarget(c.targetClass)}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.5)),
        const SizedBox(height: 8),
        actions(c),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = filtered;
    final total = widget.data.circulars.length;
    return PageScroll(children: [
      PageHeader('Manage circulars', subtitle: '$total circulars. Edit, preview, unpublish or delete.', actions: [
        FilledButton.icon(onPressed: widget.onCreate, icon: const Icon(Icons.add), label: const Text('Create New Circular')),
      ]),
      LayoutBuilder(builder: (context, c) {
        final searchBox = TextField(
          controller: search,
          onChanged: (_) => setState(() {}),
          decoration: fieldDecoration('Search circulars', icon: Icons.search),
        );
        final st = DropdownButtonFormField<String>(
          key: ValueKey('st$status'), initialValue: status, isExpanded: true, decoration: fieldDecoration('Status'),
          items: [for (final s in const ['All', 'Published', 'Archived']) DropdownMenuItem(value: s, child: Text(s))],
          onChanged: (v) => setState(() => status = v ?? 'All'));
        final cat = DropdownButtonFormField<String>(
          key: ValueKey('ct$category'), initialValue: category, isExpanded: true, decoration: fieldDecoration('Category'),
          items: [for (final s in ['All', ...categories]) DropdownMenuItem(value: s, child: Text(s))],
          onChanged: (v) => setState(() => category = v ?? 'All'));
        if (c.maxWidth < 720) {
          return Column(children: [searchBox, const SizedBox(height: 12), Row(children: [Expanded(child: st), const SizedBox(width: 12), Expanded(child: cat)])]);
        }
        return Row(children: [
          Expanded(flex: 3, child: searchBox),
          const SizedBox(width: 12),
          SizedBox(width: 180, child: st),
          const SizedBox(width: 12),
          SizedBox(width: 200, child: cat),
        ]);
      }),
      const SizedBox(height: 8),
      const Wrap(spacing: 8, children: [
        Pill('Published = visible to students', AppColors.green),
        Pill('Archived = expired / unpublished', AppColors.muted),
      ]),
      const SizedBox(height: 16),
      if (list.isEmpty)
        AppCard(
          child: EmptyState(
            icon: Icons.inbox_outlined,
            title: 'No circulars found',
            message: total == 0 ? 'Create your first circular to get started.' : 'Try changing the search or filters.',
            action: FilledButton.icon(onPressed: widget.onCreate, icon: const Icon(Icons.add), label: const Text('Create New Circular')),
          ),
        )
      else
        LayoutBuilder(builder: (context, c) {
          if (c.maxWidth < 900) {
            return Column(children: [for (final x in list) Padding(padding: const EdgeInsets.only(bottom: 12), child: card(x))]);
          }
          return AppCard(
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Column(children: [
                header(),
                for (var i = 0; i < list.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  tableRow(list[i]),
                ],
              ]),
            ),
          );
        }),
    ]);
  }
}

const _head = TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.muted, letterSpacing: 0.6);

import 'package:flutter/material.dart';
import 'models.dart';
import 'ui.dart';

/// Student: picks exactly one course, year and section (three linked drop-downs).
class SingleClassSelect extends StatelessWidget {
  final String? value; // the saved class key, or null / not valid for "nothing chosen yet"
  final ValueChanged<String> onChanged;
  const SingleClassSelect({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final current = value == null ? null : groupOf(value!);
    final group = current ?? classGroups.first;
    final section = current != null ? value!.substring(value!.lastIndexOf(' - ') + 3) : group.sections.first;
    final years = [for (final g in classGroups) if (g.course == group.course) g];

    Widget drop(String label, IconData icon, String v, List<String> items, ValueChanged<String> set) =>
        DropdownButtonFormField<String>(
          key: ValueKey('$label$v${group.course}${group.year}'),
          initialValue: v,
          isExpanded: true,
          decoration: fieldDecoration(label, icon: icon),
          items: [for (final i in items) DropdownMenuItem(value: i, child: Text(i, overflow: TextOverflow.ellipsis))],
          onChanged: (x) { if (x != null) set(x); },
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      drop('Course', Icons.school_outlined, group.course, courseNames, (c) {
        final g = classGroups.firstWhere((g) => g.course == c);
        onChanged(g.keyOf(g.sections.first));
      }),
      const SizedBox(height: 14),
      drop('Year', Icons.event_note_outlined, group.year, [for (final g in years) g.year], (y) {
        final g = years.firstWhere((g) => g.year == y);
        onChanged(g.keyOf(g.sections.first));
      }),
      const SizedBox(height: 14),
      drop('Section', Icons.groups_outlined, section, group.sections, (s) => onChanged(group.keyOf(s))),
    ]);
  }
}

/// Faculty and admin: choose any sections, grouped by course and year, with Select All and Deselect All.
class ClassPicker extends StatelessWidget {
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  const ClassPicker({super.key, required this.selected, required this.onChanged});

  void toggleSection(String key) {
    final next = {...selected};
    if (!next.remove(key)) next.add(key);
    onChanged(next);
  }

  void toggleGroup(ClassGroup g) {
    final next = {...selected};
    final all = g.keys.every(selected.contains);
    if (all) {
      next.removeAll(g.keys);
    } else {
      next.addAll(g.keys);
    }
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final total = allClassKeys.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Pill('${selected.length} of $total sections selected', selected.isEmpty ? AppColors.red : AppColors.royal),
        OutlinedButton.icon(
          style: compactOutlined(),
          onPressed: () => onChanged(allClassKeys.toSet()),
          icon: const Icon(Icons.done_all, size: 18), label: const Text('Select All')),
        OutlinedButton.icon(
          style: compactOutlined(),
          onPressed: selected.isEmpty ? null : () => onChanged(<String>{}),
          icon: const Icon(Icons.remove_done_outlined, size: 18), label: const Text('Deselect All')),
      ]),
      for (final course in courseNames) ...[
        const SizedBox(height: 18),
        Text(course, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 8),
        for (final g in classGroups.where((g) => g.course == course))
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(g.year, style: const TextStyle(fontWeight: FontWeight.w600))),
                TextButton(
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  onPressed: () => toggleGroup(g),
                  child: Text(g.keys.every(selected.contains) ? 'Clear year' : 'Select year')),
              ]),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in g.sections)
                  FilterChip(
                    label: Text('Section $s'),
                    selected: selected.contains(g.keyOf(s)),
                    selectedColor: AppColors.royal,
                    checkmarkColor: Colors.white,
                    backgroundColor: Colors.white,
                    labelStyle: TextStyle(
                      color: selected.contains(g.keyOf(s)) ? Colors.white : AppColors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) => toggleSection(g.keyOf(s)),
                  ),
              ]),
            ]),
          ),
      ],
    ]);
  }
}

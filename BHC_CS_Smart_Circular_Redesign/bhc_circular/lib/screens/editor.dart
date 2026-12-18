import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../class_picker.dart';
import '../main.dart';
import '../models.dart';
import '../services/ai.dart';
import '../services/backend.dart';
import '../services/voice.dart';
import '../ui.dart';

/// Create / edit circular: clean form on one side and a live preview on the other.
class CircularEditor extends StatefulWidget {
  final AppUser user;
  final Circular? existing;
  /// Called after a successful publish so the screen can return to the circular list.
  final VoidCallback onDone;
  const CircularEditor(this.user, this.existing, {super.key, required this.onDone});
  @override
  State<CircularEditor> createState() => _EditorState();
}

class _EditorState extends State<CircularEditor> {
  late final Circular c = widget.existing?.copy() ?? Circular();
  late final title = TextEditingController(text: c.title), content = TextEditingController(text: c.content),
      gist = TextEditingController(text: c.gist), link = TextEditingController(text: c.link);
  Uint8List? file;
  bool busy = false, listening = false, showPreview = false;
  String busyText = '';
  late Set<String> audience = widget.existing == null ? <String>{} : targetKeys(c.targetClass); // the chosen sections
  bool gistAuto = false; // true while the gist in the box was generated, not typed by the staff member
  String gistSource = ''; // the typed content the generated gist was made from

  @override
  void initState() {
    super.initState();
    for (final t in [title, content, gist, link]) { t.addListener(refresh); }
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Voice.stopListening();
    for (final t in [title, content, gist, link]) { t.removeListener(refresh); t.dispose(); }
    super.dispose();
  }

  bool get hasAttachment => file != null || c.attachmentUrl.isNotEmpty;

  Future<void> mic() async {
    if (listening) {
      await Voice.stopListening();
      return setState(() => listening = false);
    }
    final before = content.text;
    final ok = await Voice.listen((t, done) {
      if (!mounted) return;
      content.text = '$before $t'.trim();
      if (done) setState(() => listening = false);
    });
    if (!mounted) return;
    if (!ok) return toast(context, 'Speech recognition is not available');
    setState(() => listening = true);
  }

  Future<void> run(Future<void> Function() job, [String text = 'Working...']) async {
    setState(() { busy = true; busyText = text; });
    try { await job(); } catch (e) { if (mounted) toast(context, e); }
    if (mounted) setState(() => busy = false);
  }

  /// Makes the gist from the typed content only. The attachment is never read.
  Future<void> makeGist() async {
    final body = content.text.trim();
    if (body.isEmpty) throw 'Type the circular content first, then the gist can be made from it';
    gist.text = await AiService.gist(body);
    gistAuto = true;
    gistSource = body;
  }

  Future<void> pick() async {
    final r = await FilePicker.platform.pickFiles(withData: true, type: FileType.custom,
        allowedExtensions: ['pdf', 'doc', 'docx', 'jpg', 'jpeg', 'png', 'xls', 'xlsx']);
    final f = r?.files.single;
    if (f?.bytes == null) return;
    if (f!.size > 10 * 1024 * 1024) { if (mounted) toast(context, 'File must be under 10 MB'); return; }
    setState(() { file = f.bytes; c.attachmentName = f.name; });
  }

  void removeAttachment() => setState(() {
    file = null;
    c.attachmentName = '';
    c.attachmentUrl = '';
  });

  Future<void> publish() => run(() async {
    final t = title.text.trim(), body = content.text.trim(), raw = link.text.trim();
    if (t.isEmpty) throw 'Title is required';
    if (audience.isEmpty) throw 'Select at least one class or section for this circular';
    if (body.isEmpty && gist.text.trim().isEmpty) throw 'Content or gist is required. The gist is compulsory.';
    if (c.expiryDate.isBefore(DateTime(c.date.year, c.date.month, c.date.day))) {
      throw 'The expiry date cannot be before the circular date';
    }
    c.title = t;
    c.targetClass = encodeTarget(audience);
    c.department = 'CS'; // Computer Science is the only department
    c.link = raw.isEmpty || RegExp(r'^https?://', caseSensitive: false).hasMatch(raw) ? raw : 'https://$raw';
    link.text = c.link;
    // The gist is compulsory. Make it from the typed content when the box is empty,
    // or when a generated gist is out of date because the content changed.
    if (body.isNotEmpty && (gist.text.trim().isEmpty || (gistAuto && gistSource != body))) {
      if (mounted) setState(() => busyText = 'Making the gist...');
      try { await makeGist(); } catch (e) {
        gist.text = AiService.fallbackGist(body);
        if (mounted) toast(context, 'AI is not available, so a short gist was taken from your content. Check it before publishing next time.');
      }
    }
    if (gist.text.trim().isEmpty) throw 'The gist is compulsory';
    // No typed content (only a gist): the gist is also used as the content.
    if (body.isEmpty) content.text = gist.text.trim();
    c.content = content.text.trim();
    c.gist = gist.text.trim();
    if (file != null) {
      c.attachmentUrl = await Backend.upload(c.attachmentName, file!);
      file = null;
    }
    final pushed = await Backend.save(c);
    if (mounted) {
      toast(context, widget.existing != null ? 'Updated' : pushed ? 'Published' : 'Published, but the push notification failed');
      widget.onDone();
    }
  }, 'Saving...');

  Widget drop(String label, String value, List<String> items, void Function(String) set) => DropdownButtonFormField<String>(
    initialValue: value, key: ValueKey('$label$value'), isExpanded: true, decoration: fieldDecoration(label),
    items: [for (final i in items) DropdownMenuItem(value: i, child: Text(i, overflow: TextOverflow.ellipsis))],
    onChanged: (v) => setState(() => set(v!)));

  Widget dateTile(String label, DateTime value, void Function(DateTime) set) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () async {
      final d = await showDatePicker(context: context, initialDate: value, firstDate: DateTime(2020), lastDate: DateTime(2035));
      if (d != null) setState(() => set(d));
    },
    child: InputDecorator(decoration: fieldDecoration(label, icon: Icons.calendar_today_outlined), child: Text(fmt(value))),
  );

  Widget section(String title, IconData icon, List<Widget> children) => AppCard(
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Container(width: 34, height: 34, decoration: BoxDecoration(color: AppColors.sky, borderRadius: BorderRadius.circular(10)), child: Icon(icon, size: 18, color: AppColors.royal)),
        const SizedBox(width: 10),
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ]),
      const SizedBox(height: 16),
      ...children,
    ]),
  );

  Widget gap([double h = 14]) => SizedBox(height: h);

  Widget attachmentBox() => c.attachmentName.isEmpty
      ? InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: busy ? null : pick,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 24),
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.royal.withValues(alpha: 0.35))),
            child: const Column(children: [
              Icon(Icons.cloud_upload_outlined, color: AppColors.royal, size: 32),
              SizedBox(height: 8),
              Text('Upload PDF or file', style: TextStyle(fontWeight: FontWeight.w600)),
              Text('PDF, Word, Excel, JPG or PNG, up to 10 MB', style: TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
          ),
        )
      : Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
          child: Row(children: [
            const Icon(Icons.description_outlined, color: AppColors.royal),
            const SizedBox(width: 10),
            Expanded(child: Text(c.attachmentName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
            TextButton(onPressed: busy ? null : pick, child: const Text('Replace')),
            IconButton(tooltip: 'Remove', icon: const Icon(Icons.close), onPressed: busy ? null : removeAttachment),
          ]),
        );

  Widget form() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    section('Circular details', Icons.edit_note_outlined, [
      TextField(controller: title, decoration: fieldDecoration('Title', icon: Icons.title)),
      gap(),
      Row(children: [
        Expanded(
          child: SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'en', label: Text('English')), ButtonSegment(value: 'ta', label: Text('தமிழ்'))],
            selected: {Voice.lang}, onSelectionChanged: (v) => setState(() => Voice.lang = v.first)),
        ),
        const SizedBox(width: 10),
        FilledButton.tonalIcon(style: compactFilled(), onPressed: mic, icon: Icon(listening ? Icons.stop : Icons.mic_none_rounded, size: 18), label: Text(listening ? 'Stop' : 'Speak')),
      ]),
      gap(10),
      TextField(controller: content, minLines: 6, maxLines: 12, decoration: fieldDecoration('Description / content (rough notes are fine)')),
      gap(),
      TextField(controller: gist, minLines: 2, maxLines: 4, onChanged: (_) => gistAuto = false,
          decoration: fieldDecoration('Gist (required)', hint: 'Leave empty and it is made from the content above')),
      gap(10),
      Wrap(spacing: 10, runSpacing: 10, children: [
        OutlinedButton.icon(
          style: compactOutlined(),
          onPressed: busy ? null : () => run(makeGist, 'Making the gist...'),
          icon: const Icon(Icons.auto_awesome_outlined, size: 18), label: const Text('Generate gist from content')),
        OutlinedButton.icon(
          style: compactOutlined(),
          onPressed: busy ? null : () => run(() async {
            if (title.text.trim().isEmpty && content.text.trim().isEmpty) throw 'Enter the title or content first';
            final r = await AiService.classify('${title.text}\n${content.text}');
            c..category = r['category']!..priority = r['priority']!;
          }),
          icon: const Icon(Icons.sell_outlined, size: 18), label: const Text('Auto classify')),
      ]),
    ]),
    gap(16),
    section('Audience (who receives it)', Icons.groups_outlined, [
      InputDecorator(
        decoration: fieldDecoration('Department'),
        child: const Text('Computer Science'),
      ),
      gap(),
      ClassPicker(selected: audience, onChanged: (v) => setState(() => audience = v)),
    ]),
    gap(16),
    section('Category and priority', Icons.sell_outlined, [
      AutoGrid(minWidth: 220, gap: 14, children: [
        drop('Category', c.category, categories, (v) => c.category = v),
        drop('Priority', c.priority, priorities, (v) => c.priority = v),
      ]),
    ]),
    gap(16),
    section('Attachment (optional)', Icons.attach_file, [attachmentBox()]),
    gap(16),
    section('Publishing options', Icons.send_outlined, [
      AutoGrid(minWidth: 220, gap: 14, children: [
        dateTile('Circular date', c.date, (d) => c.date = d),
        dateTile('Expiry date', c.expiryDate, (d) => c.expiryDate = d),
      ]),
      gap(),
      TextField(controller: link, decoration: fieldDecoration('Link (optional)', icon: Icons.link)),
      gap(6),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Acknowledgement required', style: TextStyle(fontWeight: FontWeight.w600)),
        subtitle: const Text('Students must confirm they have read it'),
        value: c.ackRequired, onChanged: (v) => setState(() => c.ackRequired = v)),
    ]),
    gap(20),
    Wrap(spacing: 12, runSpacing: 12, children: [
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
        onPressed: busy || listening ? null : publish,
        icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send_rounded, size: 18),
        label: Text(busy ? busyText : widget.existing == null ? 'Publish circular' : 'Save changes')),
      OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
        onPressed: busy ? null : widget.onDone, child: const Text('Cancel')),
    ]),
  ]);

  /// Live preview: shows the circular the way students will see it, updated while typing.
  Widget preview() {
    final t = title.text.trim();
    final g = gist.text.trim(), body = content.text.trim();
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.visibility_outlined, size: 18, color: AppColors.royal),
          const SizedBox(width: 8),
          const Text('Live preview', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.royal)),
          const Spacer(),
          if (busy) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
        ]),
        const SizedBox(height: 16),
        Wrap(spacing: 6, runSpacing: 6, children: [
          Pill(c.category, AppColors.navy),
          Pill(c.priority, priorityColor(c.priority), icon: priorityIcon(c.priority)),
          if (c.ackRequired) const Pill('Acknowledge', AppColors.green, icon: Icons.task_alt),
        ]),
        const SizedBox(height: 12),
        Text(t.isEmpty ? 'Circular title' : t,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.25, color: t.isEmpty ? AppColors.muted : AppColors.ink)),
        const SizedBox(height: 8),
        Wrap(spacing: 14, runSpacing: 4, children: [
          Text(fmt(c.date), style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
          Text(audience.isEmpty ? 'Select the audience' : 'Computer Science | ${describeTarget(encodeTarget(audience))}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
          Text('Valid until ${fmt(c.expiryDate)}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
        ]),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.sky, borderRadius: BorderRadius.circular(12)),
          child: Text(g.isEmpty ? 'The gist is required. It is made from your content above.' : g,
              style: TextStyle(height: 1.5, color: g.isEmpty ? AppColors.muted : AppColors.ink)),
        ),
        const SizedBox(height: 14),
        Text(body.isEmpty ? 'Your circular content will appear here.' : body,
            style: TextStyle(height: 1.6, color: body.isEmpty ? AppColors.muted : AppColors.ink)),
        if (c.attachmentName.isNotEmpty) ...[
          const SizedBox(height: 14),
          Row(children: [
            const Icon(Icons.attach_file, size: 18, color: AppColors.royal),
            const SizedBox(width: 6),
            Expanded(child: Text(c.attachmentName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        ],
        if (link.text.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.link, size: 18, color: AppColors.royal),
            const SizedBox(width: 6),
            Expanded(child: Text(link.text.trim(), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.user.isStaff) return const EmptyState(icon: Icons.lock_outline, title: 'Staff only', message: 'Only Faculty or Admin can publish.');
    return PageScroll(children: [
      PageHeader(widget.existing == null ? 'Create circular' : 'Edit circular',
          subtitle: 'Fill in the details. The preview on the right shows what students will see.'),
      LayoutBuilder(builder: (context, box) {
        if (box.maxWidth >= 1000) {
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 6, child: form()),
            const SizedBox(width: 24),
            Expanded(flex: 4, child: preview()),
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Form'), icon: Icon(Icons.edit_outlined)),
              ButtonSegment(value: true, label: Text('Preview'), icon: Icon(Icons.visibility_outlined)),
            ],
            selected: {showPreview}, onSelectionChanged: (v) => setState(() => showPreview = v.first)),
          gap(16),
          showPreview ? preview() : form(),
        ]);
      }),
    ]);
  }
}

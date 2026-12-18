import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../main.dart';
import '../models.dart';
import '../services/ai.dart';
import '../services/backend.dart';
import '../services/voice.dart';
import '../ui.dart';

class DetailScreen extends StatefulWidget {
  final Circular c;
  /// Staff preview: nothing is tracked and the Acknowledge button is hidden.
  final bool preview;
  const DetailScreen(this.c, {super.key, this.preview = false});
  @override
  State<DetailScreen> createState() => _DetailState();
}

class _DetailState extends State<DetailScreen> {
  String? extra, extraTitle;
  final attachmentCache = <String, String>{}; // the attachment's text per language, read once and reused
  bool acked = false, busy = false;
  Circular get c => widget.c;

  @override
  void initState() {
    super.initState();
    if (widget.preview) return;
    Backend.track(c.id, 'opened').catchError((_) {});
    Backend.myStatus().first.then((m) {
      if (mounted) setState(() => acked = m[c.id]?['acknowledged'] == true);
    }).catchError((_) {});
  }

  @override
  void dispose() { Voice.stop(); super.dispose(); }

  void track(String s) {
    if (!widget.preview) Backend.track(c.id, s).catchError((_) {});
  }

  /// Reads [text] in the chosen language (translating first when needed).
  Future<void> listen(String text) async {
    setState(() => busy = true);
    await Voice.sayWithToast(context, text);
    // Show the text that is being read when it was translated for the voice.
    if (mounted && Voice.lastText.isNotEmpty && Voice.lastText != text) {
      setState(() { extra = Voice.lastText; extraTitle = Voice.lang == 'ta' ? 'Tamil text being read' : 'English text being read'; });
    }
    track('listened');
    if (mounted) setState(() => busy = false);
  }

  Future<void> ai(String title, Future<String> Function() job) async {
    setState(() => busy = true);
    try {
      final r = await job();
      extra = r;
      extraTitle = title;
    } catch (e) {
      if (mounted) toast(context, e);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<Uint8List> attachmentBytes() => Backend.downloadAttachment(c.attachmentUrl);

  /// The readable text of the attached file (PDF, image, Word, Excel), read by AI once.
  Future<String> attachmentText() async {
    final lang = Voice.lang;
    final cached = attachmentCache[lang];
    if (cached != null) return cached;
    final t = await AiService.attachmentText(c.attachmentName, await attachmentBytes(), lang: lang);
    attachmentCache[lang] = t;
    return t;
  }

  Widget label(String t) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(t, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)));

  Widget meta(IconData i, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
    Icon(i, size: 15, color: AppColors.muted),
    const SizedBox(width: 6),
    Text(t, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
  ]);

  Widget transport(IconData i, String tip, VoidCallback f) => IconButton.filledTonal(icon: Icon(i), tooltip: tip, onPressed: f);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    appBar: AppBar(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const Border(bottom: BorderSide(color: AppColors.line)),
      title: Text(widget.preview ? 'Circular preview' : 'Circular', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
    ),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(padding: const EdgeInsets.all(20), children: [
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                Pill(c.category, AppColors.navy),
                Pill(c.priority, priorityColor(c.priority), icon: priorityIcon(c.priority)),
                Pill(statusOf(c), statusColor(statusOf(c))),
              ]),
              const SizedBox(height: 14),
              Text(c.title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, height: 1.25, letterSpacing: -0.3)),
              const SizedBox(height: 12),
              Wrap(spacing: 18, runSpacing: 8, children: [
                meta(Icons.calendar_today_outlined, fmt(c.date)),
                meta(Icons.apartment_outlined, deptLabel(c.department)),
                meta(Icons.groups_outlined, describeTarget(c.targetClass)),
                meta(Icons.event_busy_outlined, 'Valid until ${fmt(c.expiryDate)}'),
              ]),
            ]),
          ),
          const SizedBox(height: 16),
          if (c.gist.isNotEmpty) ...[
            AppCard(
              color: AppColors.sky,
              borderColor: AppColors.royal.withValues(alpha: 0.2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.auto_awesome_outlined, color: AppColors.royal),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Gist', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.royal)),
                    const SizedBox(height: 4),
                    SelectableText(c.gist, style: const TextStyle(height: 1.5)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 16),
          ],
          if (c.content.trim().isNotEmpty && c.content.trim() != c.gist.trim()) ...[
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SectionTitle('Circular details'),
                SelectableText(c.content, style: const TextStyle(height: 1.6, fontSize: 15)),
              ]),
            ),
            const SizedBox(height: 16),
          ],
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SectionTitle('Listen'),
              label('Read aloud in'),
              SegmentedButton<String>(
                segments: const [ButtonSegment(value: 'en', label: Text('English')), ButtonSegment(value: 'ta', label: Text('தமிழ்'))],
                selected: {Voice.lang}, onSelectionChanged: (v) => setState(() => Voice.lang = v.first)),
              const SizedBox(height: 14),
              Wrap(spacing: 10, runSpacing: 10, children: [
                FilledButton.icon(style: compactFilled(), onPressed: busy ? null : () => listen(c.gist.isEmpty ? c.content : c.gist), icon: const Icon(Icons.volume_up_outlined, size: 18), label: const Text('Listen gist')),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                transport(Icons.play_arrow_rounded, 'Play', Voice.resume),
                const SizedBox(width: 6),
                transport(Icons.pause_rounded, 'Pause', Voice.pause),
                const SizedBox(width: 6),
                transport(Icons.stop_rounded, 'Stop', Voice.stop),
                const SizedBox(width: 6),
                transport(Icons.replay_rounded, 'Replay', Voice.replay),
              ]),
              const SizedBox(height: 8),
              LayoutBuilder(builder: (context, box) {
                final volume = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  label('Volume'),
                  Slider(value: Voice.volume, onChanged: (v) => setState(() => Voice.volume = v)),
                ]);
                final speed = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  label('Speed'),
                  Slider(value: Voice.speed, min: 0.2, max: 1, onChanged: (v) => setState(() => Voice.speed = v)),
                ]);
                if (box.maxWidth < 520) return Column(children: [volume, speed]);
                return Row(children: [Expanded(child: volume), const SizedBox(width: 20), Expanded(child: speed)]);
              }),
              if (Voice.voiceName.isNotEmpty)
                Text('Voice: ${Voice.voiceName}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
          ),
          const SizedBox(height: 16),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SectionTitle('Tools'),
              if (busy) const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  LinearProgressIndicator(),
                  SizedBox(height: 6),
                  Text('AI is working. This can take up to a minute for files.', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                ]),
              ),
              Wrap(spacing: 10, runSpacing: 10, children: [
                OutlinedButton.icon(
                  style: compactOutlined(),
                  // The gist exactly as the staff member gave it. No AI, no rephrasing.
                  onPressed: () => setState(() {
                    extra = c.gist.isEmpty ? c.content : c.gist;
                    extraTitle = 'OG content (original gist)';
                  }),
                  icon: const Icon(Icons.article_outlined, size: 18), label: const Text('OG content')),
                OutlinedButton.icon(
                  style: compactOutlined(),
                  onPressed: busy ? null : () => ai('Tamil translation', () => AiService.translate(c.content, 'ta')),
                  icon: const Icon(Icons.translate, size: 18), label: const Text('தமிழ்')),
                OutlinedButton.icon(
                  style: compactOutlined(),
                  onPressed: busy ? null : () => ai('English translation', () => AiService.translate(c.content, 'en')),
                  icon: const Icon(Icons.translate, size: 18), label: const Text('English')),
                if (c.attachmentUrl.isNotEmpty)
                  OutlinedButton.icon(
                    style: compactOutlined(),
                    onPressed: busy ? null : () => ai(Voice.lang == 'ta' ? 'Attachment in Tamil' : 'Attachment in English', attachmentText),
                    icon: const Icon(Icons.description_outlined, size: 18), label: const Text('Read attachment')),
              ]),
              if (extra != null) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(extraTitle ?? 'Result', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.royal)),
                    const SizedBox(height: 6),
                    SelectableText(extra!, style: const TextStyle(height: 1.55)),
                  ]),
                ),
              ],
            ]),
          ),
          if (c.attachmentUrl.isNotEmpty || c.link.isNotEmpty) ...[
            const SizedBox(height: 16),
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SectionTitle('Attachments and links'),
                if (c.attachmentUrl.isNotEmpty)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: AppColors.sky, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.attach_file, color: AppColors.royal)),
                    title: Text(c.attachmentName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('Tap to download'),
                    trailing: const Icon(Icons.download_outlined),
                    onTap: () => openAttachment(context, c),
                  ),
                if (c.link.isNotEmpty)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: AppColors.sky, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.link, color: AppColors.royal)),
                    title: Text(c.link, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('Open link'),
                    trailing: const Icon(Icons.open_in_new),
                    onTap: () => openExternal(context, c.link),
                  ),
              ]),
            ),
          ],
          if (c.ackRequired && !widget.preview) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
              onPressed: acked ? null : () async {
                try {
                  await Backend.track(c.id, 'acknowledged');
                  if (mounted) setState(() => acked = true);
                } catch (e) { if (context.mounted) toast(context, e); }
              },
              icon: Icon(acked ? Icons.check_circle : Icons.task_alt),
              label: Text(acked ? 'Acknowledged' : 'Acknowledge this circular')),
          ],
          const SizedBox(height: 24),
        ]),
      ),
    ),
  );
}

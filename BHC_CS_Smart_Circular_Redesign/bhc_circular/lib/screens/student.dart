import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import '../class_picker.dart';
import '../main.dart';
import '../models.dart';
import '../services/ai.dart';
import '../services/backend.dart';
import '../services/voice.dart';
import '../shell.dart';
import '../ui.dart';
import '../widgets.dart';
import 'detail.dart';

/// Modern circular card: category and priority labels, date, and the View / Download / Acknowledge buttons.
class CircularTile extends StatelessWidget {
  final Circular c;
  final bool unread, acked;
  final VoidCallback onView;
  final VoidCallback? onDownload, onAck;
  const CircularTile(this.c, {super.key, this.unread = false, this.acked = false, required this.onView, this.onDownload, this.onAck});

  @override
  Widget build(BuildContext context) {
    final summary = c.gist.isEmpty ? c.content : c.gist;
    return AppCard(
      borderColor: c.priority == 'Urgent' ? AppColors.red.withValues(alpha: 0.4) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          Pill(c.category, AppColors.navy),
          Pill(c.priority, priorityColor(c.priority), icon: priorityIcon(c.priority)),
          if (unread) const Pill('New', AppColors.green),
          if (c.expired) const Pill('Expired', AppColors.muted),
        ]),
        const SizedBox(height: 12),
        Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 16, height: 1.3, fontWeight: unread ? FontWeight.w800 : FontWeight.w700)),
        const SizedBox(height: 6),
        Text(summary, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, height: 1.45, fontSize: 13.5)),
        const SizedBox(height: 12),
        Row(children: [
          const Icon(Icons.calendar_today_outlined, size: 14, color: AppColors.muted),
          const SizedBox(width: 6),
          Text(fmt(c.date), style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
          const SizedBox(width: 12),
          const Icon(Icons.groups_outlined, size: 15, color: AppColors.muted),
          const SizedBox(width: 6),
          Expanded(child: Text(describeTarget(c.targetClass), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12.5))),
        ]),
        const SizedBox(height: 14),
        const Divider(height: 1),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          FilledButton.icon(style: compactFilled(), onPressed: onView, icon: const Icon(Icons.visibility_outlined, size: 18), label: const Text('View Circular')),
          if (onDownload != null)
            OutlinedButton.icon(style: compactOutlined(), onPressed: onDownload, icon: const Icon(Icons.download_outlined, size: 18), label: Text(downloadLabel(c))),
          if (c.ackRequired)
            acked
                ? const Pill('Acknowledged', AppColors.green, icon: Icons.check_circle_outline)
                : OutlinedButton.icon(style: compactOutlined(), onPressed: onAck, icon: const Icon(Icons.task_alt, size: 18), label: const Text('Acknowledge')),
        ]),
      ]),
    );
  }
}

/// Urgent first, then Important, then Normal; newest first inside each group.
int byPriorityThenDate(Circular a, Circular b) {
  final p = priorities.indexOf(b.priority) - priorities.indexOf(a.priority);
  return p != 0 ? p : b.date.compareTo(a.date);
}

class StudentHome extends StatefulWidget {
  final AppUser user;
  const StudentHome(this.user, {super.key});
  @override
  State<StudentHome> createState() => _StudentState();
}

class _StudentState extends State<StudentHome> {
  int tab = 0;
  String time = 'All', category = 'All';
  final search = TextEditingController();
  List<Circular>? all;
  Map<String, DbRow>? status;
  Object? error;
  final localAcked = <String>{};
  StreamSubscription<List<Circular>>? circularSub;
  StreamSubscription<Map<String, DbRow>>? statusSub;
  StreamSubscription<RemoteMessage>? pushSub;

  @override
  void initState() {
    super.initState();
    Backend.registerDevice().catchError((_) {});
    circularSub = Backend.circulars().listen(
      (v) { if (mounted) setState(() => all = v); },
      onError: (Object e) { if (mounted) setState(() => error = e); },
    );
    statusSub = Backend.myStatus().listen(
      (v) { if (mounted) setState(() => status = v); },
      onError: (Object e) { if (mounted) setState(() => error = e); },
    );
    if (Backend.pushReady) {
      pushSub = FirebaseMessaging.onMessage.listen((m) {
        if (mounted) toast(context, m.notification?.title ?? 'New circular');
      });
    }
  }

  @override
  void dispose() {
    circularSub?.cancel();
    statusSub?.cancel();
    pushSub?.cancel();
    search.dispose();
    Voice.stopListening();
    super.dispose();
  }

  List<Circular> get mine => (all ?? <Circular>[]).where((c) => c.visibleTo(widget.user)).toList();
  Set<String> get opened => {
    for (final e in (status ?? <String, DbRow>{}).entries) if (e.value['opened'] == true) e.key,
  };
  Set<String> get acked => {
    for (final e in (status ?? <String, DbRow>{}).entries) if (e.value['acknowledged'] == true) e.key,
    ...localAcked,
  };

  bool match(Circular c) {
    final now = DateTime.now(), today = DateTime(now.year, now.month, now.day);
    final from = switch (time) {
      'Today' => today,
      'This Week' => today.subtract(Duration(days: now.weekday - 1)),
      'This Month' => DateTime(now.year, now.month),
      _ => DateTime(2000),
    };
    final q = search.text.toLowerCase();
    return !c.date.isBefore(from) && (category == 'All' || c.category == category) &&
        (q.isEmpty || '${c.title} ${c.content} ${c.gist} ${c.category}'.toLowerCase().contains(q));
  }

  void open(Circular c) => Navigator.push(context, MaterialPageRoute(builder: (_) => DetailScreen(c)));

  Future<void> acknowledge(Circular c) async {
    try {
      await Backend.track(c.id, 'acknowledged');
      if (mounted) {
        setState(() => localAcked.add(c.id));
        toast(context, 'Acknowledged');
      }
    } catch (e) {
      if (mounted) toast(context, e);
    }
  }

  Future<void> brief(bool missedOnly) async {
    final opened = this.opened;
    final list = mine.where((c) => !c.expired && (missedOnly
        ? !opened.contains(c.id)
        : DateTime.now().difference(c.date).inDays < 2 || c.priority == 'Urgent')).take(15).toList();
    if (list.isEmpty) return toast(context, missedOnly ? 'You have not missed anything.' : 'No new circulars today.');
    String text;
    try {
      text = await AiService.briefing(list, Voice.lang);
    } catch (_) {
      text = list.map((c) => '${c.title}. ${c.gist}').join('\n');
    }
    if (!mounted) return;
    Voice.sayWithToast(context, text);
    await showDialog(context: context, builder: (_) => AlertDialog(
      title: Text(missedOnly ? 'What you missed' : 'Daily briefing'),
      content: SingleChildScrollView(child: Text(text))));
    Voice.stop();
  }

  Future<void> command() async {
    toast(context, 'Say: missed, briefing, history, or search followed by a word');
    await Voice.stopListening();
    final ok = await Voice.listen((t, done) {
      if (!done || !mounted) return;
      final s = t.toLowerCase().trim();
      if (s.isEmpty) return;
      if (s.contains('miss')) {
        brief(true);
      } else if (s.contains('brief')) {
        brief(false);
      } else if (s.contains('history')) {
        setState(() => tab = 1);
      } else {
        setState(() { tab = 1; search.text = s.replaceFirst('search', '').trim(); });
      }
    });
    if (!ok && mounted) toast(context, 'Microphone is not available');
  }

  Widget dropdown(String label, String value, List<String> items, void Function(String) set) => DropdownButtonFormField<String>(
    key: ValueKey('$label$value'),
    initialValue: value,
    isExpanded: true,
    decoration: fieldDecoration(label),
    items: [for (final i in items) DropdownMenuItem(value: i, child: Text(i, overflow: TextOverflow.ellipsis))],
    onChanged: (v) => setState(() => set(v ?? 'All')),
  );

  /// Search box and filters, used on the dashboard and on the Circulars page.
  Widget filterBar() => LayoutBuilder(builder: (context, c) {
    final searchBox = TextField(
      controller: search,
      onChanged: (_) => setState(() {}),
      decoration: fieldDecoration('Search circulars', icon: Icons.search, hint: 'CIA, Placement, Exam, Holiday...',
          suffix: search.text.isEmpty ? null : IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(search.clear))),
    );
    final cat = dropdown('Category', category, ['All', ...categories], (v) => category = v);
    final tm = dropdown('Date', time, const ['All', 'Today', 'This Week', 'This Month'], (v) => time = v);
    if (c.maxWidth < 720) {
      return Column(children: [searchBox, const SizedBox(height: 12), Row(children: [Expanded(child: cat), const SizedBox(width: 12), Expanded(child: tm)])]);
    }
    return Row(children: [
      Expanded(flex: 3, child: searchBox),
      const SizedBox(width: 12),
      SizedBox(width: 200, child: cat),
      const SizedBox(width: 12),
      SizedBox(width: 180, child: tm),
    ]);
  });

  Widget grid(List<Circular> list, Set<String> opened, Set<String> acked) => list.isEmpty
      ? const AppCard(child: EmptyState(icon: Icons.inbox_outlined, title: 'No circulars here yet', message: 'New circulars for your class will appear here.'))
      : AutoGrid(minWidth: 340, gap: 16, children: [
          for (final c in list)
            CircularTile(
              c,
              unread: !opened.contains(c.id),
              acked: acked.contains(c.id),
              onView: () => open(c),
              onDownload: c.attachmentUrl.isEmpty ? null : () => openAttachment(context, c),
              onAck: () => acknowledge(c),
            ),
        ]);

  /// The student saves their own course, year and section.
  Future<void> chooseClass() async {
    var key = isValidClass(widget.user.className) ? widget.user.className : allClassKeys.first;
    final save = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Your class and section'),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(child: SingleClassSelect(value: key, onChanged: (v) => setDialog(() => key = v))),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (save != true) return;
    try {
      await Backend.setMyClass(key);
      if (mounted) toast(context, 'Class saved');
    } catch (e) {
      if (mounted) toast(context, e);
    }
  }

  Widget classBanner() => AppCard(
    color: AppColors.amber.withValues(alpha: 0.08),
    borderColor: AppColors.amber.withValues(alpha: 0.4),
    child: Wrap(spacing: 16, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
      const Icon(Icons.groups_outlined, color: AppColors.amber),
      ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520),
        child: Text('Choose your course, year and section. Circulars are sent only to the sections they are meant for.',
            style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      FilledButton(onPressed: chooseClass, child: const Text('Choose class')),
    ]),
  );

  Widget welcome() => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: Container(
      color: AppColors.navy,
      padding: const EdgeInsets.all(28),
      child: Stack(children: [
        Positioned(right: -50, top: -60, child: Container(width: 200, height: 200, decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.royal.withValues(alpha: 0.35)))),
        Positioned(right: 60, bottom: -80, child: Container(width: 140, height: 140, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.05)))),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Welcome back, ${firstName(widget.user)}',
              style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
          const SizedBox(height: 6),
          Text('${classLabel(widget.user.className)}  |  ${longDate(DateTime.now())}',
              style: const TextStyle(color: Colors.white70, fontSize: 14)),
          const SizedBox(height: 18),
          Wrap(spacing: 10, runSpacing: 10, children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.navy),
              onPressed: () => brief(false), icon: const Icon(Icons.today_outlined, size: 18), label: const Text('Daily briefing')),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38)),
              onPressed: () => brief(true), icon: const Icon(Icons.notifications_active_outlined, size: 18), label: const Text('What I missed')),
          ]),
        ]),
      ]),
    ),
  );

  Widget importantCard(List<Circular> list) => AppCard(
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Important announcements'),
      if (list.isEmpty)
        const Text('No important announcements right now.', style: TextStyle(color: AppColors.muted))
      else
        for (final c in list.take(4))
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => open(c),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Row(children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(color: priorityColor(c.priority).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                  child: Icon(priorityIcon(c.priority), color: priorityColor(c.priority), size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${c.category}  |  ${fmt(c.date)}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                  ]),
                ),
                const SizedBox(width: 8),
                Pill(c.priority, priorityColor(c.priority)),
              ]),
            ),
          ),
    ]),
  );

  Widget dashboard(List<Circular> active, Set<String> opened, Set<String> acked) {
    final unread = active.where((c) => !opened.contains(c.id)).length;
    final important = active.where((c) => c.priority != 'Normal').toList();
    final pending = active.where((c) => c.ackRequired && !acked.contains(c.id)).length;
    final recent = active.where(match).toList()..sort((a, b) => b.date.compareTo(a.date));
    final filtering = search.text.isNotEmpty || category != 'All' || time != 'All';
    final shown = filtering ? recent : recent.take(6).toList();
    return PageScroll(children: [
      welcome(),
      const SizedBox(height: 20),
      if (!isValidClass(widget.user.className)) ...[classBanner(), const SizedBox(height: 20)],
      AutoGrid(minWidth: 230, children: [
        StatCard(icon: Icons.article_outlined, label: 'Total circulars', value: '${mine.length}', hint: '${active.length} still active'),
        StatCard(icon: Icons.mark_email_unread_outlined, label: 'New circulars', value: '$unread', hint: 'Not opened yet', color: AppColors.green),
        StatCard(icon: Icons.campaign_outlined, label: 'Important', value: '${important.length}', hint: 'Urgent and important', color: AppColors.amber),
        StatCard(icon: Icons.task_alt, label: 'To acknowledge', value: '$pending', hint: 'Waiting for you', color: AppColors.red),
      ]),
      const SizedBox(height: 20),
      importantCard(important),
      const SizedBox(height: 28),
      SectionTitle(filtering ? 'Search results' : 'Recent circulars',
          trailing: filtering ? null : TextButton(onPressed: () => setState(() => tab = 1), child: const Text('View all'))),
      filterBar(),
      const SizedBox(height: 16),
      grid(shown, opened, acked),
    ]);
  }

  Widget history(Set<String> opened, Set<String> acked) {
    final list = mine.where(match).toList()..sort((a, b) => b.date.compareTo(a.date));
    return PageScroll(children: [
      const PageHeader('All circulars', subtitle: 'Search the full history, including expired circulars.'),
      filterBar(),
      const SizedBox(height: 16),
      grid(list, opened, acked),
    ]);
  }

  Widget profile() => PageScroll(children: [
    const PageHeader('Profile', subtitle: 'Your account and voice settings.'),
    twoColumns(
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Avatar(widget.user, size: 64),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.user.name.isEmpty ? widget.user.email : widget.user.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                Text(widget.user.email, style: const TextStyle(color: AppColors.muted)),
              ]),
            ),
          ]),
          const SizedBox(height: 20),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Pill(classLabel(widget.user.className), AppColors.royal, icon: Icons.groups_outlined),
            Pill(deptLabel(widget.user.department), AppColors.navy, icon: Icons.school_outlined),
          ]),
          const SizedBox(height: 24),
          Wrap(spacing: 10, runSpacing: 10, children: [
            OutlinedButton.icon(onPressed: chooseClass, icon: const Icon(Icons.groups_outlined), label: const Text('Change class / section')),
            OutlinedButton.icon(onPressed: () => changePasswordDialog(context), icon: const Icon(Icons.lock_reset), label: const Text('Change password')),
            OutlinedButton.icon(onPressed: Backend.logout, icon: const Icon(Icons.logout), label: const Text('Log out')),
          ]),
        ]),
      ),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionTitle('Voice settings'),
          const Text('Read aloud in', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'en', label: Text('English')), ButtonSegment(value: 'ta', label: Text('தமிழ்'))],
            selected: {Voice.lang}, onSelectionChanged: (v) => setState(() => Voice.lang = v.first)),
          const SizedBox(height: 16),
          const Text('Speech speed', style: TextStyle(fontWeight: FontWeight.w600)),
          Slider(value: Voice.speed, min: 0.2, max: 1, onChanged: (v) => setState(() => Voice.speed = v)),
          const Text('Volume', style: TextStyle(fontWeight: FontWeight.w600)),
          Slider(value: Voice.volume, onChanged: (v) => setState(() => Voice.volume = v)),
        ]),
      ),
      leftFlex: 1, rightFlex: 1, breakpoint: 860,
    ),
  ]);

  @override
  Widget build(BuildContext context) {
    final opened = this.opened, acked = this.acked;
    final active = mine.where((c) => !c.expired).toList()..sort(byPriorityThenDate);
    final unread = active.where((c) => !opened.contains(c.id)).length;
    Widget body;
    if (tab == 2) {
      body = profile();
    } else if (error != null && (all == null || status == null)) {
      body = EmptyState(icon: Icons.cloud_off_outlined, title: 'Could not load circulars', message: '$error');
    } else if (all == null || status == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = tab == 0 ? dashboard(active, opened, acked) : history(opened, acked);
    }
    return AppShell(
      user: widget.user,
      items: const [
        NavItem(Icons.dashboard_outlined, 'Dashboard'),
        NavItem(Icons.article_outlined, 'Circulars'),
        NavItem(Icons.person_outline, 'Profile'),
      ],
      index: tab,
      onSelect: (i) => setState(() => tab = i),
      bellCount: unread,
      bellTip: 'Tell me what I missed',
      onBell: () => brief(true),
      actions: [
        IconButton(tooltip: 'Voice command', icon: const Icon(Icons.mic_none_rounded), onPressed: command),
      ],
      body: body,
    );
  }
}

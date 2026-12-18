import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'main.dart' show toast;
import 'models.dart';
import 'services/backend.dart';

/// Colour palette: navy, royal blue, white and soft light-blue backgrounds.
class AppColors {
  static const navy = Color(0xFF0B1F44);
  static const royal = Color(0xFF1E4FD8);
  static const sky = Color(0xFFE8EFFC);
  static const bg = Color(0xFFF4F7FC);
  static const line = Color(0xFFE2E8F3);
  static const ink = Color(0xFF0F1B33);
  static const muted = Color(0xFF5E6B85);
  static const green = Color(0xFF117A55);
  static const amber = Color(0xFFB45309);
  static const red = Color(0xFFC0392B);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.royal, brightness: Brightness.light).copyWith(
    primary: AppColors.royal,
    onPrimary: Colors.white,
    secondary: AppColors.navy,
    error: AppColors.red,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: Brightness.light);
  final text = GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: AppColors.ink, displayColor: AppColors.ink);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.bg,
    textTheme: text,
    dividerColor: AppColors.line,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.royal,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: shape,
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.navy,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        side: const BorderSide(color: AppColors.line),
        shape: shape,
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.royal,
        shape: shape,
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.navy,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
      shape: shape,
    ),
  );
}

/// One input style for every text box and drop-down in the app.
InputDecoration fieldDecoration(String label, {IconData? icon, Widget? suffix, String? hint}) {
  OutlineInputBorder border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: icon == null ? null : Icon(icon, size: 20),
    suffixIcon: suffix,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: border(AppColors.line),
    enabledBorder: border(AppColors.line),
    focusedBorder: border(AppColors.royal, 1.6),
    labelStyle: const TextStyle(color: AppColors.muted),
  );
}

ButtonStyle compactFilled() => FilledButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 14));
ButtonStyle compactOutlined() => OutlinedButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 14));

// ---------- small helpers ----------

Color priorityColor(String p) => p == 'Urgent' ? AppColors.red : p == 'Important' ? AppColors.amber : AppColors.royal;
IconData priorityIcon(String p) => p == 'Urgent' ? Icons.error_outline : p == 'Important' ? Icons.flag_outlined : Icons.info_outline;

/// Status shown to staff. The database has no separate draft column, so a circular is Published until it expires (Archived).
String statusOf(Circular c) => c.expired ? 'Archived' : 'Published';
Color statusColor(String s) => s == 'Published' ? AppColors.green : AppColors.muted;

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String longDate(DateTime d) => '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';
String monthName(int month) => _months[(month - 1) % 12];

String ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays < 30) return '${d.inDays} d ago';
  return fmt(t);
}

String initials(String name, String email) {
  final n = name.trim().isEmpty ? email.trim() : name.trim();
  final parts = n.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts[0][0].toUpperCase();
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

String firstName(AppUser u) {
  final n = u.name.trim().isEmpty ? u.email.split('@').first : u.name.trim();
  return n.split(RegExp(r'\s+')).first;
}

/// Opens a web link or file in the browser; adds https:// when it was typed without it.
Future<void> openExternal(BuildContext context, String u) async {
  final fixed = RegExp(r'^https?://', caseSensitive: false).hasMatch(u) ? u : 'https://$u';
  final uri = Uri.tryParse(fixed);
  var ok = false;
  if (uri != null) {
    try { ok = await launchUrl(uri, mode: LaunchMode.externalApplication); } catch (_) {}
  }
  if (!ok && context.mounted) toast(context, 'Could not open the link');
}

/// Opens the circular's attached file through a short-lived signed link.
Future<void> openAttachment(BuildContext context, Circular c) async {
  try {
    final url = await Backend.signedUrl(c.attachmentUrl);
    if (context.mounted) await openExternal(context, url);
  } catch (e) {
    if (context.mounted) toast(context, e);
  }
}

String downloadLabel(Circular c) => c.attachmentName.toLowerCase().endsWith('.pdf') ? 'Download PDF' : 'Download file';

// ---------- building blocks ----------

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color, borderColor;
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.onTap, this.color, this.borderColor});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Container(
      decoration: BoxDecoration(
        color: color ?? Colors.white,
        borderRadius: radius,
        border: Border.all(color: borderColor ?? AppColors.line),
        boxShadow: [BoxShadow(color: AppColors.navy.withValues(alpha: 0.05), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(borderRadius: radius, onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
  }
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const Pill(this.text, this.color, {super.key, this.icon});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      if (icon != null) ...[Icon(icon, size: 13, color: color), const SizedBox(width: 4)],
      Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    ]),
  );
}

class StatCard extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final String? hint;
  final Color color;
  const StatCard({super.key, required this.icon, required this.label, required this.value, this.hint, this.color = AppColors.royal});

  @override
  Widget build(BuildContext context) => AppCard(
    child: Row(children: [
      Container(
        width: 48, height: 48,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
        child: Icon(icon, color: color, size: 24),
      ),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w500)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, height: 1.15)),
        if (hint != null) Text(hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      ])),
    ]),
  );
}

/// Lays the children out in as many equal columns as fit the width.
class AutoGrid extends StatelessWidget {
  final List<Widget> children;
  final double minWidth, gap;
  const AutoGrid({super.key, required this.children, this.minWidth = 240, this.gap = 16});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
    final w = c.maxWidth;
    var cols = ((w + gap) / (minWidth + gap)).floor();
    if (cols < 1) cols = 1;
    if (children.isNotEmpty && cols > children.length) cols = children.length;
    final tile = (w - gap * (cols - 1)) / cols;
    return Wrap(spacing: gap, runSpacing: gap, children: [for (final ch in children) SizedBox(width: tile, child: ch)]);
  });
}

Widget twoColumns(Widget left, Widget right, {int leftFlex = 3, int rightFlex = 2, double breakpoint = 980, double gap = 20}) =>
    LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < breakpoint) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [left, SizedBox(height: gap), right]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: leftFlex, child: left),
        SizedBox(width: gap),
        Expanded(flex: rightFlex, child: right),
      ]);
    });

class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  const PageHeader(this.title, {super.key, this.subtitle, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
      if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(subtitle!, style: const TextStyle(color: AppColors.muted, fontSize: 14))),
    ]);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: LayoutBuilder(builder: (context, c) {
        if (actions.isEmpty) return text;
        if (c.maxWidth < 700) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [text, const SizedBox(height: 12), Wrap(spacing: 10, runSpacing: 10, children: actions)]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: text),
          const SizedBox(width: 16),
          Wrap(spacing: 10, runSpacing: 10, children: actions),
        ]);
      }),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const SectionTitle(this.title, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(children: [
      Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
      if (trailing != null) trailing!,
    ]),
  );
}

/// Scrolling page body with the same width and spacing on every screen.
class PageScroll extends StatelessWidget {
  final List<Widget> children;
  const PageScroll({super.key, required this.children});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
    final pad = c.maxWidth < 600 ? 16.0 : 28.0;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1240),
        child: ListView(padding: EdgeInsets.fromLTRB(pad, 24, pad, 48), children: children),
      ),
    );
  });
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, message;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 64, height: 64,
          decoration: const BoxDecoration(color: AppColors.sky, shape: BoxShape.circle),
          child: Icon(icon, color: AppColors.royal, size: 30),
        ),
        const SizedBox(height: 16),
        Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700), textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(message, style: const TextStyle(color: AppColors.muted), textAlign: TextAlign.center),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ]),
    ),
  );
}

class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) => Container(
    width: size, height: size,
    decoration: BoxDecoration(color: AppColors.royal, borderRadius: BorderRadius.circular(size * 0.3)),
    child: Icon(Icons.campaign_outlined, color: Colors.white, size: size * 0.58),
  );
}

class Avatar extends StatelessWidget {
  final AppUser user;
  final double size;
  const Avatar(this.user, {super.key, this.size = 36});

  @override
  Widget build(BuildContext context) => Container(
    width: size, height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(color: AppColors.royal, shape: BoxShape.circle),
    child: Text(initials(user.name, user.email), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.36)),
  );
}

class ProgressRow extends StatelessWidget {
  final String label;
  final double value, total;
  final Color color;
  final String? trailing;
  const ProgressRow(this.label, this.value, this.total, {super.key, this.color = AppColors.royal, this.trailing});

  @override
  Widget build(BuildContext context) {
    final pct = total <= 0 ? 0.0 : math.min(1.0, math.max(0.0, value / total));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
          const SizedBox(width: 8),
          Text(trailing ?? '${(pct * 100).round()}%', style: const TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: pct, minHeight: 8, borderRadius: BorderRadius.circular(8), backgroundColor: AppColors.sky, color: color),
      ]),
    );
  }
}

// ---------- charts (drawn with Flutter itself, no extra packages) ----------

class Segment {
  final String label;
  final double value;
  final Color color;
  const Segment(this.label, this.value, this.color);
}

class DonutChart extends StatelessWidget {
  final List<Segment> segments;
  final String centerValue, centerLabel;
  final double size;
  const DonutChart({super.key, required this.segments, required this.centerValue, required this.centerLabel, this.size = 150});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size, height: size,
    child: CustomPaint(
      painter: _DonutPainter(segments),
      child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(centerValue, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        Text(centerLabel, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
      ])),
    ),
  );
}

class _DonutPainter extends CustomPainter {
  final List<Segment> segments;
  _DonutPainter(this.segments);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.15;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(rect, 0, math.pi * 2, false,
        Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..color = AppColors.sky);
    final total = segments.fold<double>(0, (a, s) => a + s.value);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (final s in segments) {
      if (s.value <= 0) continue;
      final sweep = s.value / total * math.pi * 2;
      canvas.drawArc(rect, start, sweep, false,
          Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..color = s.color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => true;
}

class Legend extends StatelessWidget {
  final List<Segment> segments;
  const Legend(this.segments, {super.key});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 16, runSpacing: 8, children: [
    for (final s in segments)
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text('${s.label}  ${s.value.round()}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      ]),
  ]);
}

class ColumnChart extends StatelessWidget {
  final List<String> labels;
  final List<double> values;
  final double height;
  const ColumnChart({super.key, required this.labels, required this.values, this.height = 190});

  @override
  Widget build(BuildContext context) {
    var maxV = 1.0;
    for (final v in values) { if (v > maxV) maxV = v; }
    final room = height - 46;
    return SizedBox(
      height: height,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Text('${values[i].round()}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Container(
                  height: values[i] <= 0 ? 3 : room * values[i] / maxV,
                  decoration: BoxDecoration(
                    color: values[i] <= 0 ? AppColors.line : AppColors.royal,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                  ),
                ),
                const SizedBox(height: 8),
                Text(labels[i], style: const TextStyle(fontSize: 11, color: AppColors.muted)),
              ]),
            ),
          ),
      ]),
    );
  }
}

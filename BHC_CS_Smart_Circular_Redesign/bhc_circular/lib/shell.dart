import 'package:flutter/material.dart';
import 'models.dart';
import 'services/backend.dart';
import 'ui.dart';
import 'widgets.dart';

class NavItem {
  final IconData icon;
  final String label;
  const NavItem(this.icon, this.label);
}

/// Same layout for student, faculty and admin: collapsible sidebar (drawer on phones) and a top bar
/// with notifications and the profile menu.
class AppShell extends StatefulWidget {
  final AppUser user;
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelect;
  final Widget body;
  final List<Widget> actions;
  final int bellCount;
  final VoidCallback? onBell;
  final String bellTip;
  const AppShell({
    super.key,
    required this.user,
    required this.items,
    required this.index,
    required this.onSelect,
    required this.body,
    this.actions = const [],
    this.bellCount = 0,
    this.onBell,
    this.bellTip = 'Notifications',
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  bool? userCollapsed; // null = follow the screen width
  final scaffoldKey = GlobalKey<ScaffoldState>();

  String get roleLabel => widget.user.role == 'admin' ? 'Administrator' : widget.user.role == 'faculty' ? 'Faculty' : 'Student';

  Widget topBar(bool mobile, bool collapsed, bool narrow) => Container(
    height: 64,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: AppColors.line))),
    child: Row(children: [
      IconButton(
        tooltip: mobile ? 'Menu' : collapsed ? 'Expand sidebar' : 'Collapse sidebar',
        icon: Icon(mobile || collapsed ? Icons.menu_rounded : Icons.menu_open_rounded),
        onPressed: () {
          if (mobile) {
            scaffoldKey.currentState?.openDrawer();
          } else {
            setState(() => userCollapsed = !collapsed);
          }
        },
      ),
      const SizedBox(width: 4),
      Expanded(
        child: Text(widget.items[widget.index].label,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      ),
      ...widget.actions,
      Stack(clipBehavior: Clip.none, children: [
        IconButton(tooltip: widget.bellTip, icon: const Icon(Icons.notifications_none_rounded), onPressed: widget.onBell),
        if (widget.bellCount > 0)
          Positioned(
            right: 4, top: 4,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                constraints: const BoxConstraints(minWidth: 18),
                decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(9)),
                child: Text(widget.bellCount > 99 ? '99+' : '${widget.bellCount}',
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
      ]),
      const SizedBox(width: 4),
      PopupMenuButton<String>(
        tooltip: 'Profile',
        offset: const Offset(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        onSelected: (v) {
          if (v == 'password') changePasswordDialog(context);
          if (v == 'logout') Backend.logout();
        },
        itemBuilder: (_) => [
          PopupMenuItem<String>(
            enabled: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.user.name.isEmpty ? widget.user.email : widget.user.name,
                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
              Text(widget.user.email, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ),
          const PopupMenuDivider(),
          const PopupMenuItem<String>(value: 'password', child: Row(children: [Icon(Icons.lock_reset, size: 20), SizedBox(width: 10), Text('Change password')])),
          const PopupMenuItem<String>(value: 'logout', child: Row(children: [Icon(Icons.logout, size: 20), SizedBox(width: 10), Text('Log out')])),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Avatar(widget.user),
            if (!narrow) ...[
              const SizedBox(width: 10),
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Text(widget.user.name.isEmpty ? widget.user.email : widget.user.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                ),
                Text(roleLabel, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
              ]),
              const Icon(Icons.expand_more, size: 18, color: AppColors.muted),
            ],
          ]),
        ),
      ),
    ]),
  );

  Widget sidebar(bool collapsed, {VoidCallback? afterTap}) => Container(
    color: AppColors.navy,
    child: SafeArea(
      child: Column(children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 20, vertical: 20),
          child: collapsed
              ? const Center(child: BrandMark(size: 40))
              : Row(children: [
                  const BrandMark(size: 40),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Smart Circular', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                      Text('BHC  Computer Science', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white60, fontSize: 11)),
                    ]),
                  ),
                ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            for (var i = 0; i < widget.items.length; i++) navTile(i, collapsed, afterTap),
          ]),
        ),
        Container(
          margin: const EdgeInsets.all(12),
          padding: EdgeInsets.all(collapsed ? 6 : 12),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(14)),
          child: collapsed
              ? Center(child: Tooltip(message: 'Log out', child: InkWell(onTap: Backend.logout, child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.logout, color: Colors.white70, size: 20)))))
              : Row(children: [
                  Avatar(widget.user, size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(widget.user.name.isEmpty ? widget.user.email : widget.user.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                      Text(roleLabel, style: const TextStyle(color: Colors.white60, fontSize: 11)),
                    ]),
                  ),
                  IconButton(tooltip: 'Log out', icon: const Icon(Icons.logout, color: Colors.white70, size: 20), onPressed: Backend.logout),
                ]),
        ),
      ]),
    ),
  );

  Widget navTile(int i, bool collapsed, VoidCallback? afterTap) {
    final item = widget.items[i];
    final selected = i == widget.index;
    final fg = selected ? Colors.white : Colors.white70;
    final tile = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? AppColors.royal : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            afterTap?.call();
            widget.onSelect(i);
          },
          child: Container(
            height: 46,
            padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 14),
            child: collapsed
                ? Center(child: Icon(item.icon, color: fg, size: 22))
                : Row(children: [
                    Icon(item.icon, color: fg, size: 22),
                    const SizedBox(width: 12),
                    Expanded(child: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: fg, fontWeight: selected ? FontWeight.w600 : FontWeight.w500, fontSize: 14))),
                  ]),
          ),
        ),
      ),
    );
    return collapsed ? Tooltip(message: item.label, child: tile) : tile;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
    final w = c.maxWidth;
    final mobile = w < 820;
    final collapsed = userCollapsed ?? (w < 1100);
    final narrow = w < 560;
    return Scaffold(
      key: scaffoldKey,
      backgroundColor: AppColors.bg,
      drawer: mobile
          ? Drawer(
              width: 280,
              backgroundColor: AppColors.navy,
              shape: const RoundedRectangleBorder(),
              child: sidebar(false, afterTap: () => scaffoldKey.currentState?.closeDrawer()),
            )
          : null,
      body: Row(children: [
        if (!mobile) AnimatedContainer(duration: const Duration(milliseconds: 200), curve: Curves.easeOut, width: collapsed ? 76 : 264, child: sidebar(collapsed)),
        Expanded(child: Column(children: [
          topBar(mobile, collapsed, narrow),
          Expanded(child: widget.body),
        ])),
      ]),
    );
  });
}

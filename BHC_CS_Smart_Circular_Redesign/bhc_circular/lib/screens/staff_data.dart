import '../models.dart';
import '../services/backend.dart';

/// Everything the staff dashboards need, worked out from real database rows (circulars, profiles, acknowledgements).
class StaffData {
  final List<Circular> circulars; // faculty: their own circulars; admin: all circulars
  final List<AppUser> users;
  final List<DbRow> acks;
  const StaffData(this.circulars, this.users, this.acks);

  List<AppUser> get students => users.where((u) => u.role == 'student').toList();
  int get facultyCount => users.where((u) => u.role == 'faculty').length;
  int get adminCount => users.where((u) => u.role == 'admin').length;
  /// Students who registered but have not been given a class yet are shown as awaiting staff approval in User management.
  int get awaiting => users.where((u) => u.role == 'student' && u.className == 'ALL').length;

  List<Circular> get active => circulars.where((c) => !c.expired).toList();
  List<Circular> get archived => circulars.where((c) => c.expired).toList();
  List<Circular> get recent => [...circulars]..sort((a, b) => b.date.compareTo(a.date));
  List<Circular> get ackCirculars => recent.where((c) => c.ackRequired).toList();

  int targeted(Circular c) => students.where((u) => c.visibleTo(u)).length;
  int count(Circular c, String key) => acks.where((a) => a['circular_id'] == c.id && a[key] == true).length;
  int pendingFor(Circular c) {
    final p = targeted(c) - count(c, 'acknowledged');
    return p < 0 ? 0 : p;
  }

  int get pendingTotal => active.where((c) => c.ackRequired).fold(0, (s, c) => s + pendingFor(c));

  /// Acknowledged out of targeted, over every circular that needs an acknowledgement.
  double get ackRate {
    var target = 0, done = 0;
    for (final c in circulars.where((c) => c.ackRequired)) {
      target += targeted(c);
      done += count(c, 'acknowledged');
    }
    return target == 0 ? 0 : done / target;
  }

  /// Circulars published in each of the last [n] months, oldest first.
  List<int> monthlyCounts(int n) {
    final now = DateTime.now();
    return [
      for (var i = n - 1; i >= 0; i--)
        () {
          final m = DateTime(now.year, now.month - i);
          return circulars.where((c) => c.date.year == m.year && c.date.month == m.month).length;
        }(),
    ];
  }

  List<DateTime> lastMonths(int n) {
    final now = DateTime.now();
    return [for (var i = n - 1; i >= 0; i--) DateTime(now.year, now.month - i)];
  }
}

class Activity {
  final DateTime time;
  final String text;
  final bool isAck;
  const Activity(this.time, this.text, this.isAck);
}

/// Latest real events: circulars published and students acknowledging.
List<Activity> recentActivities(StaffData d, {int take = 8}) {
  final byId = {for (final c in d.circulars) c.id: c};
  final names = {for (final u in d.users) u.uid: u.name.isEmpty ? u.email : u.name};
  final out = <Activity>[
    for (final c in d.circulars) Activity(c.date, 'Circular published: ${c.title}', false),
  ];
  for (final a in d.acks) {
    final when = DateTime.tryParse('${a['acknowledged_at']}')?.toLocal();
    final c = byId['${a['circular_id']}'];
    if (when == null || c == null) continue;
    out.add(Activity(when, '${names['${a['student_id']}'] ?? 'A student'} acknowledged: ${c.title}', true));
  }
  out.sort((a, b) => b.time.compareTo(a.time));
  return out.take(take).toList();
}

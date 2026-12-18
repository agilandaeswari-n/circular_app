const categories = ['General', 'Department', 'Class', 'Examination', 'Placement', 'Events'];
const priorities = ['Normal', 'Important', 'Urgent'];
const departments = ['CS', 'ALL']; // 'CS' is Computer Science, the only department. 'ALL' is kept for old circulars.

String deptLabel(String d) => d == 'CS' ? 'Computer Science' : d == 'ALL' ? 'All departments' : d;

// ---------- courses, years and sections (exactly as given by the college) ----------

const bscCourse = 'B.Sc Computer Science';
const mscCourse = 'M.Sc Computer Science';

class ClassGroup {
  final String course, year;
  final List<String> sections;
  const ClassGroup(this.course, this.year, this.sections);
  /// The value saved in the database for one section, e.g. "B.Sc Computer Science - I Year - B".
  String keyOf(String section) => '$course - $year - $section';
  List<String> get keys => [for (final s in sections) keyOf(s)];
}

const classGroups = [
  ClassGroup(bscCourse, 'I Year', ['B', 'C', 'D', 'E', 'F', 'G', 'H']),
  ClassGroup(bscCourse, 'II Year', ['B', 'C', 'D', 'E', 'F', 'G', 'H']),
  ClassGroup(bscCourse, 'III Year', ['B', 'C', 'D', 'E', 'F', 'G']),
  ClassGroup(mscCourse, 'I Year', ['B', 'C']),
  ClassGroup(mscCourse, 'II Year', ['B', 'C']),
];
const courseNames = [bscCourse, mscCourse];

final List<String> allClassKeys = [for (final g in classGroups) ...g.keys];

ClassGroup? groupOf(String key) {
  for (final g in classGroups) {
    if (g.keys.contains(key)) return g;
  }
  return null;
}

/// True when a student's saved class is one of the listed sections.
bool isValidClass(String key) => groupOf(key) != null;

String classLabel(String key) => isValidClass(key) ? key : (key == 'ALL' ? 'Class not set' : key);

/// Circulars made before sections existed were saved for a whole year, such as "I BSc CS".
const _legacyPrefix = {
  'I BSc CS': 'B.Sc Computer Science - I Year - ',
  'II BSc CS': 'B.Sc Computer Science - II Year - ',
  'III BSc CS': 'B.Sc Computer Science - III Year - ',
  'I MSc CS': 'M.Sc Computer Science - I Year - ',
  'II MSc CS': 'M.Sc Computer Science - II Year - ',
};

/// A circular's target is "ALL", or a list of sections joined with ";" (or an old whole-year value).
Set<String> targetKeys(String target) {
  if (target == 'ALL') return allClassKeys.toSet();
  final legacy = _legacyPrefix[target];
  if (legacy != null) return allClassKeys.where((k) => k.startsWith(legacy)).toSet();
  return target.split(';').where(allClassKeys.contains).toSet();
}

String encodeTarget(Set<String> keys) {
  if (keys.length >= allClassKeys.length) return 'ALL';
  return allClassKeys.where(keys.contains).join(';');
}

/// Does a circular for [target] go to a student in class [cls]? The database rule (class_matches) works the same way.
bool classMatches(String target, String cls) {
  if (target == 'ALL') return true;
  final legacy = _legacyPrefix[target];
  if (legacy != null) return cls.startsWith(legacy) || cls == target;
  return target.split(';').contains(cls);
}

/// Short readable text for the audience, for example "B.Sc I Year - B, C; M.Sc II Year - all sections".
String describeTarget(String target) {
  if (target == 'ALL') return 'All classes';
  final keys = targetKeys(target);
  if (keys.isEmpty) return target;
  final parts = <String>[];
  for (final g in classGroups) {
    final mine = g.sections.where((s) => keys.contains(g.keyOf(s))).toList();
    if (mine.isEmpty) continue;
    parts.add('${g.course.split(' ').first} ${g.year} - ${mine.length == g.sections.length ? 'all sections' : mine.join(', ')}');
  }
  return parts.join('; ');
}

String topicOf(String prefix, String v) => '${prefix}_${v.replaceAll(RegExp(r'[^A-Za-z0-9]'), '_')}';
String fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

class AppUser {
  final String uid, name, email, role, className, department;
  AppUser(this.uid, Map<String, dynamic> m)
      : name = m['name'] ?? '', email = m['email'] ?? '', role = m['role'] ?? 'student',
        className = m['class_name'] ?? 'ALL', department = m['department'] ?? 'CS';
  bool get isStaff => role == 'faculty' || role == 'admin';
}

class Circular {
  String id, title, content, gist, department, targetClass, priority, category, attachmentUrl, attachmentName, link, createdBy;
  DateTime date, expiryDate;
  bool ackRequired;
  Circular({this.id = '', this.title = '', this.content = '', this.gist = '', this.department = 'CS',
    this.targetClass = 'ALL', this.priority = 'Normal', this.category = 'General', this.attachmentUrl = '',
    this.attachmentName = '', this.link = '', this.createdBy = '', DateTime? date, DateTime? expiryDate,
    this.ackRequired = false})
      : date = date ?? DateTime.now(), expiryDate = expiryDate ?? DateTime.now().add(const Duration(days: 30));

  factory Circular.fromMap(Map<String, dynamic> m) {
    DateTime t(String k) => DateTime.tryParse('${m[k]}')?.toLocal() ?? DateTime.now();
    String s(String k, [String v = '']) => m[k] ?? v;
    return Circular(id: '${m['id']}', title: s('title'), content: s('content'), gist: s('gist'),
      department: s('department', 'CS'), targetClass: s('target_class', 'ALL'), priority: s('priority', 'Normal'),
      category: s('category', 'General'), attachmentUrl: s('attachment_path'), attachmentName: s('attachment_name'),
      link: s('link'), createdBy: s('created_by'), date: t('date'), expiryDate: t('expiry_date'),
      ackRequired: m['ack_required'] ?? false);
  }
  Map<String, dynamic> toMap() => {'title': title, 'content': content, 'gist': gist, 'department': department,
    'target_class': targetClass, 'priority': priority, 'category': category, 'attachment_path': attachmentUrl,
    'attachment_name': attachmentName, 'link': link, 'date': date.toUtc().toIso8601String(),
    'expiry_date': expiryDate.toUtc().toIso8601String(), 'ack_required': ackRequired};

  /// A separate copy, so editing a circular can be cancelled without changing the list on screen.
  Circular copy() => Circular(id: id, title: title, content: content, gist: gist, department: department,
      targetClass: targetClass, priority: priority, category: category, attachmentUrl: attachmentUrl,
      attachmentName: attachmentName, link: link, createdBy: createdBy, date: date, expiryDate: expiryDate,
      ackRequired: ackRequired);

  bool get expired => expiryDate.add(const Duration(days: 1)).isBefore(DateTime.now());
  bool visibleTo(AppUser u) => classMatches(targetClass, u.className) &&
      (department == 'ALL' || department == u.department);
}

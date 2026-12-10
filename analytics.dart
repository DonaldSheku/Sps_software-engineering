import 'dart:math';
import 'package:flutter/material.dart';
import 'core.dart';

// ---------- Tunable academic rules ----------
const passMark = 50.0; // a score or average below this is a fail
const lowAverageThreshold = 55.0; // overall average below this raises an alert
const failedAssessmentLimit = 2; // this many failed assessments raises an alert
const reminderDays = 7; // assessments due within this many days trigger a reminder

typedef Json = Map<String, dynamic>;

enum Risk { ok, atRisk, failing }

enum Sev { critical, warning, info }

Color sevColor(Sev s) => switch (s) { Sev.critical => Colors.red.shade700, Sev.warning => Colors.orange.shade800, Sev.info => Colors.blue.shade700 };
IconData sevIcon(Sev s) => switch (s) { Sev.critical => Icons.error, Sev.warning => Icons.warning_amber_rounded, Sev.info => Icons.info_outline };
String sevLabel(Sev s) => switch (s) { Sev.critical => 'Critical', Sev.warning => 'Warning', Sev.info => 'Notice' };

Color perfColor(num? v) => v == null ? Colors.grey : gradeColor(gradeLetter(v.toDouble()));
DateTime? dueOf(Json a) => DateTime.tryParse('${a['due_date'] ?? ''}');
DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

String fmtNum(num v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(1);
String fmtDate(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

// ---------- Paged fetching (Supabase returns at most 1000 rows per request) ----------
Future<Rows> _paged(Future<Rows> Function(int from, int to) page) async {
  final out = <Json>[];
  for (var from = 0;; from += 1000) {
    final r = await page(from, from + 999);
    out.addAll(r);
    if (r.length < 1000) return out;
  }
}

Future<Rows> fetchAll(String table, String order, {String cols = '*', String? order2}) => _paged((a, b) {
      final q = db.from(table).select(cols).order(order);
      return (order2 == null ? q : q.order(order2)).range(a, b);
    });

Future<Rows> fetchIn(String table, String col, Iterable ids, String order, {String cols = '*'}) async {
  final list = ids.toSet().toList();
  final out = <Json>[];
  for (var i = 0; i < list.length; i += 80) {
    final chunk = list.sublist(i, min(i + 80, list.length));
    out.addAll(await _paged((a, b) => db.from(table).select(cols).inFilter(col, chunk).order(order).range(a, b)));
  }
  return out;
}

// ---------- Result models ----------
class CourseResult {
  final Json course;
  final Rows assessments;
  final Map<int, double> scores;
  final double finalPct; // weighted contribution of graded work (same as the transcript)
  final double gradedWeight; // % of the course weight that has been graded
  CourseResult(this.course, this.assessments, this.scores, this.finalPct, this.gradedWeight);

  bool get hasGrades => scores.isNotEmpty;
  double? get average => gradedWeight == 0 ? null : finalPct / gradedWeight * 100; // average over graded work
  String get letter => hasGrades ? gradeLetter(average!) : '-';
  double get points => hasGrades ? gradePoint(letter) : 0;
  double get credit => (course['credit_hours'] as num).toDouble();
  bool get passing => (average ?? 0) >= passMark;
  double get maxPossible => finalPct + (100 - gradedWeight);
  Risk get risk => !hasGrades
      ? Risk.ok
      : maxPossible < passMark
          ? Risk.failing
          : (average! < passMark ? Risk.atRisk : Risk.ok);
}

class TimelineEntry {
  final Json a, course;
  final double score;
  TimelineEntry(this.a, this.course, this.score);
  String get label => '${course['course_code']} ${a['assessment_name']}';
}

class StudentSummary {
  final Json student;
  final List<CourseResult> results;
  final List<TimelineEntry> timeline;
  StudentSummary(this.student, this.results, this.timeline);

  List<CourseResult> get graded => results.where((r) => r.hasGrades).toList();
  double get credits => results.fold(0.0, (s, r) => s + r.credit);
  double get gpa {
    double pts = 0, cr = 0;
    for (final r in graded) {
      pts += r.points * r.credit;
      cr += r.credit;
    }
    return cr == 0 ? 0 : pts / cr;
  }

  double? get average {
    final g = graded;
    return g.isEmpty ? null : g.map((r) => r.average!).reduce((a, b) => a + b) / g.length;
  }

  List<double> get allScores => [for (final r in results) ...r.scores.values];
  double? get passRate => allScores.isEmpty ? null : allScores.where((s) => s >= passMark).length * 100 / allScores.length;
  bool get atRisk => graded.any((r) => r.risk != Risk.ok) || (average ?? 100) < lowAverageThreshold;

  String get standing {
    if (graded.isEmpty) return 'No grades yet';
    final g = gpa;
    return g >= 3.5 ? 'Distinction' : g >= 3.0 ? 'Good standing' : g >= 2.0 ? 'Satisfactory' : 'Academic probation';
  }

  Color get standingColor {
    if (graded.isEmpty) return Colors.grey;
    final g = gpa;
    return g >= 3.5 ? Colors.green.shade700 : g >= 3.0 ? Colors.lightGreen.shade800 : g >= 2.0 ? Colors.orange.shade800 : Colors.red.shade700;
  }

  /// Change in score between the earlier and later half of the graded assessments (null if too little data).
  double? get trend {
    final v = [for (final t in timeline) t.score];
    if (v.length < 2) return null;
    final h = v.length ~/ 2;
    double mean(List<double> l) => l.reduce((a, b) => a + b) / l.length;
    return mean(v.sublist(v.length - h)) - mean(v.sublist(0, h));
  }
}

class AcademicAlert {
  final Sev sev;
  final String type, key, title, message;
  final int studentId;
  final int? courseId;
  AcademicAlert(this.sev, this.type, this.key, this.title, this.message, this.studentId, [this.courseId]);
}

class CourseStats {
  final Json course;
  final int enrolled, gradedStudents;
  final double? average, passRate;
  final List<int> atRisk;
  final List<(Json, int)> awaiting; // (assessment, students still ungraded)
  final Map<String, int> dist;
  const CourseStats(this.course, this.enrolled, this.average, this.passRate, this.atRisk, this.awaiting, this.dist, this.gradedStudents);
  int get pending => awaiting.length;
  int get missingScores => awaiting.fold(0, (s, e) => s + e.$2);
}

// ---------- Snapshot of everything the signed-in role may see ----------
class Snapshot {
  final Map<int, Json> students, courses, lecturers, programmes;
  final Rows enrollments, assessments, grades;
  Snapshot({
    required this.students,
    required this.courses,
    required this.lecturers,
    required this.programmes,
    required this.enrollments,
    required this.assessments,
    required this.grades,
  });

  static Map<int, Json> _index(Rows r, String k) => {for (final x in r) x[k] as int: x};

  static Future<Snapshot> load(Profile p) async {
    const sel = '*, programme(programme_name, department(department_name))';
    late Rows courses, enr, ass, grades, students;
    Rows lecturers = [], progs = [];
    if (p.role == 'ADMIN') {
      final r = await Future.wait<Rows>([
        fetchAll('course', 'course_id'),
        fetchAll('enrollment', 'enrollment_id'),
        fetchAll('assessment', 'assessment_id'),
        fetchAll('grade', 'student_id', order2: 'assessment_id'),
        fetchAll('student', 'student_id', cols: sel),
        fetchAll('lecturer', 'lecturer_id'),
        fetchAll('programme', 'programme_id'),
      ]);
      courses = r[0];
      enr = r[1];
      ass = r[2];
      grades = r[3];
      students = r[4];
      lecturers = r[5];
      progs = r[6];
    } else if (p.role == 'LECTURER') {
      courses = await db.from('course').select().eq('lecturer_id', p.lecturerId!).order('course_id');
      final cids = courses.map((c) => c['course_id']).toList();
      enr = await fetchIn('enrollment', 'course_id', cids, 'enrollment_id');
      ass = await fetchIn('assessment', 'course_id', cids, 'assessment_id');
      grades = await fetchIn('grade', 'assessment_id', ass.map((a) => a['assessment_id']), 'student_id');
      students = await fetchIn('student', 'student_id', enr.map((e) => e['student_id']), 'student_id', cols: sel);
    } else {
      enr = await db.from('enrollment').select().eq('student_id', p.studentId!);
      final cids = enr.map((e) => e['course_id']).toList();
      courses = await fetchIn('course', 'course_id', cids, 'course_id');
      ass = await fetchIn('assessment', 'course_id', cids, 'assessment_id');
      grades = await db.from('grade').select().eq('student_id', p.studentId!);
      students = await db.from('student').select(sel).eq('student_id', p.studentId!);
    }
    if (progs.isEmpty) {
      progs = [
        for (final st in students)
          if (st['programme'] != null) {'programme_id': st['programme_id'], 'programme_name': st['programme']['programme_name']}
      ];
    }
    return Snapshot(
      students: _index(students, 'student_id'),
      courses: _index(courses, 'course_id'),
      lecturers: _index(lecturers, 'lecturer_id'),
      programmes: _index(progs, 'programme_id'),
      enrollments: enr,
      assessments: ass,
      grades: grades,
    );
  }

  // ----- indexes -----
  late final Map<int, Rows> assByCourse = () {
    final m = <int, Rows>{};
    for (final a in assessments) {
      (m[a['course_id'] as int] ??= []).add(a);
    }
    for (final l in m.values) {
      l.sort(_cmpAss);
    }
    return m;
  }();

  late final Map<int, Map<int, double>> scoreBy = () {
    final m = <int, Map<int, double>>{};
    for (final g in grades) {
      (m[g['student_id'] as int] ??= {})[g['assessment_id'] as int] = (g['score'] as num).toDouble();
    }
    return m;
  }();

  late final Map<int, int> gradeCount = () {
    final m = <int, int>{};
    for (final g in grades) {
      m[g['assessment_id'] as int] = (m[g['assessment_id'] as int] ?? 0) + 1;
    }
    return m;
  }();

  late final Map<int, List<int>> coursesOf = () {
    final m = <int, List<int>>{};
    for (final e in enrollments) {
      if (courses.containsKey(e['course_id'])) (m[e['student_id'] as int] ??= []).add(e['course_id'] as int);
    }
    return m;
  }();

  late final Map<int, List<int>> studentsOf = () {
    final m = <int, List<int>>{};
    for (final e in enrollments) {
      if (students.containsKey(e['student_id'])) (m[e['course_id'] as int] ??= []).add(e['student_id'] as int);
    }
    return m;
  }();

  late final Map<String, dynamic> yearOf = {for (final e in enrollments) '${e['student_id']}:${e['course_id']}': e['academic_year']};

  static int _cmpAss(Json a, Json b) {
    final da = dueOf(a), dbb = dueOf(b);
    if (da != null && dbb != null) {
      final c = da.compareTo(dbb);
      if (c != 0) return c;
    }
    return (a['assessment_id'] as int).compareTo(b['assessment_id'] as int);
  }

  // ----- names -----
  String studentName(int id) => '${students[id]?['first_name'] ?? ''} ${students[id]?['last_name'] ?? ''}'.trim();
  String lecturerName(int? id) => id == null ? '-' : '${lecturers[id]?['first_name'] ?? ''} ${lecturers[id]?['last_name'] ?? ''}'.trim();
  String courseLabel(int id) => '${courses[id]?['course_code']} - ${courses[id]?['course_name']}';

  // ----- per student -----
  final _res = <String, CourseResult?>{};
  CourseResult? result(int sid, int cid) => _res.putIfAbsent('$sid:$cid', () {
        final c = courses[cid];
        if (c == null) return null;
        final ass = assByCourse[cid] ?? <Json>[];
        final sc = <int, double>{};
        for (final a in ass) {
          final v = scoreBy[sid]?[a['assessment_id']];
          if (v != null) sc[a['assessment_id'] as int] = v;
        }
        final gw = ass.where((a) => sc.containsKey(a['assessment_id'])).fold<double>(0, (s, a) => s + (a['weight_percentage'] as num));
        return CourseResult(c, ass, sc, weightedTotal(ass, sc), gw);
      });

  final _sum = <int, StudentSummary>{};
  StudentSummary summary(int sid) => _sum[sid] ??= () {
        final rs = [for (final cid in coursesOf[sid] ?? <int>[]) result(sid, cid)].whereType<CourseResult>().toList();
        final tl = <TimelineEntry>[];
        for (final r in rs) {
          for (final a in r.assessments) {
            final v = r.scores[a['assessment_id']];
            if (v != null) tl.add(TimelineEntry(a, r.course, v));
          }
        }
        tl.sort((x, y) => _cmpAss(x.a, y.a));
        return StudentSummary(students[sid] ?? <String, dynamic>{}, rs, tl);
      }();

  String? currentYear(int sid) {
    final ys = [for (final cid in coursesOf[sid] ?? <int>[]) yearOf['$sid:$cid']].whereType<String>().toList()..sort();
    return ys.isEmpty ? null : ys.last;
  }

  List<CourseResult> termResults(int sid) {
    final y = currentYear(sid);
    return summary(sid).results.where((r) => yearOf['$sid:${r.course['course_id']}'] == y).toList();
  }

  /// Ungraded assessments that are still ahead (or have no date), soonest first.
  List<(Json, Json)> upcoming(int sid) {
    final out = <(Json, Json)>[];
    for (final r in summary(sid).results) {
      for (final a in r.assessments) {
        if (r.scores.containsKey(a['assessment_id'])) continue;
        final d = dueOf(a);
        if (d == null || !d.isBefore(_today())) out.add((a, r.course));
      }
    }
    out.sort((x, y) {
      final a = dueOf(x.$1), b = dueOf(y.$1);
      if (a == null && b == null) return 0;
      if (a == null) return 1;
      if (b == null) return -1;
      return a.compareTo(b);
    });
    return out;
  }

  bool _isMissing(Json a) {
    final d = dueOf(a);
    return (d != null && d.isBefore(_today())) || (gradeCount[a['assessment_id']] ?? 0) > 0;
  }

  // ----- alerts -----
  final _al = <int, List<AcademicAlert>>{};
  List<AcademicAlert> alertsFor(int sid) => _al[sid] ??= () {
        final sum = summary(sid);
        final out = <AcademicAlert>[];
        final avg = sum.average;
        if (avg != null && avg < lowAverageThreshold) {
          out.add(AcademicAlert(avg < passMark ? Sev.critical : Sev.warning, 'Low average', 'low:$sid', 'Average below threshold',
              'Overall average is ${avg.toStringAsFixed(1)}% (threshold ${lowAverageThreshold.toStringAsFixed(0)}%).', sid));
        }
        final failed = sum.allScores.where((s) => s < passMark).length;
        if (failed >= failedAssessmentLimit) {
          out.add(AcademicAlert(failed > failedAssessmentLimit ? Sev.critical : Sev.warning, 'Failed assessments', 'fails:$sid',
              'Multiple failed assessments', 'Scored below ${passMark.toStringAsFixed(0)}% in $failed assessments.', sid));
        }
        for (final r in sum.results) {
          final cid = r.course['course_id'] as int;
          final code = r.course['course_code'];
          final miss = r.assessments.where((a) => !r.scores.containsKey(a['assessment_id']) && _isMissing(a)).toList();
          if (miss.isNotEmpty) {
            final overdue = miss.any((a) => dueOf(a) != null && dueOf(a)!.isBefore(_today()));
            out.add(AcademicAlert(overdue ? Sev.warning : Sev.info, 'Missing grades', 'missing:$sid:$cid', 'Missing grades in $code',
                'Not graded yet: ${miss.map((a) => a['assessment_name']).join(', ')}.', sid, cid));
          }
          if (r.risk == Risk.failing) {
            out.add(AcademicAlert(Sev.critical, 'Course at risk', 'risk:$sid:$cid', 'Cannot pass $code with remaining work',
                'Current total ${r.finalPct.toStringAsFixed(1)}%; even full marks on the rest reach only ${r.maxPossible.toStringAsFixed(1)}%.', sid, cid));
          } else if (r.risk == Risk.atRisk) {
            out.add(AcademicAlert(Sev.warning, 'Course at risk', 'risk:$sid:$cid', 'At risk of failing $code',
                'Average on graded work is ${r.average!.toStringAsFixed(1)}%, below the ${passMark.toStringAsFixed(0)}% pass mark.', sid, cid));
          }
        }
        out.sort((a, b) => a.sev.index.compareTo(b.sev.index));
        return out;
      }();

  List<AcademicAlert> allAlerts() {
    final out = [for (final id in students.keys) ...alertsFor(id)];
    out.sort((a, b) => a.sev.index != b.sev.index ? a.sev.index.compareTo(b.sev.index) : studentName(a.studentId).compareTo(studentName(b.studentId)));
    return out;
  }

  // ----- per course / global -----
  final _cs = <int, CourseStats>{};
  CourseStats courseStats(int cid) => _cs[cid] ??= () {
        final sids = studentsOf[cid] ?? <int>[];
        final graded = <MapEntry<int, CourseResult>>[];
        for (final sid in sids) {
          final r = result(sid, cid);
          if (r != null && r.hasGrades) graded.add(MapEntry(sid, r));
        }
        final avgs = [for (final e in graded) e.value.average!];
        final dist = {for (final l in ['A', 'B', 'C', 'D', 'F']) l: 0};
        for (final e in graded) {
          dist[e.value.letter] = dist[e.value.letter]! + 1;
        }
        final awaiting = <(Json, int)>[];
        for (final a in assByCourse[cid] ?? <Json>[]) {
          final miss = sids.where((sid) => !(scoreBy[sid]?.containsKey(a['assessment_id']) ?? false)).length;
          if (miss > 0) awaiting.add((a, miss));
        }
        return CourseStats(
          courses[cid] ?? <String, dynamic>{},
          sids.length,
          avgs.isEmpty ? null : avgs.reduce((x, y) => x + y) / avgs.length,
          graded.isEmpty ? null : graded.where((e) => e.value.passing).length * 100 / graded.length,
          [for (final e in graded) if (e.value.risk != Risk.ok) e.key],
          awaiting,
          dist,
          graded.length,
        );
      }();

  List<CourseStats> allCourseStats() {
    final l = [for (final id in courses.keys) courseStats(id)];
    l.sort((a, b) => '${a.course['course_code']}'.compareTo('${b.course['course_code']}'));
    return l;
  }

  double? passRate() {
    int n = 0, p = 0;
    for (final e in enrollments) {
      final r = result(e['student_id'] as int, e['course_id'] as int);
      if (r != null && r.hasGrades) {
        n++;
        if (r.passing) p++;
      }
    }
    return n == 0 ? null : p * 100 / n;
  }

  double? avgGpa() {
    final g = [for (final id in students.keys) if (summary(id).graded.isNotEmpty) summary(id).gpa];
    return g.isEmpty ? null : g.reduce((a, b) => a + b) / g.length;
  }

  Set<int> atRiskIds() => {for (final id in students.keys) if (summary(id).atRisk) id};

  Map<String, int> distribution() {
    final d = {for (final l in ['A', 'B', 'C', 'D', 'F']) l: 0};
    for (final e in enrollments) {
      final r = result(e['student_id'] as int, e['course_id'] as int);
      if (r != null && r.hasGrades) d[r.letter] = d[r.letter]! + 1;
    }
    return d;
  }
}

// ---------- Makes the loaded snapshot available to every tab ----------
class SnapshotScope extends InheritedWidget {
  final Snapshot snapshot;
  final VoidCallback reload;
  final Profile profile;
  const SnapshotScope({super.key, required this.snapshot, required this.reload, required this.profile, required super.child});
  static SnapshotScope of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<SnapshotScope>()!;
  @override
  bool updateShouldNotify(SnapshotScope old) => old.snapshot != snapshot;
}

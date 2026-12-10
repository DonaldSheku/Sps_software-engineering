import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final db = Supabase.instance.client;
typedef Rows = List<Map<String, dynamic>>;

// ---------- Error handling ----------
String friendlyError(Object e) {
  final s = e.toString();
  if (s.contains('SocketException') || s.contains('ClientException') || s.contains('Failed host lookup')) {
    return 'Network error. Check your internet connection and try again.';
  }
  if (e is AuthException) {
    if (e.message.contains('Database error')) {
      return 'No student or lecturer record uses this email. Ask the administrator to add you first.';
    }
    return e.message;
  }
  if (e is PostgrestException) {
    switch (e.code) {
      case '23505':
        return 'That record already exists (duplicate value).';
      case '23503':
        return 'This record is linked to other data and cannot be changed or removed.';
      case '23514':
        return 'A value is outside the allowed range.';
      case '42501':
        return 'You do not have permission to do that.';
    }
    return 'Database error: ${e.message}';
  }
  return 'Something went wrong. Please try again.';
}

void snack(BuildContext c, String m, {bool error = false}) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m), backgroundColor: error ? Colors.red[700] : null));
}

Future<bool> confirm(BuildContext c, String msg) async =>
    await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: const Text('Please confirm'),
        content: Text(msg),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Yes')),
        ],
      ),
    ) ??
    false;

Widget logoutButton() =>
    IconButton(icon: const Icon(Icons.logout), tooltip: 'Log out', onPressed: () => db.auth.signOut());

// ---------- Loading / error / empty wrapper ----------
class Load<T> extends StatefulWidget {
  final Future<T> Function() fetch;
  final Widget Function(BuildContext, T, VoidCallback reload) builder;
  final bool Function(T)? isEmpty;
  final String emptyText;
  const Load({super.key, required this.fetch, required this.builder, this.isEmpty, this.emptyText = 'No data found.'});
  @override
  State<Load<T>> createState() => _LoadState<T>();
}

class _LoadState<T> extends State<Load<T>> {
  late Future<T> f = widget.fetch();
  void reload() => setState(() => f = widget.fetch());
  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: f,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()));
          }
          if (s.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 40),
                  const SizedBox(height: 8),
                  Text(friendlyError(s.error!), textAlign: TextAlign.center),
                  TextButton.icon(onPressed: reload, icon: const Icon(Icons.refresh), label: const Text('Retry')),
                ]),
              ),
            );
          }
          final d = s.data as T;
          if (widget.isEmpty?.call(d) ?? false) {
            return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(widget.emptyText)));
          }
          return widget.builder(c, d, reload);
        },
      );
}

// ---------- Profile ----------
class Profile {
  final String role;
  final int? studentId, lecturerId;
  Profile(this.role, this.studentId, this.lecturerId);
}

Future<Profile?> loadProfile() async {
  final u = db.auth.currentUser;
  if (u == null) return null;
  final r = await db.from('users').select().eq('auth_id', u.id).maybeSingle();
  if (r == null) return null;
  return Profile(r['role'], r['student_id'], r['lecturer_id']);
}

// ---------- Grade calculation (computed on display, never stored) ----------
String gradeLetter(double s) => s >= 80 ? 'A' : s >= 70 ? 'B' : s >= 60 ? 'C' : s >= 50 ? 'D' : 'F';
double gradePoint(String l) => {'A': 4.0, 'B': 3.0, 'C': 2.0, 'D': 1.0, 'F': 0.0}[l]!;

double weightedTotal(Rows assessments, Map<int, double> scores) {
  double t = 0;
  for (final a in assessments) {
    final s = scores[a['assessment_id']];
    if (s != null) t += s * (a['weight_percentage'] as num) / 100;
  }
  return t;
}

double gpa(Rows results) {
  double pts = 0, cr = 0;
  for (final r in results) {
    final c = (r['course']['credit_hours'] as num).toDouble();
    pts += gradePoint(r['letter']) * c;
    cr += c;
  }
  return cr == 0 ? 0 : pts / cr;
}

// ---------- Report data ----------
Future<Map<String, dynamic>> courseResults(int courseId) async {
  final ass = await db.from('assessment').select().eq('course_id', courseId).order('assessment_id');
  final enr = await db
      .from('enrollment')
      .select('student_id, student(first_name,last_name,registration_number)')
      .eq('course_id', courseId);
  final ids = ass.map((a) => a['assessment_id']).toList();
  final Rows grades = ids.isEmpty ? [] : await db.from('grade').select().inFilter('assessment_id', ids);
  final rows = enr.map((e) {
    final sid = e['student_id'];
    final scores = <int, double>{
      for (final g in grades.where((g) => g['student_id'] == sid)) g['assessment_id'] as int: (g['score'] as num).toDouble()
    };
    final t = weightedTotal(ass, scores);
    return {'student': e['student'], 'scores': scores, 'final': t, 'letter': gradeLetter(t)};
  }).toList();
  return {'assessments': ass, 'rows': rows};
}

Future<Rows> studentResults(int studentId) async {
  final enr = await db.from('enrollment').select('course(*)').eq('student_id', studentId);
  final out = <Map<String, dynamic>>[];
  for (final e in enr) {
    final c = e['course'];
    final ass = await db.from('assessment').select().eq('course_id', c['course_id']).order('assessment_id');
    final ids = ass.map((a) => a['assessment_id']).toList();
    final Rows grades =
        ids.isEmpty ? [] : await db.from('grade').select().eq('student_id', studentId).inFilter('assessment_id', ids);
    final scores = <int, double>{for (final g in grades) g['assessment_id'] as int: (g['score'] as num).toDouble()};
    final t = weightedTotal(ass, scores);
    out.add({'course': c, 'assessments': ass, 'scores': scores, 'final': t, 'letter': gradeLetter(t)});
  }
  return out;
}

class ResultsTable extends StatelessWidget {
  final Map<String, dynamic> data;
  const ResultsTable(this.data, {super.key});
  @override
  Widget build(BuildContext context) {
    final rows = data['rows'] as List;
    final ass = (data['assessments'] as List).cast<Map<String, dynamic>>();
    if (rows.isEmpty) return const Center(child: Text('No students enrolled in this course.'));
    final avg = rows.fold<double>(0, (s, r) => s + r['final']) / rows.length;
    final pass = rows.where((r) => r['final'] >= 50).length * 100 / rows.length;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 12, runSpacing: 12, children: [
          _ReportMetric(label: 'Students', value: '${rows.length}', icon: Icons.people_outline),
          _ReportMetric(label: 'Class average', value: '${avg.toStringAsFixed(1)}%', icon: Icons.insights_outlined),
          _ReportMetric(label: 'Pass rate', value: '${pass.toStringAsFixed(0)}%', icon: Icons.check_circle_outline),
        ]),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
            headingRowColor: const WidgetStatePropertyAll(Color(0xFFF2F6F9)),
            headingTextStyle: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF334155)),
            dataRowMinHeight: 54,
            dataRowMaxHeight: 64,
            columns: [
              const DataColumn(label: Text('Reg No')),
              const DataColumn(label: Text('Name')),
              for (final a in ass) DataColumn(label: Text('${a['assessment_name']} (${a['weight_percentage']}%)')),
              const DataColumn(label: Text('Final %')),
              const DataColumn(label: Text('Grade')),
            ],
            rows: [
              for (final r in rows)
                DataRow(cells: [
                  DataCell(Text('${r['student']['registration_number']}')),
                  DataCell(Text('${r['student']['first_name']} ${r['student']['last_name']}')),
                  for (final a in ass) DataCell(Text((r['scores'][a['assessment_id']] as double?)?.toStringAsFixed(1) ?? '-')),
                  DataCell(Text((r['final'] as double).toStringAsFixed(1))),
                  DataCell(GradeChip(r['letter'])),
                ])
            ],
            ),
          ),
        ),
      ]),
    );
  }
}

class _ReportMetric extends StatelessWidget {
  final String label, value;
  final IconData icon;
  const _ReportMetric({required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE5EAF0))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: const Color(0xFF147D82)),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: const Color(0xFF64748B))),
          ]),
        ]),
      );
}

// ---------- Shared UI helpers ----------
Color gradeColor(String l) => switch (l) {
      'A' => Colors.green.shade700,
      'B' => Colors.lightGreen.shade800,
      'C' => Colors.orange.shade800,
      'D' => Colors.deepOrange,
      _ => Colors.red.shade700,
    };

class GradeChip extends StatelessWidget {
  final String letter;
  const GradeChip(this.letter, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(color: gradeColor(letter).withValues(alpha: .14), borderRadius: BorderRadius.circular(20)),
        child: Text(letter, style: TextStyle(fontWeight: FontWeight.bold, color: gradeColor(letter))),
      );
}

String _first(Object? s) => (s?.toString() ?? '').isEmpty ? '' : s.toString()[0];
String initials(Object? a, Object? b) => '${_first(a)}${_first(b)}'.toUpperCase();

class FadeIn extends StatelessWidget {
  final Widget child;
  const FadeIn({super.key, required this.child});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOut,
        builder: (c, v, w) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 16), child: w)),
        child: child,
      );
}

const brandGradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF173B64), Color(0xFF147D82)]);

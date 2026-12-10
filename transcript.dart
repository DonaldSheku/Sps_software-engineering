import 'package:flutter/material.dart';
import 'core.dart';

class TranscriptsPage extends StatelessWidget {
  const TranscriptsPage({super.key});
  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: const Text('Student Transcripts')), body: const TranscriptList());
}

/// Searchable list of every student; tap one to open the transcript.
class TranscriptList extends StatefulWidget {
  const TranscriptList({super.key});
  @override
  State<TranscriptList> createState() => _TranscriptListState();
}

class _TranscriptListState extends State<TranscriptList> {
  String q = '';
  String? prog;

  @override
  Widget build(BuildContext context) => Load<Rows>(
        fetch: () => db
            .from('student')
            .select('student_id, registration_number, first_name, last_name, programme(programme_name)')
            .order('first_name'),
        isEmpty: (l) => l.isEmpty,
        emptyText: 'No students found.',
        builder: (c, rows, _) {
          final progs = rows.map((r) => r['programme']?['programme_name']).whereType<String>().toSet().toList()..sort();
          final shown = rows.where((r) {
            if (prog != null && r['programme']?['programme_name'] != prog) return false;
            return '${r['first_name']} ${r['last_name']} ${r['registration_number']}'.toLowerCase().contains(q.toLowerCase());
          }).toList();
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search by name or registration number'),
                onChanged: (v) => setState(() => q = v),
              ),
            ),
            SizedBox(
              height: 52,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                for (final p in [null, ...progs])
                  Padding(
                    padding: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
                    child: ChoiceChip(label: Text(p ?? 'All programmes'), selected: prog == p, onSelected: (_) => setState(() => prog = p)),
                  ),
              ]),
            ),
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: Text('No matching students.'))
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (c, i) {
                        final r = shown[i];
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFFEAF1F7),
                              child: Text(initials(r['first_name'], r['last_name']), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF173B64))),
                            ),
                            title: Text('${r['first_name']} ${r['last_name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text('${r['registration_number']}  •  ${r['programme']?['programme_name'] ?? '-'}'),
                            trailing: const Row(mainAxisSize: MainAxisSize.min, children: [Text('Transcript'), Icon(Icons.chevron_right)]),
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TranscriptScreen(r['student_id']))),
                          ),
                        );
                      },
                    ),
            ),
          ]);
        },
      );
}

class TranscriptScreen extends StatelessWidget {
  final int studentId;
  const TranscriptScreen(this.studentId, {super.key});
  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: const Text('Academic Transcript')), body: TranscriptView(studentId));
}

class TranscriptView extends StatelessWidget {
  final int studentId;
  const TranscriptView(this.studentId, {super.key});

  Future<Map<String, dynamic>> _fetch() async {
    final s = await db
        .from('student')
        .select('*, programme(programme_name, department(department_name))')
        .eq('student_id', studentId)
        .single();
    return {'s': s, 'r': await studentResults(studentId)};
  }

  Widget _box(String label, String value, IconData icon, Color color) => Expanded(
        child: Card(
          margin: const EdgeInsets.all(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(children: [
              Icon(icon, color: color),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              Text(label, style: const TextStyle(fontSize: 12)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Load<Map<String, dynamic>>(
        fetch: _fetch,
        builder: (c, d, reload) {
          final s = d['s'] as Map<String, dynamic>;
          final res = (d['r'] as List).cast<Map<String, dynamic>>();
          final p = s['programme'];
          final credits = res.fold<num>(0, (a, r) => a + (r['course']['credit_hours'] as num));
          final pending = res.any((r) => (r['scores'] as Map).length < (r['assessments'] as List).length);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: ListView(padding: const EdgeInsets.all(12), children: [
                FadeIn(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(18)),
                    child: Row(children: [
                      CircleAvatar(
                        radius: 34,
                        backgroundColor: Colors.white24,
                        child: Text(initials(s['first_name'], s['last_name']), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${s['first_name']} ${s['last_name']}', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text('Reg No: ${s['registration_number']}', style: const TextStyle(color: Colors.white70)),
                          Text('${p?['programme_name'] ?? '-'}  •  ${p?['department']?['department_name'] ?? '-'}', style: const TextStyle(color: Colors.white70)),
                        ]),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 8),
                FadeIn(
                  child: Row(children: [
                    _box('Cumulative GPA', gpa(res).toStringAsFixed(2), Icons.star, Colors.amber.shade700),
                    _box('Credit hours', '$credits', Icons.timer_outlined, const Color(0xFF173B64)),
                    _box('Courses', '${res.length}', Icons.menu_book, const Color(0xFF147D82)),
                  ]),
                ),
                if (res.isEmpty)
                  const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('This student is not enrolled in any course yet.')))
                else
                  FadeIn(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            headingRowColor: const WidgetStatePropertyAll(Color(0xFFF2F6F9)),
                            headingTextStyle: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                            dataRowMinHeight: 54,
                            columns: const [
                              DataColumn(label: Text('Code')),
                              DataColumn(label: Text('Course')),
                              DataColumn(label: Text('Credits'), numeric: true),
                              DataColumn(label: Text('Final %'), numeric: true),
                              DataColumn(label: Text('Grade')),
                              DataColumn(label: Text('Points'), numeric: true),
                            ],
                            rows: [
                              for (final r in res)
                                DataRow(cells: [
                                  DataCell(Text('${r['course']['course_code']}', style: const TextStyle(fontWeight: FontWeight.w600))),
                                  DataCell(Text('${r['course']['course_name']}')),
                                  DataCell(Text('${r['course']['credit_hours']}')),
                                  DataCell(Text((r['final'] as double).toStringAsFixed(1))),
                                  DataCell(GradeChip(r['letter'])),
                                  DataCell(Text(gradePoint(r['letter']).toStringAsFixed(1))),
                                ]),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  child: Text(
                    '${pending ? 'Some assessments are not graded yet; final marks use graded work only.\n' : ''}'
                    'Grading scale: A 80-100, B 70-79, C 60-69, D 50-59, F below 50. '
                    'GPA points: A=4, B=3, C=2, D=1, F=0, weighted by credit hours.\n'
                    'Generated on ${DateTime.now().toIso8601String().substring(0, 10)}',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ),
              ]),
            ),
          );
        },
      );
}

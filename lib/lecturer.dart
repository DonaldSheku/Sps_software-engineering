import 'package:flutter/material.dart';
import 'core.dart';
import 'transcript.dart';

class LecturerHome extends StatefulWidget {
  final int lecturerId;
  const LecturerHome({super.key, required this.lecturerId});
  @override
  State<LecturerHome> createState() => _LecturerHomeState();
}

class _LecturerHomeState extends State<LecturerHome> {
  int tab = 0;
  static const colors = [Colors.indigo, Colors.teal, Colors.orange, Colors.purple, Colors.green, Colors.red];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tab == 0 ? 'My Courses' : 'Student Transcripts'), actions: [logoutButton()]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'My Courses'),
            NavigationDestination(icon: Icon(Icons.description_outlined), selectedIcon: Icon(Icons.description), label: 'Transcripts'),
          ],
        ),
        body: tab == 1
            ? const TranscriptList()
            : Load<Rows>(
                fetch: () => db.from('course').select().eq('lecturer_id', widget.lecturerId).order('course_code'),
                isEmpty: (l) => l.isEmpty,
                emptyText: 'No courses have been assigned to you yet.',
                builder: (c, list, _) => ListView(padding: const EdgeInsets.symmetric(vertical: 12), children: [
                  for (var n = 0; n < list.length; n++)
                    FadeIn(
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          leading: CircleAvatar(
                            radius: 26,
                            backgroundColor: colors[n % colors.length].withValues(alpha: .15),
                            child: Text('${list[n]['course_code']}'.replaceAll(RegExp(r'\d'), ''), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: colors[n % colors.length])),
                          ),
                          title: Text('${list[n]['course_code']} - ${list[n]['course_name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('${list[n]['credit_hours']} credit hours  •  tap to manage assessments and scores'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CourseScreen(list[n]))),
                        ),
                      ),
                    ),
                ]),
              ),
      );
}

class CourseScreen extends StatelessWidget {
  final Map<String, dynamic> course;
  const CourseScreen(this.course, {super.key});
  @override
  Widget build(BuildContext context) {
    final id = course['course_id'] as int;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text('${course['course_code']} ${course['course_name']}'),
          bottom: const TabBar(tabs: [Tab(text: 'Assessments'), Tab(text: 'Scores'), Tab(text: 'Results')]),
        ),
        body: TabBarView(children: [
          _Assessments(id),
          _Scores(id),
          Load<Map<String, dynamic>>(
            fetch: () => courseResults(id),
            builder: (c, d, reload) => Column(children: [
              Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: reload, icon: const Icon(Icons.refresh), label: const Text('Refresh'))),
              Expanded(child: ResultsTable(d)),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ---------- Assessments ----------
const assessmentTypes = ['Test', 'Assignment', 'Project', 'Examination', 'Quiz'];

class _Assessments extends StatefulWidget {
  final int courseId;
  const _Assessments(this.courseId);
  @override
  State<_Assessments> createState() => _AssessmentsState();
}

class _AssessmentsState extends State<_Assessments> {
  int _k = 0;

  @override
  Widget build(BuildContext context) => Load<Rows>(
        key: ValueKey(_k),
        fetch: () => db.from('assessment').select().eq('course_id', widget.courseId).order('assessment_id'),
        builder: (c, rows, _) {
          final total = rows.fold<double>(0, (s, a) => s + (a['weight_percentage'] as num));
          return ListView(children: [
            ListTile(
              title: Text('Total weight: ${total.toStringAsFixed(0)}%'),
              subtitle: total == 100 ? null : const Text('Weights should add up to 100%', style: TextStyle(color: Colors.orange)),
              trailing: FilledButton.icon(onPressed: () => _form(null, total), icon: const Icon(Icons.add), label: const Text('Add')),
            ),
            if (rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No assessments yet.'))),
            for (final a in rows)
              ListTile(
                title: Text('${a['assessment_name']} (${a['assessment_type']})'),
                subtitle: Text('Weight: ${a['weight_percentage']}%'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(icon: const Icon(Icons.edit), onPressed: () => _form(a, total - (a['weight_percentage'] as num))),
                  IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => _delete(a)),
                ]),
              ),
          ]);
        },
      );

  Future<void> _delete(Map<String, dynamic> a) async {
    if (!await confirm(context, 'Delete this assessment and its scores?')) return;
    try {
      await db.from('grade').delete().eq('assessment_id', a['assessment_id']);
      await db.from('assessment').delete().eq('assessment_id', a['assessment_id']);
      if (mounted) setState(() => _k++);
    } catch (e) {
      if (mounted) snack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _form(Map<String, dynamic>? a, num others) async {
    final key = GlobalKey<FormState>();
    final name = TextEditingController(text: a?['assessment_name'] ?? '');
    final weight = TextEditingController(text: '${a?['weight_percentage'] ?? ''}');
    String type = a?['assessment_type'] ?? assessmentTypes.first;
    bool saving = false;
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dc) => StatefulBuilder(
        builder: (dc, set) => AlertDialog(
          title: Text(a == null ? 'Add assessment' : 'Edit assessment'),
          content: Form(
            key: key,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Name (e.g. Quiz 1)', border: OutlineInputBorder()),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Name is required' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: type,
                decoration: const InputDecoration(labelText: 'Type', border: OutlineInputBorder()),
                items: [for (final t in assessmentTypes) DropdownMenuItem(value: t, child: Text(t))],
                onChanged: (v) => type = v!,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: weight,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Weight %', border: OutlineInputBorder()),
                validator: (v) {
                  final w = double.tryParse(v ?? '');
                  if (w == null || w <= 0 || w > 100) return 'Enter a number between 1 and 100';
                  if (others + w > 100) return 'Total weight would exceed 100% (${(100 - others).toStringAsFixed(0)}% left)';
                  return null;
                },
              ),
              if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: Colors.red))),
            ]),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(dc), child: const Text('Cancel')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!key.currentState!.validate()) return;
                      set(() => saving = true);
                      final data = {
                        'course_id': widget.courseId,
                        'assessment_name': name.text.trim(),
                        'assessment_type': type,
                        'weight_percentage': double.parse(weight.text),
                      };
                      try {
                        if (a == null) {
                          await db.from('assessment').insert(data);
                        } else {
                          await db.from('assessment').update(data).eq('assessment_id', a['assessment_id']);
                        }
                        if (dc.mounted) Navigator.pop(dc, true);
                      } catch (x) {
                        set(() {
                          saving = false;
                          err = friendlyError(x);
                        });
                      }
                    },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) setState(() => _k++);
  }
}

// ---------- Score entry ----------
class _Scores extends StatelessWidget {
  final int courseId;
  const _Scores(this.courseId);
  @override
  Widget build(BuildContext context) => Load<Rows>(
        fetch: () => db.from('assessment').select().eq('course_id', courseId).order('assessment_id'),
        isEmpty: (l) => l.isEmpty,
        emptyText: 'Create an assessment first (Assessments tab).',
        builder: (c, ass, _) => _ScorePicker(ass, courseId),
      );
}

class _ScorePicker extends StatefulWidget {
  final Rows ass;
  final int courseId;
  const _ScorePicker(this.ass, this.courseId);
  @override
  State<_ScorePicker> createState() => _ScorePickerState();
}

class _ScorePickerState extends State<_ScorePicker> {
  int? sel;

  Future<Map<String, dynamic>> _data(int aid) async {
    final students = await db
        .from('enrollment')
        .select('student_id, student(first_name,last_name,registration_number)')
        .eq('course_id', widget.courseId);
    final grades = await db.from('grade').select().eq('assessment_id', aid);
    return {
      'students': students,
      'scores': {for (final g in grades) g['student_id'] as int: g['score']},
    };
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: DropdownButton<int>(
            isExpanded: true,
            value: sel,
            hint: const Text('Choose an assessment'),
            items: [
              for (final a in widget.ass)
                DropdownMenuItem(value: a['assessment_id'] as int, child: Text('${a['assessment_name']} (${a['weight_percentage']}%)'))
            ],
            onChanged: (v) => setState(() => sel = v),
          ),
        ),
        if (sel != null)
          Expanded(
            child: Load<Map<String, dynamic>>(
              key: ValueKey(sel),
              fetch: () => _data(sel!),
              isEmpty: (d) => (d['students'] as List).isEmpty,
              emptyText: 'No students are enrolled in this course.',
              builder: (c, d, _) => _ScoreList(sel!, (d['students'] as List).cast<Map<String, dynamic>>(), d['scores'] as Map<int, dynamic>),
            ),
          ),
      ]);
}

class _ScoreList extends StatefulWidget {
  final int assessmentId;
  final Rows students;
  final Map<int, dynamic> scores;
  const _ScoreList(this.assessmentId, this.students, this.scores);
  @override
  State<_ScoreList> createState() => _ScoreListState();
}

class _ScoreListState extends State<_ScoreList> {
  late final Map<int, TextEditingController> ctrl = {
    for (final s in widget.students) s['student_id'] as int: TextEditingController(text: '${widget.scores[s['student_id']] ?? ''}')
  };
  bool saving = false;

  Future<void> _save() async {
    final list = <Map<String, dynamic>>[];
    for (final en in ctrl.entries) {
      final t = en.value.text.trim();
      if (t.isEmpty) continue;
      final v = double.tryParse(t);
      if (v == null || v < 0 || v > 100) {
        snack(context, 'Scores must be numbers between 0 and 100.', error: true);
        return;
      }
      list.add({'student_id': en.key, 'assessment_id': widget.assessmentId, 'score': v});
    }
    if (list.isEmpty) {
      snack(context, 'Enter at least one score.', error: true);
      return;
    }
    setState(() => saving = true);
    try {
      await db.from('grade').upsert(list, onConflict: 'student_id,assessment_id');
      if (mounted) snack(context, 'Scores saved');
    } catch (e) {
      if (mounted) snack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Expanded(
          child: ListView(children: [
            for (final s in widget.students)
              ListTile(
                title: Text('${s['student']['first_name']} ${s['student']['last_name']}'),
                subtitle: Text('${s['student']['registration_number']}'),
                trailing: SizedBox(
                  width: 90,
                  child: TextField(
                    controller: ctrl[s['student_id']],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(hintText: '0-100', border: OutlineInputBorder(), isDense: true),
                  ),
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: saving ? null : _save,
              child: saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save scores'),
            ),
          ),
        ),
      ]);
}

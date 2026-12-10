import 'package:flutter/material.dart';
import 'core.dart';
import 'transcript.dart';

// ---------- Generic CRUD configuration ----------
class Ref {
  final String table, id;
  final List<String> cols;
  Ref(this.table, this.id, this.cols);
}

class Fld {
  final String key, label;
  final bool req, num, date, email;
  final Ref? ref;
  final List<String>? opts;
  Fld(this.key, this.label, {this.req = true, this.num = false, this.date = false, this.email = false, this.ref, this.opts});
}

class Entity {
  final String title, table, pk;
  final List<Fld> fields;
  Entity(this.title, this.table, this.pk, this.fields);
}

final deptRef = Ref('department', 'department_id', ['department_name']);
final entities = <Entity>[
  Entity('Departments', 'department', 'department_id', [Fld('department_name', 'Department name')]),
  Entity('Programmes', 'programme', 'programme_id', [
    Fld('programme_name', 'Programme name'),
    Fld('department_id', 'Department', ref: deptRef),
  ]),
  Entity('Students', 'student', 'student_id', [
    Fld('registration_number', 'Registration number'),
    Fld('first_name', 'First name'),
    Fld('last_name', 'Last name'),
    Fld('gender', 'Gender', opts: ['Male', 'Female']),
    Fld('date_of_birth', 'Date of birth', date: true),
    Fld('email', 'Email', email: true),
    Fld('phone_number', 'Phone', req: false),
    Fld('programme_id', 'Programme', ref: Ref('programme', 'programme_id', ['programme_name'])),
  ]),
  Entity('Lecturers', 'lecturer', 'lecturer_id', [
    Fld('first_name', 'First name'),
    Fld('last_name', 'Last name'),
    Fld('email', 'Email', email: true),
    Fld('phone_number', 'Phone', req: false),
    Fld('department_id', 'Department', ref: deptRef),
  ]),
  Entity('Courses', 'course', 'course_id', [
    Fld('course_code', 'Course code'),
    Fld('course_name', 'Course name'),
    Fld('credit_hours', 'Credit hours', num: true),
    Fld('lecturer_id', 'Lecturer', ref: Ref('lecturer', 'lecturer_id', ['first_name', 'last_name'])),
  ]),
  Entity('Enrollments', 'enrollment', 'enrollment_id', [
    Fld('student_id', 'Student', ref: Ref('student', 'student_id', ['registration_number', 'first_name', 'last_name'])),
    Fld('course_id', 'Course', ref: Ref('course', 'course_id', ['course_code', 'course_name'])),
    Fld('academic_year', 'Academic year (e.g. 2026/2027)'),
  ]),
];

// ---------- Dashboard ----------
final entityStyle = <String, (IconData, Color)>{
  'department': (Icons.apartment, Colors.blue),
  'programme': (Icons.account_tree, Colors.teal),
  'student': (Icons.people, Colors.indigo),
  'lecturer': (Icons.badge, Colors.orange),
  'course': (Icons.menu_book, Colors.green),
  'enrollment': (Icons.how_to_reg, Colors.purple),
};

class AdminHome extends StatelessWidget {
  const AdminHome({super.key});

  void _open(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    final tiles = <(String, IconData, Color, Widget)>[
      for (final e in entities) (e.title, entityStyle[e.table]!.$1, entityStyle[e.table]!.$2, EntityScreen(e)),
      ('Student Transcripts', Icons.description, Colors.brown, const TranscriptsPage()),
      ('Reports & Grades', Icons.bar_chart, Colors.red, const ReportsScreen()),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Administrator Dashboard'), actions: [logoutButton()]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        FadeIn(
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              const CircleAvatar(radius: 28, backgroundColor: Colors.white24, child: Icon(Icons.admin_panel_settings, color: Colors.white, size: 30)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Welcome back, Administrator', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(db.auth.currentUser?.email ?? '', style: const TextStyle(color: Colors.white70)),
                ]),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Load<Map<String, int>>(
          fetch: () async => {for (final t in ['student', 'lecturer', 'course', 'enrollment']) t: await db.from(t).count()},
          builder: (c, m, _) => Wrap(spacing: 12, runSpacing: 12, children: [
            for (final en in m.entries) FadeIn(child: _Stat(en.key, en.value, () => _open(context, EntityScreen(entities.firstWhere((e) => e.table == en.key))))),
          ]),
        ),
        const SizedBox(height: 20),
        Text('Manage', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        GridView.extent(
          maxCrossAxisExtent: 220,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.4,
          children: [
            for (final t in tiles)
              FadeIn(
                child: Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _open(context, t.$4),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      CircleAvatar(radius: 24, backgroundColor: t.$3.withValues(alpha: .15), child: Icon(t.$2, color: t.$3, size: 26)),
                      const SizedBox(height: 10),
                      Text(t.$1, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ),
              ),
          ],
        ),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  final String table;
  final int value;
  final VoidCallback onTap;
  const _Stat(this.table, this.value, this.onTap);
  @override
  Widget build(BuildContext context) {
    final st = entityStyle[table]!;
    final label = entities.firstWhere((e) => e.table == table).title;
    return SizedBox(
      width: 200,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              CircleAvatar(backgroundColor: st.$2.withValues(alpha: .15), child: Icon(st.$1, color: st.$2)),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: value.toDouble()),
                  duration: const Duration(milliseconds: 900),
                  builder: (c, v, _) => Text('${v.round()}', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                ),
                Text(label),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

// ---------- Generic CRUD screen with search + filter ----------
class EntityScreen extends StatefulWidget {
  final Entity e;
  const EntityScreen(this.e, {super.key});
  @override
  State<EntityScreen> createState() => _EntityScreenState();
}

class _EntityScreenState extends State<EntityScreen> {
  String q = '';
  dynamic filter;
  int _k = 0;
  Entity get e => widget.e;
  Map<String, Map<dynamic, String>> _refs = {};

  Future<Map<String, dynamic>> _fetch() async {
    final rows = await db.from(e.table).select().order(e.pk);
    final refs = <String, Map<dynamic, String>>{};
    for (final f in e.fields.where((f) => f.ref != null)) {
      final r = f.ref!;
      final d = await db.from(r.table).select();
      refs[f.key] = {for (final x in d) x[r.id]: r.cols.map((c) => x[c]).join(' ')};
    }
    _refs = refs;
    return {'rows': rows, 'refs': refs};
  }

  String _display(Fld f, Map<String, dynamic> r, Map<String, Map<dynamic, String>> refs) =>
      '${f.ref != null ? (refs[f.key]?[r[f.key]] ?? '?') : (r[f.key] ?? '')}';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(e.title)),
        floatingActionButton: FloatingActionButton.extended(onPressed: () => _form(null), icon: const Icon(Icons.add), label: const Text('Add')),
        body: Load<Map<String, dynamic>>(
          key: ValueKey(_k),
          fetch: _fetch,
          emptyText: 'No ${e.title.toLowerCase()} yet. Tap + to add one.',
          isEmpty: (d) => (d['rows'] as List).isEmpty,
          builder: (c, d, _) {
            final refs = d['refs'] as Map<String, Map<dynamic, String>>;
            final rows = (d['rows'] as List).cast<Map<String, dynamic>>();
            final ff = e.fields.where((f) => f.ref != null).firstOrNull;
            final shown = rows.where((r) {
              if (ff != null && filter != null && r[ff.key] != filter) return false;
              return e.fields.map((f) => _display(f, r, refs)).join(' ').toLowerCase().contains(q.toLowerCase());
            }).toList();
            final plain = e.fields.where((f) => f.ref == null).toList();
            return Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                child: TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search...', border: OutlineInputBorder()),
                  onChanged: (v) => setState(() => q = v),
                ),
              ),
              if (ff != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: DropdownButton<dynamic>(
                    isExpanded: true,
                    value: filter,
                    hint: Text('Filter by ${ff.label}'),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('All')),
                      for (final en in refs[ff.key]!.entries) DropdownMenuItem(value: en.key, child: Text(en.value)),
                    ],
                    onChanged: (v) => setState(() => filter = v),
                  ),
                ),
              Expanded(
                child: shown.isEmpty
                    ? const Center(child: Text('No matching records.'))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 90),
                        itemCount: shown.length,
                        itemBuilder: (c, i) {
                          final r = shown[i];
                          final head = plain.take(2).map((f) => _display(f, r, refs)).join(' ');
                          final rest = [
                            ...plain.skip(2).map((f) => _display(f, r, refs)),
                            ...e.fields.where((f) => f.ref != null).map((f) => _display(f, r, refs)),
                          ].where((s) => s.isNotEmpty).join(' · ');
                          final st = entityStyle[e.table]!;
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(backgroundColor: st.$2.withValues(alpha: .15), child: Icon(st.$1, color: st.$2)),
                              title: Text(head, style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text(rest),
                              onTap: () => _details(r, refs),
                              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                if (e.table == 'student')
                                  IconButton(
                                    tooltip: 'Transcript',
                                    icon: const Icon(Icons.description_outlined),
                                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TranscriptScreen(r['student_id']))),
                                  ),
                                IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: () => _form(r)),
                                IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: () => _delete(r)),
                              ]),
                            ),
                          );
                        },
                      ),
              ),
            ]);
          },
        ),
      );

  void _details(Map<String, dynamic> r, Map<String, Map<dynamic, String>> refs) => showDialog(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(e.title),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final f in e.fields) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text('${f.label}: ${_display(f, r, refs)}')),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Close'))],
        ),
      );

  Future<void> _delete(Map<String, dynamic> r) async {
    if (!await confirm(context, 'Delete this record? This cannot be undone.')) return;
    try {
      await db.from(e.table).delete().eq(e.pk, r[e.pk]);
      if (mounted) {
        snack(context, 'Deleted');
        setState(() => _k++);
      }
    } catch (err) {
      if (mounted) snack(context, friendlyError(err), error: true);
    }
  }

  Future<void> _form(Map<String, dynamic>? row) async {
    final key = GlobalKey<FormState>();
    bool saving = false;
    String? err;
    final vals = {for (final f in e.fields) f.key: row?[f.key]};
    final ctrl = {
      for (final f in e.fields.where((f) => f.ref == null && f.opts == null)) f.key: TextEditingController(text: '${row?[f.key] ?? ''}')
    };
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dc) => StatefulBuilder(
        builder: (dc, set) => AlertDialog(
          title: Text(row == null ? 'Add' : 'Edit'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Form(
                key: key,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final f in e.fields) Padding(padding: const EdgeInsets.only(bottom: 12), child: _field(f, vals, ctrl)),
                  if (err != null) Text(err!, style: const TextStyle(color: Colors.red)),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(dc), child: const Text('Cancel')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!key.currentState!.validate()) return;
                      set(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        final data = {for (final f in e.fields) f.key: _val(f, vals, ctrl)};
                        if (row == null) {
                          await db.from(e.table).insert(data);
                        } else {
                          await db.from(e.table).update(data).eq(e.pk, row[e.pk]);
                        }
                        if (dc.mounted) Navigator.pop(dc, true);
                      } catch (x) {
                        set(() {
                          saving = false;
                          err = friendlyError(x);
                        });
                      }
                    },
              child: saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      snack(context, 'Saved');
      setState(() => _k++);
    }
  }

  dynamic _val(Fld f, Map vals, Map<String, TextEditingController> ctrl) {
    if (f.ref != null || f.opts != null) return vals[f.key];
    final t = ctrl[f.key]!.text.trim();
    if (t.isEmpty) return null;
    return f.num ? int.parse(t) : t;
  }

  Widget _field(Fld f, Map vals, Map<String, TextEditingController> ctrl) {
    const border = OutlineInputBorder();
    if (f.ref != null || f.opts != null) {
      final items = f.ref != null
          ? [for (final en in (_refs[f.key] ?? {}).entries) DropdownMenuItem<dynamic>(value: en.key, child: Text(en.value))]
          : [for (final o in f.opts!) DropdownMenuItem<dynamic>(value: o, child: Text(o))];
      return DropdownButtonFormField<dynamic>(
        value: vals[f.key],
        isExpanded: true,
        decoration: InputDecoration(labelText: f.label, border: border),
        items: items,
        onChanged: (v) => vals[f.key] = v,
        validator: (v) => f.req && v == null ? 'Select ${f.label}' : null,
      );
    }
    return TextFormField(
      controller: ctrl[f.key],
      readOnly: f.date,
      keyboardType: f.num ? TextInputType.number : null,
      decoration: InputDecoration(
          labelText: f.label, border: border, suffixIcon: f.date ? const Icon(Icons.calendar_today) : null),
      onTap: f.date
          ? () async {
              final d = await showDatePicker(
                context: context,
                initialDate: DateTime.tryParse(ctrl[f.key]!.text) ?? DateTime(2000),
                firstDate: DateTime(1950),
                lastDate: DateTime(2100),
              );
              if (d != null) ctrl[f.key]!.text = d.toIso8601String().substring(0, 10);
            }
          : null,
      validator: (v) {
        final t = v?.trim() ?? '';
        if (t.isEmpty) return f.req ? '${f.label} is required' : null;
        if (f.num && (int.tryParse(t) == null || int.parse(t) <= 0)) return 'Enter a positive whole number';
        if (f.email && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) return 'Enter a valid email';
        return null;
      },
    );
  }
}

// ---------- Reports ----------
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  int? courseId;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Reports & Grades')),
        body: Load<Rows>(
          fetch: () => db.from('course').select().order('course_code'),
          isEmpty: (l) => l.isEmpty,
          emptyText: 'No courses yet.',
          builder: (c, courses, _) => Column(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: DropdownButton<int>(
                isExpanded: true,
                value: courseId,
                hint: const Text('Select a course'),
                items: [for (final x in courses) DropdownMenuItem(value: x['course_id'] as int, child: Text('${x['course_code']} - ${x['course_name']}'))],
                onChanged: (v) => setState(() => courseId = v),
              ),
            ),
            if (courseId != null)
              Expanded(
                child: Load<Map<String, dynamic>>(
                  key: ValueKey(courseId),
                  fetch: () => courseResults(courseId!),
                  builder: (c, d, reload) => Column(children: [
                    Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: reload, icon: const Icon(Icons.refresh), label: const Text('Refresh'))),
                    Expanded(child: ResultsTable(d)),
                  ]),
                ),
              ),
          ]),
        ),
      );
}

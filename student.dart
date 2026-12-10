import 'package:flutter/material.dart';
import 'core.dart';
import 'transcript.dart';

class StudentHome extends StatelessWidget {
  final int studentId;
  const StudentHome({super.key, required this.studentId});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Student Portal'),
            actions: [logoutButton()],
            bottom: const TabBar(tabs: [Tab(text: 'Profile'), Tab(text: 'Results & GPA'), Tab(text: 'Transcript')]),
          ),
          body: TabBarView(children: [_Profile(studentId), _Results(studentId), TranscriptView(studentId)]),
        ),
      );
}

class _Profile extends StatelessWidget {
  final int id;
  const _Profile(this.id);
  @override
  Widget build(BuildContext context) => Load<Map<String, dynamic>>(
        fetch: () => db.from('student').select('*, programme(programme_name, department(department_name))').eq('student_id', id).single(),
        builder: (c, s, _) {
          final p = s['programme'];
          final info = <(IconData, String, Object?)>[
            (Icons.badge, 'Registration No', s['registration_number']),
            (Icons.wc, 'Gender', s['gender']),
            (Icons.cake, 'Date of birth', s['date_of_birth']),
            (Icons.email, 'Email', s['email']),
            (Icons.phone, 'Phone', s['phone_number']),
            (Icons.school, 'Programme', p?['programme_name']),
            (Icons.apartment, 'Department', p?['department']?['department_name']),
          ];
          return ListView(padding: const EdgeInsets.all(12), children: [
            FadeIn(
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(18)),
                child: Row(children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: Colors.white24,
                    child: Text(initials(s['first_name'], s['last_name']), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text('${s['first_name']} ${s['last_name']}', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            for (final i in info)
              Card(child: ListTile(leading: Icon(i.$1, color: const Color(0xFF173B64)), title: Text(i.$2, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))), subtitle: Text('${i.$3 ?? '-'}', style: const TextStyle(fontSize: 16, color: Color(0xFF172B42)))),
          ]);
        },
      );
}

class _Results extends StatelessWidget {
  final int id;
  const _Results(this.id);
  @override
  Widget build(BuildContext context) => Load<Rows>(
        fetch: () => studentResults(id),
        isEmpty: (l) => l.isEmpty,
        emptyText: 'You are not enrolled in any course yet.',
        builder: (c, res, reload) => RefreshIndicator(
          onRefresh: () async => reload(),
          child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
            FadeIn(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(18)),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const Text('Current GPA (4.0 scale)', style: TextStyle(color: Colors.white, fontSize: 16)),
                  Text(gpa(res).toStringAsFixed(2), style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.bold)),
                ]),
              ),
            ),
            for (final r in res)
              Card(
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  shape: const Border(),
                  title: Text('${r['course']['course_code']} - ${r['course']['course_name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${r['course']['credit_hours']} credit hours'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('${(r['final'] as double).toStringAsFixed(1)}%  ', style: const TextStyle(fontWeight: FontWeight.bold)),
                    GradeChip(r['letter']),
                  ]),
                  children: [
                    if ((r['assessments'] as List).isEmpty) const ListTile(title: Text('No assessments yet.')),
                    for (final a in (r['assessments'] as List))
                      ListTile(
                        dense: true,
                        title: Text('${a['assessment_name']} (${a['assessment_type']})'),
                        subtitle: Text('Weight ${a['weight_percentage']}%'),
                        trailing: Text((r['scores'][a['assessment_id']] as double?)?.toStringAsFixed(1) ?? 'Not graded', style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                  ],
                ),
              ),
          ]),
        ),
      );
}

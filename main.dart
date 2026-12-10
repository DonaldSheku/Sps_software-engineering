import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core.dart';
import 'auth.dart';
import 'admin.dart';
import 'lecturer.dart';
import 'student.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://qkhbyhjgzkjdbtdhdktq.supabase.co',
    publishableKey: 'sb_publishable__O8bFaFBJRUzELOGLIxa9Q_aZ28F_BH',
  );
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Student Performance System',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
        home: const Gate(),
      );
}

/// Chooses the screen from the auth session and the user's role.
class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
        stream: db.auth.onAuthStateChange,
        builder: (context, _) {
          final user = db.auth.currentUser;
          if (user == null) return const AuthScreen();
          return Scaffold(
            body: Load<Profile?>(
              key: ValueKey(user.id),
              fetch: loadProfile,
              builder: (c, p, _) {
                if (p == null) return const NoProfile();
                switch (p.role) {
                  case 'ADMIN':
                    return const AdminHome();
                  case 'LECTURER':
                    return LecturerHome(lecturerId: p.lecturerId!);
                  default:
                    return StudentHome(studentId: p.studentId!);
                }
              },
            ),
          );
        },
      );
}

class NoProfile extends StatelessWidget {
  const NoProfile({super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('No profile is linked to this account.'),
          const SizedBox(height: 8),
          FilledButton(onPressed: () => db.auth.signOut(), child: const Text('Log out')),
        ]),
      );
}

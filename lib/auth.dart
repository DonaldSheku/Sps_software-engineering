import 'package:flutter/material.dart';
import 'core.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _key = GlobalKey<FormState>();
  final _email = TextEditingController(), _pass = TextEditingController(), _conf = TextEditingController();
  bool login = true, busy = false, hide = true;

  Future<void> _submit() async {
    if (!_key.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      if (login) {
        await db.auth.signInWithPassword(email: _email.text.trim(), password: _pass.text);
      } else {
        final r = await db.auth.signUp(email: _email.text.trim(), password: _pass.text);
        if (r.session == null && mounted) {
          snack(context, 'Account created. Confirm your email, then log in.');
          setState(() => login = true);
        }
      }
    } catch (e) {
      if (mounted) snack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(gradient: brandGradient),
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: FadeIn(
                  child: Card(
                    margin: EdgeInsets.zero,
                    elevation: 10,
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Form(
                        key: _key,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          const CircleAvatar(radius: 34, backgroundColor: Color(0xFFE8EAF6), child: Icon(Icons.school, size: 38, color: Color(0xFF3F51B5))),
                          const SizedBox(height: 12),
                          Text('Student Performance System', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 250),
                            child: Text(login ? 'Log in to continue' : 'Create your account', key: ValueKey(login), style: const TextStyle(color: Colors.black54)),
                          ),
                          const SizedBox(height: 24),
                          TextFormField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.email_outlined)),
                            validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v?.trim() ?? '') ? null : 'Enter a valid email',
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _pass,
                            obscureText: hide,
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => hide = !hide)),
                            ),
                            validator: (v) => (v ?? '').length < 6 ? 'At least 6 characters' : null,
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 250),
                            child: login
                                ? const SizedBox(width: double.infinity)
                                : Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: TextFormField(
                                      controller: _conf,
                                      obscureText: true,
                                      decoration: const InputDecoration(labelText: 'Confirm password', prefixIcon: Icon(Icons.lock_reset)),
                                      validator: (v) => v != _pass.text ? 'Passwords do not match' : null,
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: busy ? null : _submit,
                              child: busy
                                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : Text(login ? 'Log in' : 'Register'),
                            ),
                          ),
                          TextButton(
                            onPressed: busy ? null : () => setState(() => login = !login),
                            child: Text(login ? 'No account? Register' : 'Have an account? Log in'),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

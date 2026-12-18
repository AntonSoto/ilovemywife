import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'common.dart';
import 'feed.dart';
import 'profile.dart';
import 'push.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: const String.fromEnvironment('SUPABASE_URL'),
    anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
  );
  // iOS nativo (instalado con Apple ID gratis) no puede recibir push: ni se inicializa Firebase.
  if (pushSupported) {
    await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: const String.fromEnvironment('FB_API_KEY'),
        appId: kIsWeb ? const String.fromEnvironment('FB_WEB_APP_ID') : const String.fromEnvironment('FB_ANDROID_APP_ID'),
        messagingSenderId: const String.fromEnvironment('FB_SENDER_ID'),
        projectId: const String.fromEnvironment('FB_PROJECT_ID'),
      ),
    );
  }
  runApp(const LoveApp());
}

class LoveApp extends StatelessWidget {
  const LoveApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'I Love My Wife',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: Colors.pink, useMaterial3: true),
        home: StreamBuilder<AuthState>(
          stream: db.auth.onAuthStateChange,
          builder: (c, s) => db.auth.currentSession == null
              ? const LoginScreen()
              : Gate(key: ValueKey(db.auth.currentUser!.id)),
        ),
      );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;

  Future<void> _login() async {
    setState(() => _busy = true);
    try {
      await db.auth.signInWithPassword(email: _email.text.trim(), password: _pass.text);
    } catch (e) {
      if (mounted) toast(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: AutofillGroup(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.favorite, size: 64, color: Theme.of(context).colorScheme.primary),
                  Text('I Love My Wife', style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pass,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    decoration: const InputDecoration(labelText: 'Contraseña'),
                    onSubmitted: (_) => _login(),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: _busy ? null : _login, child: const Text('Entrar')),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Si aún no tienes perfil, te lo pide antes de entrar.
class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  late Future<Map<String, dynamic>?> _me = _load();
  Future<Map<String, dynamic>?> _load() => db.from('tw_profiles').select().eq('id', myId).maybeSingle();

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _me,
        builder: (c, s) {
          if (s.hasError) return Scaffold(body: Center(child: Text('Error: ${s.error}')));
          if (s.connectionState != ConnectionState.done) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          if (s.data == null) {
            return ProfileEditScreen(onSaved: () => setState(() => _me = _load()));
          }
          return const HomeScreen();
        },
      );
}

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final configured = supabaseUrl.startsWith('https://') && supabaseAnonKey.isNotEmpty;
  if (configured) {
    await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  }
  runApp(BeeLovedApp(backendConfigured: configured));
}

class BeeLovedApp extends StatelessWidget {
  const BeeLovedApp({super.key, required this.backendConfigured});
  final bool backendConfigured;

  @override
  Widget build(BuildContext context) {
    const plum = Color(0xFF54213D);
    return MaterialApp(
      title: 'BEELOVED',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: plum, brightness: Brightness.light),
        scaffoldBackgroundColor: const Color(0xFFFFF9F7),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFFFFF9F7)),
      ),
      home: WelcomeScreen(backendConfigured: backendConfigured),
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.backendConfigured});
  final bool backendConfigured;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.favorite_rounded, size: 62, color: Color(0xFF9D426C)),
                  const SizedBox(height: 18),
                  const Text('BEELOVED', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: 3)),
                  const SizedBox(height: 10),
                  const Text('Real people. Meaningful connections.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 16)),
                  const SizedBox(height: 36),
                  const Text('A more thoughtful way to meet someone.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  const Text('Build a genuine profile, discover compatible people and connect with respect.',
                    textAlign: TextAlign.center),
                  const SizedBox(height: 28),
                  FilledButton(
                    onPressed: backendConfigured ? null : () => _showSetup(context),
                    child: const Text('Get started'),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    backendConfigured
                      ? 'Backend configured. Authentication and onboarding are the next implementation step.'
                      : 'Development setup required: configure the BEELOVED Supabase URL and anon key to continue.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showSetup(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Backend not configured'),
        content: const Text('Set SUPABASE_URL and SUPABASE_ANON_KEY using Flutter --dart-define values. Never add service-role keys or private secrets to this app.'),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
      ),
    );
  }
}

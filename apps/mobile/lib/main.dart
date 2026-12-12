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
  Widget build(BuildContext context) => MaterialApp(
    title: 'BEELOVED',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF8B315B)),
      scaffoldBackgroundColor: const Color(0xFFFFF9F7),
      useMaterial3: true,
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        filled: true,
        fillColor: Colors.white,
      ),
    ),
    home: backendConfigured ? const AuthGate() : const SetupScreen(),
  );
}

class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(child: Padding(
      padding: EdgeInsets.all(28),
      child: Text('BEELOVED setup is incomplete. Configure the separate BEELOVED Supabase URL and public anon key using Flutter --dart-define. Never add a service-role key to this app.', textAlign: TextAlign.center),
    )),
  );
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) {
    final client = Supabase.instance.client;
    return StreamBuilder<AuthState>(
      stream: client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final user = client.auth.currentUser;
        if (user == null) return const AuthScreen();
        return FutureBuilder<Map<String, dynamic>?>(
          future: client.from('profiles').select().eq('id', user.id).maybeSingle(),
          builder: (context, profile) {
            if (profile.connectionState != ConnectionState.done) {
              return const LoadingScreen();
            }
            if (profile.hasError) return ErrorScreen(message: 'Could not load your profile. Please try again.');
            final data = profile.data;
            if (data == null || data['onboarding_complete'] != true) return const ProfileSetupScreen();
            return const DiscoveryScreen();
          },
        );
      },
    );
  }
}

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class ErrorScreen extends StatelessWidget {
  const ErrorScreen({super.key, required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Scaffold(body: Center(child: Padding(
    padding: const EdgeInsets.all(24),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(message, textAlign: TextAlign.center),
      const SizedBox(height: 16),
      FilledButton(onPressed: () => (context as Element).markNeedsBuild(), child: const Text('Retry')),
    ]),
  )));
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool creating = false;
  bool busy = false;
  String? error;
  String? notice;

  @override
  void dispose() { email.dispose(); password.dispose(); super.dispose(); }

  Future<void> submit() async {
    setState(() { busy = true; error = null; notice = null; });
    try {
      final auth = Supabase.instance.client.auth;
      if (creating) {
        final result = await auth.signUp(email: email.text.trim(), password: password.text);
        if (result.session == null && mounted) {
          setState(() => notice = 'Check your email to confirm your account, then sign in.');
        }
      } else {
        await auth.signInWithPassword(email: email.text.trim(), password: password.text);
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: ListView(padding: const EdgeInsets.all(28), shrinkWrap: true, children: [
        const SizedBox(height: 34),
        const Icon(Icons.favorite_rounded, size: 58, color: Color(0xFF9D426C)),
        const SizedBox(height: 12),
        const Text('BEELOVED', textAlign: TextAlign.center, style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: 3)),
        const SizedBox(height: 8),
        const Text('Real people. Meaningful connections.', textAlign: TextAlign.center),
        const SizedBox(height: 34),
        Text(creating ? 'Create your account' : 'Welcome back', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 18),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], decoration: const InputDecoration(labelText: 'Email address')),
        const SizedBox(height: 12),
        TextField(controller: password, obscureText: true, autofillHints: const [AutofillHints.password], decoration: const InputDecoration(labelText: 'Password')),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Colors.red))),
        if (notice != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(notice!, style: const TextStyle(color: Colors.green))),
        const SizedBox(height: 18),
        FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Please wait…' : creating ? 'Create account' : 'Sign in')),
        TextButton(onPressed: busy ? null : () => setState(() { creating = !creating; error = null; notice = null; }), child: Text(creating ? 'Already have an account? Sign in' : 'New here? Create an account')),
        const SizedBox(height: 12),
        const Text('You must be 18 or older. Be respectful, protect your privacy and never share financial details with people you have just met.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
      ]),
    ))),
  );
}

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});
  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final name = TextEditingController();
  final bio = TextEditingController();
  final city = TextEditingController();
  DateTime? birthDate;
  bool saving = false;
  String? error;

  @override
  void dispose() { name.dispose(); bio.dispose(); city.dispose(); super.dispose(); }

  Future<void> chooseBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(context: context, initialDate: DateTime(now.year - 25), firstDate: DateTime(1900), lastDate: DateTime(now.year - 18, now.month, now.day));
    if (picked != null) setState(() => birthDate = picked);
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty || birthDate == null) {
      setState(() => error = 'Enter a display name and date of birth.');
      return;
    }
    final today = DateTime.now();
    final adultDate = DateTime(birthDate!.year + 18, birthDate!.month, birthDate!.day);
    if (today.isBefore(adultDate)) {
      setState(() => error = 'BEELOVED is for adults aged 18 and over.');
      return;
    }
    setState(() { saving = true; error = null; });
    try {
      final user = Supabase.instance.client.auth.currentUser!;
      await Supabase.instance.client.from('profiles').upsert({
        'id': user.id,
        'display_name': name.text.trim(),
        'birth_date': birthDate!.toIso8601String().split('T').first,
        'bio': bio.text.trim(),
        'city': city.text.trim().isEmpty ? null : city.text.trim(),
        'onboarding_complete': true,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      if (mounted) Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const DiscoveryScreen()));
    } catch (_) {
      if (mounted) setState(() => error = 'Could not save your profile. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Your profile'), actions: [IconButton(onPressed: () => Supabase.instance.client.auth.signOut(), icon: const Icon(Icons.logout))]),
    body: ListView(padding: const EdgeInsets.all(24), children: [
      Text('Let people get to know you', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 8),
      const Text('Only share information you are comfortable making visible to other members.'),
      const SizedBox(height: 20),
      TextField(controller: name, maxLength: 60, decoration: const InputDecoration(labelText: 'Display name')),
      const SizedBox(height: 12),
      OutlinedButton.icon(onPressed: chooseBirthDate, icon: const Icon(Icons.calendar_month), label: Text(birthDate == null ? 'Date of birth (18+)' : 'Date of birth: ${birthDate!.day}/${birthDate!.month}/${birthDate!.year}')),
      const SizedBox(height: 12),
      TextField(controller: city, maxLength: 80, decoration: const InputDecoration(labelText: 'City or area (optional)')),
      const SizedBox(height: 12),
      TextField(controller: bio, maxLength: 500, maxLines: 4, decoration: const InputDecoration(labelText: 'About you (optional)')),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Colors.red))),
      const SizedBox(height: 18),
      FilledButton(onPressed: saving ? null : save, child: Text(saving ? 'Saving…' : 'Save and continue')),
    ]),
  );
}

class DiscoveryScreen extends StatefulWidget {
  const DiscoveryScreen({super.key});
  @override
  State<DiscoveryScreen> createState() => _DiscoveryScreenState();
}

class _DiscoveryScreenState extends State<DiscoveryScreen> {
  List<Map<String, dynamic>> people = [];
  bool loading = true;
  String? error;

  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    setState(() { loading = true; error = null; });
    try {
      final rows = await Supabase.instance.client.rpc('discover_profiles', params: {'result_limit': 20});
      people = (rows as List).cast<Map<String, dynamic>>();
    } catch (_) {
      error = 'Discovery is not available yet. Check that the latest BEELOVED database migrations are applied.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> like(Map<String, dynamic> person) async {
    try {
      final result = await Supabase.instance.client.rpc('like_profile', params: {'target_user_id': person['id']});
      final row = (result as List).first as Map;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(row['matched'] == true ? 'It is a match! Messaging is coming next.' : 'Like sent.')));
      await load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not send your like. Please try again.')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('BEELOVED'), actions: [
      IconButton(onPressed: load, icon: const Icon(Icons.refresh)),
      IconButton(onPressed: () => Supabase.instance.client.auth.signOut(), icon: const Icon(Icons.logout)),
    ]),
    body: loading ? const Center(child: CircularProgressIndicator()) : error != null
      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(error!, textAlign: TextAlign.center)))
      : people.isEmpty ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No profiles to show yet. Check back later.', textAlign: TextAlign.center)))
      : ListView.builder(
        padding: const EdgeInsets.all(18),
        itemCount: people.length,
        itemBuilder: (context, index) {
          final p = people[index];
          final dob = DateTime.parse(p['birth_date'] as String);
          final now = DateTime.now();
          var age = now.year - dob.year;
          if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) age--;
          return Card(
            clipBehavior: Clip.antiAlias,
            margin: const EdgeInsets.only(bottom: 16),
            child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const CircleAvatar(radius: 28, child: Icon(Icons.person, size: 30)),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${p['display_name']}, $age', style: Theme.of(context).textTheme.titleLarge),
                  if ((p['city'] ?? '').toString().isNotEmpty) Text(p['city'].toString()),
                ])),
                if (p['is_verified'] == true) const Icon(Icons.verified, color: Colors.blue),
              ]),
              if ((p['bio'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Text(p['bio'].toString())),
              const SizedBox(height: 16),
              SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: () => like(p), icon: const Icon(Icons.favorite), label: const Text('Like'))),
            ])),
          );
        },
      ),
  );
}

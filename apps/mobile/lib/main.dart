import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:image_picker/image_picker.dart';
import 'music_screen.dart';
import 'beeloved_audio.dart';
import 'persistent_music_bar.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Start the UI before optional media-service setup. A native audio-service
  // failure must never leave Android stuck on Flutter's launch splash screen.
  final configured = supabaseUrl.startsWith('https://') && supabaseAnonKey.isNotEmpty;
  if (configured) {
    await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  }
  runApp(BeeLovedApp(backendConfigured: configured));
  unawaited(
    BeelovedAudio.instance.initialize()
        .timeout(const Duration(seconds: 10))
        .catchError((Object error, StackTrace stack) {
      debugPrint('BEELOVED audio background setup failed: $error');
    }),
  );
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
    builder: (context, child) => Column(children: [
      Expanded(child: child ?? const SizedBox.shrink()),
      const PersistentMusicBar(),
    ]),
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
            return const CustomerDashboard();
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
  Widget build(BuildContext context) => Scaffold(
    body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(message, textAlign: TextAlign.center))),
  );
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
        final result = await auth.signUp(
          email: email.text.trim(),
          password: password.text,
          emailRedirectTo: 'com.beeloved.beeloved://login-callback/',
        );
        if (result.session == null && mounted) {
          setState(() => notice = 'Check your email to confirm your account, then sign in.');
          await showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Welcome to BEELOVED'),
              content: const Text(
                'After you complete your profile and upload a photo, our team will review it. '
                'Verification may take a few days. Please be patient. '
                'You can use limited features, including chats with existing mutual matches, while you wait.',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Got it'),
                ),
              ],
            ),
          );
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
  String? gender;
  List<XFile> selectedPhotos = [];
  bool saving = false;
  String? error;

  @override
  void dispose() { name.dispose(); bio.dispose(); city.dispose(); super.dispose(); }

  Future<void> choosePhotos() async {
    final photos = await ImagePicker().pickMultiImage(imageQuality: 85, maxWidth: 1600);
    if (photos.isNotEmpty && mounted) setState(() => selectedPhotos = photos.take(6).toList());
  }

  Future<void> chooseBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(context: context, initialDate: DateTime(now.year - 25), firstDate: DateTime(1900), lastDate: DateTime(now.year - 18, now.month, now.day));
    if (picked != null) setState(() => birthDate = picked);
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty || birthDate == null || gender == null) {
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
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('Enable location services to use nearby discovery.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        throw Exception('Location permission is required for nearby discovery. You can change it in Android Settings.');
      }
      final locationPosition = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 20)),
      );
      final client = Supabase.instance.client;
      final user = client.auth.currentUser!;
      await client.from('profiles').upsert({
        'id': user.id,
        'display_name': name.text.trim(),
        'birth_date': birthDate!.toIso8601String().split('T').first,
        'gender': gender,
        'bio': bio.text.trim(),
        'city': city.text.trim().isEmpty ? null : city.text.trim(),
        'latitude': locationPosition.latitude,
        'longitude': locationPosition.longitude,
        'onboarding_complete': false,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      final existingPhotos = await client.from('profile_photos').select('position').eq('user_id', user.id);
      if (existingPhotos.isEmpty && selectedPhotos.isEmpty) {
        throw Exception('Add at least one profile photo. New photos are reviewed before your profile appears.');
      }
      var photoPosition = existingPhotos.length;
      if (photoPosition + selectedPhotos.length > 6) throw Exception('You can have up to six profile photos.');
      for (final photo in selectedPhotos) {
        final extension = photo.name.contains('.') ? photo.name.split('.').last.toLowerCase() : 'jpg';
        final storagePath = '${user.id}/${DateTime.now().microsecondsSinceEpoch}-${photoPosition}.${extension}';
        await client.storage.from('beeloved-profile-media').upload(
          storagePath, File(photo.path),
          fileOptions: FileOptions(contentType: photo.mimeType ?? 'image/jpeg', upsert: false),
        );
        await client.from('profile_photos').insert({
          'user_id': user.id, 'storage_path': storagePath,
          'position': photoPosition, 'moderation_status': 'pending',
        });
        photoPosition++;
      }
      await client.from('profiles').update({
        'onboarding_complete': true,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', user.id);
      if (mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Photo submitted for review'),
            content: const Text(
              'IT MAY TAKE A FEW DAYS TO VERIFY YOUR PROFILE PHOTO.\n\n'
              'PLEASE BE PATIENT — THANK YOU!\n\n'
              'While we review your photo, you can use limited features and chat with existing mutual matches. '
              'New profile discovery and likes will unlock after approval.',
              style: TextStyle(fontWeight: FontWeight.w800, height: 1.4),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Continue'),
              ),
            ],
          ),
        );
        if (mounted) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const AuthGate()),
            (route) => false,
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString().replaceFirst('Exception: ', ''));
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
      const SizedBox(height: 8),
      const Text('Location is required for nearby discovery. Your precise coordinates are stored privately and are never shown to other members.', style: TextStyle(fontSize: 13)),
      const SizedBox(height: 20),
      TextField(controller: name, maxLength: 60, decoration: const InputDecoration(labelText: 'Display name')),
      const SizedBox(height: 12),
      OutlinedButton.icon(onPressed: chooseBirthDate, icon: const Icon(Icons.calendar_month), label: Text(birthDate == null ? 'Date of birth (18+)' : 'Date of birth: ${birthDate!.day}/${birthDate!.month}/${birthDate!.year}')),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: gender, decoration: const InputDecoration(labelText: 'Gender'), items: const [DropdownMenuItem(value: 'woman', child: Text('Woman')), DropdownMenuItem(value: 'man', child: Text('Man')), DropdownMenuItem(value: 'non_binary', child: Text('Non-binary')), DropdownMenuItem(value: 'prefer_not_to_say', child: Text('Prefer not to say'))], onChanged: (value) => setState(() => gender = value)),
      const SizedBox(height: 12),
      TextField(controller: city, maxLength: 80, decoration: const InputDecoration(labelText: 'City or area (optional)')),
      const SizedBox(height: 12),
      TextField(controller: bio, maxLength: 500, maxLines: 4, decoration: const InputDecoration(labelText: 'About you (optional)')),
      const SizedBox(height: 12),
      OutlinedButton.icon(onPressed: choosePhotos, icon: const Icon(Icons.add_a_photo), label: Text('Choose profile photos (${selectedPhotos.length}/6)')),
      if (selectedPhotos.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${selectedPhotos.length} photo(s) selected. Photos are reviewed before your profile is shown.', style: Theme.of(context).textTheme.bodySmall)),
      const SizedBox(height: 8),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Colors.red))),
      const SizedBox(height: 18),
      FilledButton(onPressed: saving ? null : save, child: Text(saving ? 'Saving…' : 'Save and continue')),
    ]),
  );
}

class CustomerDashboard extends StatefulWidget {
  const CustomerDashboard({super.key});
  @override
  State<CustomerDashboard> createState() => _CustomerDashboardState();
}

class _CustomerDashboardState extends State<CustomerDashboard> {
  int selected = 1;
  final pages = const [CustomerProfileScreen(), DiscoveryScreen(), MusicScreen(), MatchesScreen(), CustomerNotificationsScreen()];
  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(index: selected, children: pages),
    bottomNavigationBar: NavigationBar(
      selectedIndex: selected,
      onDestinationSelected: (index) => setState(() => selected = index),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        NavigationDestination(icon: Icon(Icons.favorite_border), selectedIcon: Icon(Icons.favorite), label: 'Discover'),
        NavigationDestination(icon: Icon(Icons.library_music_outlined), selectedIcon: Icon(Icons.library_music), label: 'Vibes'),
        NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Matches'),
        NavigationDestination(icon: Icon(Icons.notifications_none), selectedIcon: Icon(Icons.notifications), label: 'Alerts'),
      ],
    ),
  );
}

class CustomerProfileScreen extends StatefulWidget {
  const CustomerProfileScreen({super.key});
  @override
  State<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends State<CustomerProfileScreen> with WidgetsBindingObserver {
  late Future<Map<String, dynamic>?> profile;
  late Future<List<Map<String, dynamic>>> photos;
  @override
  void initState() { super.initState(); WidgetsBinding.instance.addObserver(this); refreshData(); Future<void>.microtask(updateCurrentLocation); }
  @override void dispose() { WidgetsBinding.instance.removeObserver(this); super.dispose(); }
  @override void didChangeAppLifecycleState(AppLifecycleState state) { if (state == AppLifecycleState.resumed) Future<void>.microtask(updateCurrentLocation); }
  void refreshData() { profile = loadProfile(); photos = loadPhotos(); }
  Future<void> updateCurrentLocation() async {
    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser!.id;
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return;
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 15)),
      );
      String? city;
      String? countryCode;
      try {
        final placemarks = await placemarkFromCoordinates(position.latitude, position.longitude);
        if (placemarks.isNotEmpty) {
          final place = placemarks.first;
          city = (place.locality?.trim().isNotEmpty == true ? place.locality : place.subAdministrativeArea)?.trim();
          countryCode = place.isoCountryCode?.trim();
        }
      } catch (_) {}
      final updates = <String, dynamic>{
        'latitude': position.latitude, 'longitude': position.longitude,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (city != null && city.isNotEmpty) updates['city'] = city;
      if (countryCode != null && countryCode.isNotEmpty) updates['country_code'] = countryCode;
      await client.from('profiles').update(updates).eq('id', userId);
      if (mounted) setState(refreshData);
    } catch (_) {}
  }
  Future<Map<String, dynamic>?> loadProfile() async {
    final client = Supabase.instance.client;
    return client.from('profiles').select('display_name,bio,city,birth_date,gender,is_verified,created_at,name_last_changed_at,location_updated_at').eq('id', client.auth.currentUser!.id).maybeSingle();
  }
  Future<List<Map<String, dynamic>>> loadPhotos() async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser!.id;
    final rows = await client.from('profile_photos').select('storage_path,position,moderation_status').eq('user_id', uid).order('position');
    final result = <Map<String, dynamic>>[];
    for (final row in rows) {
      String? url;
      if (row['moderation_status'] == 'approved') {
        try { url = await client.storage.from('beeloved-profile-media').createSignedUrl(row['storage_path'] as String, 300); } catch (_) {}
      }
      result.add({...Map<String, dynamic>.from(row), 'photo_url': url});
    }
    return result;
  }
  int? ageFrom(dynamic value) {
    if (value == null) return null;
    final d = DateTime.tryParse(value.toString());
    if (d == null) return null;
    final now = DateTime.now();
    return now.year - d.year - ((now.month < d.month || (now.month == d.month && now.day < d.day)) ? 1 : 0);
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My profile'), actions: [IconButton(tooltip: 'Sign out', onPressed: () => Supabase.instance.client.auth.signOut(), icon: const Icon(Icons.logout))]),
    body: FutureBuilder<Map<String, dynamic>?>(future: profile, builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError || snapshot.data == null) return const Center(child: Text('Your profile could not be loaded.'));
      final p = snapshot.data!;
      final name = (p['display_name'] ?? 'BEELOVED member').toString();
      final age = ageFrom(p['birth_date']);
      return ListView(padding: const EdgeInsets.all(20), children: [
        Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF8B315B), Color(0xFFC77991)]), borderRadius: BorderRadius.circular(24)), child: Column(children: [
          FutureBuilder<List<Map<String, dynamic>>>(future: photos, builder: (context, photoSnapshot) {
            final approved = photoSnapshot.data?.where((photo) => photo['moderation_status'] == 'approved' && photo['photo_url'] != null).toList() ?? [];
            if (approved.isEmpty) return const CircleAvatar(radius: 42, backgroundColor: Colors.white24, child: Icon(Icons.person, size: 48, color: Colors.white));
            return SizedBox(height: 112, child: ListView(scrollDirection: Axis.horizontal, shrinkWrap: true, children: approved.map((photo) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.network(photo['photo_url'] as String, width: 92, height: 112, fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox(width: 92, child: Icon(Icons.broken_image, color: Colors.white)))),
            )).toList()));
          }),
          const SizedBox(height: 14),
          Text(age == null ? name : '$name, $age', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
          if ((p['city'] ?? '').toString().isNotEmpty) Text(p['city'].toString(), style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.verified_user_outlined, color: Colors.white, size: 17), const SizedBox(width: 6), Text(p['is_verified'] == true ? 'Verified member' : 'Photo review status managed by BEELOVED', style: const TextStyle(color: Colors.white, fontSize: 12))]),
        ])),
        const SizedBox(height: 16),
        Card(child: ListTile(
          leading: const Icon(Icons.edit_outlined), title: const Text('Edit profile'),
          subtitle: const Text('Update your bio and change your name when eligible. Gender is fixed after registration.'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => EditMemberProfileScreen(profile: p)));
            if (mounted) setState(refreshData);
          },
        )),
        FutureBuilder<List<Map<String, dynamic>>>(future: photos, builder: (context, photoSnapshot) {
          final rows = photoSnapshot.data ?? [];
          final pending = rows.where((photo) => photo['moderation_status'] == 'pending').length;
          final rejected = rows.where((photo) => photo['moderation_status'] == 'rejected').length;
          return Card(child: ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Profile photos'),
            subtitle: Text('${rows.where((photo) => photo['moderation_status'] == 'approved').length} approved · $pending pending · $rejected rejected')));
        }),
        Text('About me', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Text((p['bio'] ?? '').toString().isEmpty ? 'Add a little about yourself to help others get to know you.' : p['bio'].toString()))),
        Card(child: ListTile(leading: const Icon(Icons.person_outline), title: const Text('Gender'), subtitle: Text((p['gender'] ?? 'Not provided').toString().replaceAll('_', ' ')))),
        Card(child: ListTile(
          leading: const Icon(Icons.workspace_premium, color: Color(0xFF8B315B)),
          title: const Text('Membership plans'),
          subtitle: const Text('Compare Free, Plus and Premium'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MembershipPlansScreen())),
        )),
        Card(child: const ListTile(leading: Icon(Icons.location_on_outlined), title: Text('Location privacy'), subtitle: Text('Your precise location is private and is not shown to other members.'))),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: () => setState(refreshData), icon: const Icon(Icons.refresh), label: const Text('Refresh profile')),
      ]);
    }),
  );
}


class MembershipPlansScreen extends StatelessWidget {
  const MembershipPlansScreen({super.key});

  Widget planCard(BuildContext context, {required String name, required String price, required String period, required List<String> features, required bool highlighted, required String action, required bool enabled}) {
    final accent = highlighted ? const Color(0xFF8B315B) : Theme.of(context).colorScheme.primary;
    return Card(
      elevation: highlighted ? 4 : 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: highlighted ? accent : Colors.black12, width: highlighted ? 2 : 1)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (highlighted) const Chip(label: Text('POPULAR CHOICE')),
          Text(name, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: accent)),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(price, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(width: 6), Padding(padding: const EdgeInsets.only(bottom: 5), child: Text(period)),
          ]),
          const Divider(height: 26),
          ...features.map((feature) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.check_circle, color: Color(0xFF39845A), size: 19), const SizedBox(width: 9), Expanded(child: Text(feature)),
          ]))),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: OutlinedButton(
            onPressed: enabled ? () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Free plan selected. Paid upgrades are not activated yet.'))) : null,
            child: Text(action),
          )),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Choose your BEELOVED plan')),
    body: ListView(padding: const EdgeInsets.all(18), children: [
      const Text('Find the experience that feels right for you.', style: TextStyle(fontSize: 16)),
      const SizedBox(height: 16),
      planCard(context, name: 'Free', price: '₹0', period: 'forever',
        features: const ['Create your profile with up to 4 photos', 'Up to 10 likes per day', 'Basic discovery and compatibility', 'Unlimited messaging after a mutual match', 'Safety, blocking, reporting and privacy tools always free'],
        highlighted: false, action: 'Continue with Free', enabled: true),
      const SizedBox(height: 14),
      planCard(context, name: 'Plus', price: '₹199', period: '/ month',
        features: const ['Up to 50 likes per day', 'See who liked you', 'Advanced discovery filters', '5 boosts per month', 'Undo skipped profiles', 'More profile photos'],
        highlighted: true, action: 'Paid upgrade not available yet', enabled: false),
      const SizedBox(height: 14),
      planCard(context, name: 'Premium', price: '₹399', period: '/ month',
        features: const ['Everything in Plus', 'Unlimited likes with anti-spam limits', '10 boosts per month', 'Priority discovery', 'Incognito mode', 'Travel mode and advanced insights'],
        highlighted: false, action: 'Paid upgrade not available yet', enabled: false),
      const SizedBox(height: 12),
      const Text('Prices shown are proposed plan prices. Paid subscriptions and payment processing are not enabled yet. No payment will be taken from this screen.', style: TextStyle(fontSize: 12, color: Colors.black54)),
    ]),
  );
}

class CustomerNotificationsScreen extends StatefulWidget {
  const CustomerNotificationsScreen({super.key});
  @override
  State<CustomerNotificationsScreen> createState() => _CustomerNotificationsScreenState();
}
class _CustomerNotificationsScreenState extends State<CustomerNotificationsScreen> {
  late Future<List<Map<String, dynamic>>> notifications;
  @override void initState() { super.initState(); load(); }
  void load() { notifications = Supabase.instance.client.from('member_notifications').select('id,title,body,created_at,read_at').eq('user_id', Supabase.instance.client.auth.currentUser!.id).order('created_at', ascending: false).limit(100); }
  Future<void> markRead(Map<String, dynamic> item) async {
    if (item['read_at'] != null) return;
    await Supabase.instance.client.from('member_notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', item['id']);
    if (mounted) setState(load);
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifications'), actions: [IconButton(onPressed: () => setState(load), icon: const Icon(Icons.refresh))]),
    body: FutureBuilder<List<Map<String, dynamic>>>(future: notifications, builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return const Center(child: Text('Could not load notifications. Please refresh.'));
      final items = snapshot.data ?? [];
      if (items.isEmpty) return const Center(child: Padding(padding: EdgeInsets.all(28), child: Text('You’re all caught up. Important messages from BEELOVED will appear here.', textAlign: TextAlign.center)));
      return ListView.builder(itemCount: items.length, itemBuilder: (context, index) {
        final item = items[index]; final read = item['read_at'] != null;
        return Card(margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), child: ListTile(
          leading: Icon(read ? Icons.notifications_none : Icons.notifications_active, color: const Color(0xFF8B315B)),
          title: Text(item['title'].toString(), style: TextStyle(fontWeight: read ? FontWeight.w500 : FontWeight.w800)),
          subtitle: Text('${item['body']}\n${DateTime.parse(item['created_at'].toString()).toLocal()}'),
          isThreeLine: true, onTap: () => markRead(item), trailing: read ? null : const Icon(Icons.circle, size: 9, color: Color(0xFF8B315B)),
        ));
      });
    }),
  );
}

class EditMemberProfileScreen extends StatefulWidget {
  const EditMemberProfileScreen({super.key, required this.profile});
  final Map<String, dynamic> profile;
  @override State<EditMemberProfileScreen> createState() => _EditMemberProfileScreenState();
}
class _EditMemberProfileScreenState extends State<EditMemberProfileScreen> {
  late final TextEditingController name; late final TextEditingController bio;
  bool saving = false; String? error;
  @override void initState() { super.initState(); name = TextEditingController(text: (widget.profile['display_name'] ?? '').toString()); bio = TextEditingController(text: (widget.profile['bio'] ?? '').toString()); }
  @override void dispose() { name.dispose(); bio.dispose(); super.dispose(); }
  DateTime? get nameChangeDate { final raw = widget.profile['name_last_changed_at'] ?? widget.profile['created_at']; return raw == null ? null : DateTime.tryParse(raw.toString())?.toLocal().add(const Duration(days: 45)); }
  bool get canChangeName => nameChangeDate == null || !DateTime.now().isBefore(nameChangeDate!);
  Future<void> save() async {
    setState(() { saving = true; error = null; });
    try {
      final updates = <String, dynamic>{'bio': bio.text.trim(), 'updated_at': DateTime.now().toUtc().toIso8601String()};
      if (canChangeName) { if (name.text.trim().isEmpty) throw Exception('Name cannot be empty.'); updates['display_name'] = name.text.trim(); }
      await Supabase.instance.client.from('profiles').update(updates).eq('id', Supabase.instance.client.auth.currentUser!.id);
      if (mounted) Navigator.pop(context);
    } catch (e) { if (mounted) setState(() => error = e.toString().replaceFirst('Exception: ', '')); }
    finally { if (mounted) setState(() => saving = false); }
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Edit profile')),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      TextField(controller: name, maxLength: 60, enabled: canChangeName, decoration: const InputDecoration(labelText: 'Display name')),
      const SizedBox(height: 8),
      Text(canChangeName ? 'You can change your name now. After saving, it will be locked for 45 days.' : 'Name locked until ${nameChangeDate!.day}/${nameChangeDate!.month}/${nameChangeDate!.year}. You can change it after 45 days.', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 16),
      const ListTile(leading: Icon(Icons.lock_outline), title: Text('Gender'), subtitle: Text('Gender is fixed after registration and cannot be changed.')),
      const ListTile(leading: Icon(Icons.my_location), title: Text('Location'), subtitle: Text('Location is refreshed automatically from your phone GPS. It cannot be edited manually.')),
      const SizedBox(height: 12),
      TextField(controller: bio, maxLength: 500, maxLines: 4, decoration: const InputDecoration(labelText: 'About you')),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Colors.red))),
      const SizedBox(height: 18), FilledButton(onPressed: saving ? null : save, child: Text(saving ? 'Saving…' : 'Save changes')),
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
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser!.id;
      final ownPhotos = await client.from('profile_photos').select('moderation_status').eq('user_id', userId);
      final approved = ownPhotos.any((photo) => photo['moderation_status'] == 'approved');
      if (!approved) {
        final pending = ownPhotos.any((photo) => photo['moderation_status'] == 'pending');
        people = [];
        error = pending
          ? 'Your profile photo is being reviewed. Discovery will unlock after approval.'
          : 'Your profile needs an approved photo before discovery can begin. Contact support if your photo was rejected.';
        return;
      }
      final rows = await client.rpc('discover_profiles', params: {'result_limit': 20, 'max_distance_km': 100});
      final rawPeople = (rows as List).cast<Map<String, dynamic>>();
      people = await Future.wait(rawPeople.map((person) async {
        final path = person['photo_path'];
        if (path == null) return person;
        try {
          final response = await client.functions.invoke('profile-photo-url', body: {'targetUserId': person['id']});
          final data = response.data;
          if (data is Map && data['signedUrl'] is String) return {...person, 'photo_url': data['signedUrl']};
        } catch (_) {}
        return person;
      }));
    } catch (_) {
      error = 'Discovery is not available yet. Check that the latest BEELOVED database migrations are applied.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> moderateProfile(Map<String, dynamic> person, String action) async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser!.id;
    try {
      if (action == 'block') {
        await client.from('blocks').insert({'blocker_id': uid, 'blocked_id': person['id']});
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This profile has been blocked.')));
      } else {
        final details = await showDialog<String>(context: context, builder: (dialogContext) {
          final controller = TextEditingController();
          return AlertDialog(
            title: const Text('Report profile'),
            content: TextField(controller: controller, maxLines: 3, maxLength: 2000, decoration: const InputDecoration(hintText: 'Tell us what happened')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('Submit report')),
            ],
          );
        });
        if (details == null || details.length < 3) return;
        await client.from('reports').insert({
          'reporter_id': uid, 'reported_user_id': person['id'],
          'reason': 'Member safety report', 'details': details, 'status': 'open',
        });
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report submitted. Thank you.')));
      }
      await load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not complete this safety action. Please try again.')));
    }
  }

  Future<void> addReplacementPhoto() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 1600);
    if (picked == null || !mounted) return;
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser!.id;
      final rejected = await client.from('profile_photos').select('id,storage_path,position')
        .eq('user_id', uid).eq('moderation_status', 'rejected');
      for (final photo in rejected) {
        await client.storage.from('beeloved-profile-media').remove([photo['storage_path'] as String]);
        await client.from('profile_photos').delete().eq('id', photo['id']);
      }
      final remaining = await client.from('profile_photos').select('position').eq('user_id', uid);
      final used = remaining.map<int>((row) => row['position'] as int).toSet();
      final available = List<int>.generate(6, (index) => index).firstWhere(
        (index) => !used.contains(index), orElse: () => -1,
      );
      if (available < 0) throw Exception('All six photo slots are in use. Wait for review or contact support.');
      final extension = picked.name.contains('.') ? picked.name.split('.').last.toLowerCase() : 'jpg';
      final storagePath = '${uid}/${DateTime.now().microsecondsSinceEpoch}-${available}.${extension}';
      await client.storage.from('beeloved-profile-media').upload(
        storagePath, File(picked.path),
        fileOptions: FileOptions(contentType: picked.mimeType ?? 'image/jpeg', upsert: false),
      );
      await client.from('profile_photos').insert({
        'user_id': uid, 'storage_path': storagePath,
        'position': available, 'moderation_status': 'pending',
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Replacement photo submitted for review.')));
      await load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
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
      IconButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MatchesScreen())), icon: const Icon(Icons.chat_bubble_outline)),
      IconButton(onPressed: load, icon: const Icon(Icons.refresh)),
      IconButton(onPressed: () => Supabase.instance.client.auth.signOut(), icon: const Icon(Icons.logout)),
    ]),
    body: loading ? const Center(child: CircularProgressIndicator()) : error != null
      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(
          mainAxisSize: MainAxisSize.min, children: [
            if (error!.contains('being reviewed')) ...[
              const Icon(Icons.hourglass_top_rounded, size: 48, color: Color(0xFF9D426C)),
              const SizedBox(height: 16),
              const Text(
                'YOUR PROFILE PHOTO IS UNDER REVIEW',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 10),
              const Text(
                'IT MAY TAKE A FEW DAYS TO VERIFY YOUR PROFILE PHOTO. PLEASE BE PATIENT. '
                'Thank you for understanding!',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w700, height: 1.4),
              ),
              const SizedBox(height: 12),
              const Text(
                'LIMITED ACCESS IS AVAILABLE WHILE YOU WAIT. You can view your existing mutual matches and continue those chats. '
                'New discovery and likes will unlock after your photo is approved.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const MatchesScreen()),
                ),
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Open matches & chats'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: load,
                icon: const Icon(Icons.refresh),
                label: const Text('Check review status'),
              ),
            ] else ...[
              Text(error!, textAlign: TextAlign.center),
              if (error!.contains('rejected')) ...[
                const SizedBox(height: 16),
                FilledButton.icon(onPressed: addReplacementPhoto, icon: const Icon(Icons.add_a_photo), label: const Text('Submit a new photo')),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const MatchesScreen()),
                ),
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Open matches & chats'),
              ),
            ],
          ],
        )))
      : people.isEmpty ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No profiles to show yet. Check back later.', textAlign: TextAlign.center)))
      : ListView.builder(
        padding: const EdgeInsets.all(18),
        itemCount: people.length,
        itemBuilder: (context, index) {
          final p = people[index];
          final age = p['age'] as int;
          return Card(
            clipBehavior: Clip.antiAlias,
            margin: const EdgeInsets.only(bottom: 16),
            child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (p['photo_url'] is String) ...[
                ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.network(p['photo_url'] as String, width: double.infinity, height: 260, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(height: 120, alignment: Alignment.center, color: const Color(0xFFF4E2EA), child: const Icon(Icons.person, size: 48)))),
                const SizedBox(height: 14),
              ],
              Row(children: [
                CircleAvatar(
                  radius: 28,
                  backgroundImage: p['photo_url'] is String ? NetworkImage(p['photo_url'] as String) : null,
                  child: p['photo_url'] is String ? null : const Icon(Icons.person, size: 30),
                ),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${p['display_name']}, $age', style: Theme.of(context).textTheme.titleLarge),
                  if ((p['city'] ?? '').toString().isNotEmpty) Text(p['city'].toString()),
                  if (p['distance_km'] != null) Text('About ${p['distance_km']} km away', style: Theme.of(context).textTheme.bodySmall),
                ])),
                if (p['is_verified'] == true) const Icon(Icons.verified, color: Colors.blue),
              ]),
              if ((p['bio'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Text(p['bio'].toString())),
              Align(alignment: Alignment.centerRight, child: PopupMenuButton<String>(
                tooltip: 'Safety options',
                onSelected: (value) => moderateProfile(p, value),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'block', child: Text('Block this profile')),
                  PopupMenuItem(value: 'report', child: Text('Report this profile')),
                ],
              )),
              const SizedBox(height: 16),
              SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: () => like(p), icon: const Icon(Icons.favorite), label: const Text('Like'))),
            ])),
          );
        },
      ),
  );
}


class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});
  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  List<Map<String, dynamic>> matches = [];
  bool loading = true;
  @override
  void initState() { super.initState(); load(); }
  Future<void> load() async {
    setState(() => loading = true);
    try {
      final result = await Supabase.instance.client.rpc('my_matches');
      matches = (result as List).cast<Map<String, dynamic>>();
    } catch (_) {
      matches = [];
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Your matches'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
    body: loading ? const Center(child: CircularProgressIndicator())
      : matches.isEmpty ? const Center(child: Text('Your mutual matches will appear here.'))
      : ListView.builder(
        itemCount: matches.length,
        itemBuilder: (context, index) {
          final match = matches[index];
          final name = (match['display_name'] ?? 'BEELOVED member').toString();
          return ListTile(
            leading: CircleAvatar(child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'B')),
            title: Text(name),
            subtitle: Text((match['city'] ?? 'Matched with you').toString()),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MessagesScreen(
              conversationId: match['conversation_id'].toString(), otherName: name,
            ))),
          );
        },
      ),
  );
}

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key, required this.conversationId, required this.otherName});
  final String conversationId;
  final String otherName;
  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  final composer = TextEditingController();
  List<Map<String, dynamic>> messages = [];
  bool loading = true;
  bool sending = false;
  String? error;
  @override
  void initState() { super.initState(); load(); }
  @override
  void dispose() { composer.dispose(); super.dispose(); }
  Future<void> load() async {
    try {
      final result = await Supabase.instance.client.from('messages')
        .select('id,sender_id,body,created_at')
        .eq('conversation_id', widget.conversationId)
        .order('created_at');
      messages = (result as List).cast<Map<String, dynamic>>();
      error = null;
    } catch (_) { error = 'Messages could not be loaded. This conversation may be unavailable.'; }
    finally { if (mounted) setState(() => loading = false); }
  }
  Future<void> send() async {
    final body = composer.text.trim();
    if (body.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await Supabase.instance.client.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': Supabase.instance.client.auth.currentUser!.id,
        'body': body,
      });
      composer.clear();
      await load();
    } catch (_) {
      if (mounted) setState(() => error = 'Message could not be sent. Check whether either member has blocked the other.');
    } finally { if (mounted) setState(() => sending = false); }
  }
  @override
  Widget build(BuildContext context) {
    final myId = Supabase.instance.client.auth.currentUser?.id;
    return Scaffold(
      appBar: AppBar(title: Text(widget.otherName), actions: [
        IconButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ConversationMusicSharesScreen(conversationId: widget.conversationId))), icon: const Icon(Icons.library_music_outlined), tooltip: 'Shared music'),
        IconButton(onPressed: load, icon: const Icon(Icons.refresh)),
      ]),
      body: Column(children: [
        Expanded(child: loading ? const Center(child: CircularProgressIndicator())
          : error != null && messages.isEmpty ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(error!, textAlign: TextAlign.center)))
          : ListView.builder(
            padding: const EdgeInsets.all(16), itemCount: messages.length,
            itemBuilder: (context, index) {
              final message = messages[index];
              final mine = message['sender_id'] == myId;
              return Align(
                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 300),
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: mine ? const Color(0xFFF1DCE6) : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(message['body'].toString()),
                ),
              );
            },
          )),
        if (error != null && messages.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(error!, style: const TextStyle(color: Colors.red))),
        SafeArea(child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Row(children: [
            Expanded(child: TextField(controller: composer, minLines: 1, maxLines: 4, maxLength: 4000, decoration: const InputDecoration(hintText: 'Write a respectful message', counterText: ''))),
            const SizedBox(width: 8),
            IconButton.filled(onPressed: sending ? null : send, icon: const Icon(Icons.send)),
          ]),
        )),
      ]),
    );
  }
}

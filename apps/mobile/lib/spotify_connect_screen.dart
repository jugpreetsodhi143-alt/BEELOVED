import 'dart:convert';
import 'dart:math';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

const spotifyClientId = String.fromEnvironment('SPOTIFY_CLIENT_ID');
const spotifyCallbackScheme = 'com.beeloved.beeloved';
const spotifyRedirectUri = 'https://beeloved-hwi7.vercel.app/spotify/callback';

class SpotifyConnectScreen extends StatefulWidget {
  const SpotifyConnectScreen({super.key});
  @override
  State<SpotifyConnectScreen> createState() => _SpotifyConnectScreenState();
}

class _SpotifyConnectScreenState extends State<SpotifyConnectScreen> {
  static const _storage = FlutterSecureStorage();
  Map<String, dynamic>? connection;
  bool loading = true;
  bool busy = false;
  bool hasLocalToken = false;
  List<Map<String, dynamic>> topItems = [];
  String? error;

  String get _userId => Supabase.instance.client.auth.currentUser!.id;
  String get _keyPrefix => 'spotify.${_userId}.';

  @override
  void initState() { super.initState(); _loadConnection(); }

  Future<void> _loadConnection() async {
    setState(() { loading = true; error = null; });
    try {
      connection = await Supabase.instance.client
          .from('spotify_connections')
          .select('spotify_account_id,display_name,profile_url,avatar_url,connected_at')
          .eq('user_id', _userId)
          .maybeSingle();
      hasLocalToken = await _storage.read(key: '${_keyPrefix}refresh_token') != null;
      if (connection != null) {
        final rows = await Supabase.instance.client.from('spotify_top_items')
            .select('item_type,name,artist_names,spotify_url,image_url,position')
            .eq('user_id', _userId).order('position');
        topItems = (rows as List).cast<Map<String, dynamic>>();
      } else {
        topItems = [];
      }
    } catch (_) {
      error = 'Spotify connection is not ready. Apply the Spotify database migration and try again.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String _randomValue(int length) {
    final random = Random.secure();
    return base64Url.encode(List<int>.generate(length, (_) => random.nextInt(256))).replaceAll('=', '');
  }

  Future<Map<String, dynamic>> _postForm(String url, Map<String, String> fields) async {
    final client = HttpClient();
    try {
      final request = await client.postUrl(Uri.parse(url));
      request.headers.contentType = ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
      request.write(Uri(queryParameters: fields).query);
      final response = await request.close();
      final body = await utf8.decoder.bind(response).join();
      final decoded = jsonDecode(body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Spotify token request failed (${response.statusCode}).');
      }
      return Map<String, dynamic>.from(decoded as Map);
    } finally { client.close(force: true); }
  }

  Future<Map<String, dynamic>> _getSpotifyProfile(String accessToken) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.https('api.spotify.com', '/v1/me'));
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      final response = await request.close();
      final body = await utf8.decoder.bind(response).join();
      final decoded = jsonDecode(body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Spotify profile request failed (${response.statusCode}).');
      }
      return Map<String, dynamic>.from(decoded as Map);
    } finally { client.close(force: true); }
  }

  Future<void> _saveTokens(Map<String, dynamic> tokens) async {
    final accessToken = tokens['access_token']?.toString();
    final refreshToken = tokens['refresh_token']?.toString();
    final expiresIn = int.tryParse(tokens['expires_in']?.toString() ?? '');
    if (accessToken == null || refreshToken == null || expiresIn == null) {
      throw Exception('Spotify did not return the required secure tokens.');
    }
    await _storage.write(key: '${_keyPrefix}access_token', value: accessToken);
    await _storage.write(key: '${_keyPrefix}refresh_token', value: refreshToken);
    await _storage.write(
      key: '${_keyPrefix}expires_at',
      value: DateTime.now().add(Duration(seconds: expiresIn)).millisecondsSinceEpoch.toString(),
    );
  }

  Future<String> _validAccessToken() async {
    var accessToken = await _storage.read(key: '${_keyPrefix}access_token');
    final refreshToken = await _storage.read(key: '${_keyPrefix}refresh_token');
    final expiresAt = int.tryParse(await _storage.read(key: '${_keyPrefix}expires_at') ?? '');
    if (accessToken == null || refreshToken == null) {
      throw Exception('Reconnect your Spotify account to continue.');
    }
    if (expiresAt == null || expiresAt < DateTime.now().add(const Duration(minutes: 2)).millisecondsSinceEpoch) {
      final refreshed = await _postForm('https://accounts.spotify.com/api/token', {
        'grant_type': 'refresh_token',
        'refresh_token': refreshToken,
        'client_id': spotifyClientId,
      });
      final newAccessToken = refreshed['access_token']?.toString();
      final expiresIn = int.tryParse(refreshed['expires_in']?.toString() ?? '');
      if (newAccessToken == null || expiresIn == null) {
        throw Exception('Spotify token refresh failed. Please reconnect.');
      }
      accessToken = newAccessToken;
      await _storage.write(key: '${_keyPrefix}access_token', value: accessToken);
      await _storage.write(
        key: '${_keyPrefix}expires_at',
        value: DateTime.now().add(Duration(seconds: expiresIn)).millisecondsSinceEpoch.toString(),
      );
      final rotatedRefresh = refreshed['refresh_token']?.toString();
      if (rotatedRefresh != null && rotatedRefresh.isNotEmpty) {
        await _storage.write(key: '${_keyPrefix}refresh_token', value: rotatedRefresh);
      }
    }
    return accessToken;
  }

  Future<void> _syncTopItems(String accessToken) async {
    try {
      final tracks = await _getSpotifyCollection(accessToken, 'tracks');
      final artists = await _getSpotifyCollection(accessToken, 'artists');
      final rows = <Map<String, dynamic>>[];
      for (var i = 0; i < tracks.length; i++) {
        final item = tracks[i];
        final artistsList = item['artists'] is List ? item['artists'] as List : [];
        final album = item['album'] is Map ? Map<String, dynamic>.from(item['album'] as Map) : <String, dynamic>{};
        final images = album['images'] is List ? album['images'] as List : [];
        final urls = item['external_urls'] is Map ? Map<String, dynamic>.from(item['external_urls'] as Map) : <String, dynamic>{};
        rows.add({
          'user_id': _userId, 'item_type': 'track', 'spotify_item_id': item['id'].toString(),
          'name': (item['name'] ?? '').toString(),
          'artist_names': artistsList.map((a) => (a as Map)['name'].toString()).join(', '),
          'spotify_url': urls['spotify']?.toString(),
          'image_url': images.isEmpty ? null : (images.first as Map)['url']?.toString(),
          'position': i, 'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
      for (var i = 0; i < artists.length; i++) {
        final item = artists[i];
        final images = item['images'] is List ? item['images'] as List : [];
        final urls = item['external_urls'] is Map ? Map<String, dynamic>.from(item['external_urls'] as Map) : <String, dynamic>{};
        rows.add({
          'user_id': _userId, 'item_type': 'artist', 'spotify_item_id': item['id'].toString(),
          'name': (item['name'] ?? '').toString(), 'artist_names': '',
          'spotify_url': urls['spotify']?.toString(),
          'image_url': images.isEmpty ? null : (images.first as Map)['url']?.toString(),
          'position': i, 'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
      final table = Supabase.instance.client.from('spotify_top_items');
      await table.delete().eq('user_id', _userId);
      if (rows.isNotEmpty) await table.insert(rows);
    } catch (_) {
      // A missing listening history or temporary Spotify API error must not
      // prevent a member from linking their Spotify profile.
    }
  }

  Future<List<Map<String, dynamic>>> _getSpotifyCollection(String accessToken, String kind) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.https('api.spotify.com', '/v1/me/top/$kind', {
        'limit': '5', 'time_range': 'medium_term',
      }));
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      final response = await request.close();
      final body = await utf8.decoder.bind(response).join();
      final decoded = jsonDecode(body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Spotify top $kind request failed (${response.statusCode}).');
      }
      final items = (decoded as Map)['items'];
      return items is List ? items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList() : [];
    } finally { client.close(force: true); }
  }

  Future<void> _refreshSpotifyProfile() async {
    setState(() { busy = true; error = null; });
    try {
      final profile = await _getSpotifyProfile(await _validAccessToken());
      final externalUrls = profile['external_urls'] is Map
          ? Map<String, dynamic>.from(profile['external_urls'] as Map)
          : <String, dynamic>{};
      final images = profile['images'] is List
          ? (profile['images'] as List).whereType<Map>().toList()
          : <Map>[];
      await Supabase.instance.client.from('spotify_connections').upsert({
        'user_id': _userId,
        'spotify_account_id': (profile['account_id'] ?? profile['id']).toString(),
        'display_name': (profile['display_name'] ?? '').toString(),
        'profile_url': externalUrls['spotify']?.toString(),
        'avatar_url': images.isEmpty ? null : images.first['url']?.toString(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      await _syncTopItems(await _validAccessToken());
      await _loadConnection();
    } catch (e) {
      if (mounted) setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _connect() async {
    if (spotifyClientId.isEmpty) {
      setState(() => error = 'Spotify is not configured yet. Add SPOTIFY_CLIENT_ID to the Android build settings.');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      final verifier = _randomValue(64);
      final challenge = base64Url.encode(sha256.convert(utf8.encode(verifier)).bytes).replaceAll('=', '');
      final state = _randomValue(32);
      final authorizeUri = Uri.https('accounts.spotify.com', '/authorize', {
        'client_id': spotifyClientId,
        'response_type': 'code',
        'redirect_uri': spotifyRedirectUri,
        'state': state,
        'code_challenge_method': 'S256',
        'code_challenge': challenge,
        'scope': 'user-top-read',
      });
      final callback = await FlutterWebAuth2.authenticate(
        url: authorizeUri.toString(),
        callbackUrlScheme: spotifyCallbackScheme,
      );
      final callbackUri = Uri.parse(callback);
      if (callbackUri.queryParameters['state'] != state) {
        throw Exception('Spotify sign-in could not be verified. Please try again.');
      }
      final oauthError = callbackUri.queryParameters['error'];
      if (oauthError != null) {
        throw Exception(oauthError == 'access_denied' ? 'You cancelled Spotify authorization.' : 'Spotify authorization failed. Please try again.');
      }
      final code = callbackUri.queryParameters['code'];
      if (code == null || code.isEmpty) throw Exception('Spotify did not return an authorization code.');
      final tokens = await _postForm('https://accounts.spotify.com/api/token', {
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': spotifyRedirectUri,
        'client_id': spotifyClientId,
        'code_verifier': verifier,
      });
      await _saveTokens(tokens);
      final profile = await _getSpotifyProfile(tokens['access_token'].toString());
      await _syncTopItems(tokens['access_token'].toString());
      final accountId = (profile['account_id'] ?? profile['id'])?.toString();
      if (accountId == null || accountId.isEmpty) throw Exception('Spotify did not return a profile identifier.');
      final externalUrls = profile['external_urls'] is Map
          ? Map<String, dynamic>.from(profile['external_urls'] as Map)
          : <String, dynamic>{};
      final images = profile['images'] is List ? (profile['images'] as List).whereType<Map>().toList() : <Map>[];
      await Supabase.instance.client.from('spotify_connections').upsert({
        'user_id': _userId,
        'spotify_account_id': accountId,
        'display_name': (profile['display_name'] ?? '').toString(),
        'profile_url': externalUrls['spotify']?.toString(),
        'avatar_url': images.isEmpty ? null : images.first['url']?.toString(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      await _loadConnection();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your Spotify account is connected.')));
    } catch (e) {
      if (mounted) setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> _disconnect() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Disconnect Spotify?'),
        content: const Text('BEELOVED will remove the saved Spotify profile link and the tokens stored on this device. Your Spotify account itself will not be deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Disconnect')),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() { busy = true; error = null; });
    try {
      await _storage.delete(key: '${_keyPrefix}access_token');
      await _storage.delete(key: '${_keyPrefix}refresh_token');
      await _storage.delete(key: '${_keyPrefix}expires_at');
      await Supabase.instance.client.from('spotify_connections').delete().eq('user_id', _userId);
      await _loadConnection();
    } catch (_) {
      if (mounted) setState(() => error = 'Could not fully disconnect Spotify. Please try again.');
    } finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> _openSpotifyProfile() async {
    final raw = connection?['profile_url']?.toString();
    final uri = raw == null ? null : Uri.tryParse(raw);
    if (uri != null && uri.scheme == 'https' && uri.host == 'open.spotify.com') {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final connected = connection != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Connect Spotify'), actions: [
        IconButton(tooltip: 'Refresh', onPressed: loading || busy ? null : _loadConnection, icon: const Icon(Icons.refresh)),
      ]),
      body: loading ? const Center(child: CircularProgressIndicator()) : ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(color: const Color(0xFFE5F7EC), borderRadius: BorderRadius.circular(22)),
            child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.music_note, color: Color(0xFF1DB954), size: 42),
              SizedBox(height: 12),
              Text('Your Spotify. Your sound.', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              Text('Link your Spotify account and show your top artists and tracks on BEELOVED.'),
            ]),
          ),
          const SizedBox(height: 18),
          if (connected)
            Card(child: ListTile(
              leading: CircleAvatar(
                backgroundImage: (connection!['avatar_url'] ?? '').toString().isNotEmpty ? NetworkImage(connection!['avatar_url'].toString()) : null,
                child: (connection!['avatar_url'] ?? '').toString().isEmpty ? const Icon(Icons.person) : null,
              ),
              title: Text((connection!['display_name'] ?? 'Spotify member').toString()),
              subtitle: const Text('Spotify account connected'),
              trailing: const Icon(Icons.verified, color: Color(0xFF1DB954)),
              onTap: _openSpotifyProfile,
            ))
          else
            const Card(child: ListTile(
              leading: Icon(Icons.link, color: Color(0xFF1DB954)),
              title: Text('No Spotify account connected'),
              subtitle: Text('Connect securely using Spotify sign-in.'),
            )),
          if (connected && !hasLocalToken)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Your Spotify profile is linked, but this device needs you to reconnect to refresh its secure sign-in.', style: TextStyle(color: Colors.orange)),
            ),
          if (topItems.isNotEmpty) ...[
            const SizedBox(height: 22),
            Text('Your top tracks', style: Theme.of(context).textTheme.titleLarge),
            ...topItems.where((item) => item['item_type'] == 'track').map((item) => Card(child: ListTile(
              leading: item['image_url'] == null ? const CircleAvatar(child: Icon(Icons.music_note)) : CircleAvatar(backgroundImage: NetworkImage(item['image_url'].toString())),
              title: Text(item['name'].toString()),
              subtitle: Text(item['artist_names'].toString()),
              onTap: () {
                final raw = item['spotify_url']?.toString();
                final uri = raw == null ? null : Uri.tryParse(raw);
                if (uri != null && uri.scheme == 'https' && uri.host == 'open.spotify.com') {
                  launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
            ))),
            const SizedBox(height: 14),
            Text('Your top artists', style: Theme.of(context).textTheme.titleLarge),
            ...topItems.where((item) => item['item_type'] == 'artist').map((item) => Card(child: ListTile(
              leading: item['image_url'] == null ? const CircleAvatar(child: Icon(Icons.person)) : CircleAvatar(backgroundImage: NetworkImage(item['image_url'].toString())),
              title: Text(item['name'].toString()),
              subtitle: const Text('Top artist'),
              onTap: () {
                final raw = item['spotify_url']?.toString();
                final uri = raw == null ? null : Uri.tryParse(raw);
                if (uri != null && uri.scheme == 'https' && uri.host == 'open.spotify.com') {
                  launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
            ))),
          ],
          if (error != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(error!, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: busy ? null : _connect,
            icon: const Icon(Icons.link),
            label: Text(busy ? 'Please wait…' : connected ? 'Reconnect Spotify' : 'Connect Spotify'),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1DB954), foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 15)),
          ),
          if (connected) ...[
            if (hasLocalToken) OutlinedButton.icon(onPressed: busy ? null : _refreshSpotifyProfile, icon: const Icon(Icons.sync), label: const Text('Refresh Spotify profile')),
            const SizedBox(height: 10),
            OutlinedButton.icon(onPressed: busy ? null : _disconnect, icon: const Icon(Icons.link_off), label: const Text('Disconnect Spotify')),
          ],
          const SizedBox(height: 22),
          const Text('Privacy and permissions', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          const SizedBox(height: 8),
          const Text('BEELOVED requests permission to read your public Spotify profile and top artists and tracks. Your Spotify access and refresh tokens stay in encrypted device storage. Your top picks and profile details are stored in BEELOVED and visible only to you. You can disconnect at any time. To revoke the app's authorization too, remove BEELOVED from your Spotify account's Apps page.'),
          const SizedBox(height: 12),
          const Text('Spotify access limitation: before public launch, the Spotify app owner must obtain Business access. Personal-tier apps are limited to the owner and up to five allowlisted users.', style: TextStyle(fontSize: 12, color: Colors.black54)),
        ],
      ),
    );
  }
}

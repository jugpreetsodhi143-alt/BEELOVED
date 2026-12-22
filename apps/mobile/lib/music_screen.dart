import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'beeloved_audio.dart';

class MusicScreen extends StatefulWidget {
  const MusicScreen({super.key});
  @override State<MusicScreen> createState() => _MusicScreenState();
}
class _MusicScreenState extends State<MusicScreen> {
  List<Map<String, dynamic>> playlists = [];
  List<Map<String, dynamic>> invitations = [];
  bool loading = true;
  String? error;
  @override void initState() { super.initState(); load(); }

  Future<void> load() async {
    setState(() { loading = true; error = null; });
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser!.id;
      final result = await Future.wait([
        client.from('music_playlists').select('id,name,description,visibility,owner_id,created_at').order('updated_at', ascending: false),
        client.from('playlist_members').select('id,playlist_id,role,playlist:music_playlists(id,name,description,visibility,owner_id)').eq('user_id', uid).eq('status', 'invited'),
      ]);
      playlists = (result[0] as List).cast<Map<String, dynamic>>();
      invitations = (result[1] as List).cast<Map<String, dynamic>>();
    } catch (_) {
      error = 'Music is not ready yet. Apply the BEELOVED Vibes database migration, then refresh.';
    } finally { if (mounted) setState(() => loading = false); }
  }

  Future<void> createPlaylist() async {
    final name = TextEditingController();
    final description = TextEditingController();
    var visibility = 'private';
    final value = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
        title: const Text('Create a playlist'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, maxLength: 80, decoration: const InputDecoration(labelText: 'Playlist name')),
          TextField(controller: description, maxLength: 500, maxLines: 2, decoration: const InputDecoration(labelText: 'Description')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: visibility, decoration: const InputDecoration(labelText: 'Privacy'),
            items: const [
              DropdownMenuItem(value: 'private', child: Text('Private — only me')),
              DropdownMenuItem(value: 'shared', child: Text('Shared — invited people listen')),
              DropdownMenuItem(value: 'collaborative', child: Text('Collaborative — invited editors add songs')),
            ],
            onChanged: (v) => refresh(() => visibility = v ?? 'private'),
          ),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, {
            'name': name.text.trim(), 'description': description.text.trim(), 'visibility': visibility,
          }), child: const Text('Create')),
        ],
      )),
    );
    name.dispose(); description.dispose();
    if (value == null || (value['name'] as String).isEmpty) return;
    try {
      final row = await Supabase.instance.client.from('music_playlists').insert({
        'owner_id': Supabase.instance.client.auth.currentUser!.id, ...value,
      }).select('id,name,description,visibility,owner_id').single();
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlaylistDetailScreen(playlist: row)));
      await load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not create playlist. Check the music migration and try again.')));
    }
  }

  Widget _buildPlayerPanel(BuildContext context) {
    final player = BeelovedAudio.instance.player;
    return Card(
      elevation: 1,
      color: const Color(0xFFFFF0F5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: StreamBuilder(
          stream: player.sequenceStateStream,
          builder: (context, sequenceSnapshot) {
            final source = sequenceSnapshot.data?.currentSource;
            final tag = source?.tag;
            final title = tag is dynamic && tag != null ? (tag.title ?? 'Now playing').toString() : 'No song playing';
            final artist = tag is dynamic && tag != null ? (tag.artist ?? '').toString() : '';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.graphic_eq_rounded, color: Color(0xFF8B315B)),
                  const SizedBox(width: 8),
                  Text('MUSIC PLAYER', style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: const Color(0xFF8B315B), fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                  const Spacer(),
                  const Icon(Icons.headphones_rounded, color: Color(0xFF8B315B)),
                ]),
                const SizedBox(height: 12),
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                Text(artist.isEmpty ? (source == null ? 'Choose a song from one of your playlists.' : 'BEELOVED Vibes') : artist,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 8),
                StreamBuilder(
                  stream: player.playerStateStream,
                  builder: (context, stateSnapshot) {
                    final playing = stateSnapshot.data?.playing == true;
                    final canControl = source != null;
                    return Row(children: [
                      IconButton.filled(
                        onPressed: canControl ? () {
                          if (playing) { player.pause(); } else { player.play(); }
                        } : null,
                        icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                        tooltip: playing ? 'Pause' : 'Play',
                      ),
                      IconButton(
                        onPressed: canControl ? player.stop : null,
                        icon: const Icon(Icons.stop_rounded),
                        tooltip: 'Stop',
                      ),
                      const Spacer(),
                      Text(source == null ? 'READY' : (playing ? 'PLAYING' : 'PAUSED'),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF8B315B))),
                    ]);
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> acceptInvitation(Map<String, dynamic> item) async {
    try {
      await Supabase.instance.client.from('playlist_members').update({
        'status': 'accepted', 'accepted_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', item['id']);
      await load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not accept this invitation.')));
    }
  }

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('BEELOVED Vibes'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
    floatingActionButton: FloatingActionButton.extended(onPressed: createPlaylist, icon: const Icon(Icons.add), label: const Text('New playlist')),
    body: loading ? const Center(child: CircularProgressIndicator())
      : error != null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.library_music, size: 48, color: Color(0xFF8B315B)), Text(error!, textAlign: TextAlign.center),
          OutlinedButton.icon(onPressed: load, icon: const Icon(Icons.refresh), label: const Text('Try again')),
        ])))
      : RefreshIndicator(onRefresh: load, child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF54233F), Color(0xFF9D426C)]), borderRadius: BorderRadius.circular(22)),
            child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.headphones_rounded, color: Colors.white, size: 34), SizedBox(height: 12),
              Text('Your sound. Your story.', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              Text('Share songs, build playlists and discover each other through music.', style: TextStyle(color: Colors.white70)),
            ]),
          ),
          const SizedBox(height: 18),
          _buildPlayerPanel(context),
          if (invitations.isNotEmpty) ...[
            const SizedBox(height: 22), Text('Playlist invitations', style: Theme.of(context).textTheme.titleLarge),
            ...invitations.map((item) {
              final playlist = (item['playlist'] as Map?)?.cast<String, dynamic>() ?? {};
              return Card(child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.mail_outline)),
                title: Text((playlist['name'] ?? 'Shared playlist').toString()),
                subtitle: Text('Invited as ${item['role'] ?? 'viewer'}'),
                trailing: TextButton(onPressed: () => acceptInvitation(item), child: const Text('Accept')),
              ));
            }),
          ],
          const SizedBox(height: 22), Text('Your playlists', style: Theme.of(context).textTheme.titleLarge),
          if (playlists.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 28), child: Text('Your music starts here. Create a playlist for a mood, a memory or someone special.', textAlign: TextAlign.center)),
          ...playlists.map((playlist) => Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: CircleAvatar(backgroundColor: const Color(0xFFF2DFE8), child: Icon(playlist['visibility'] == 'collaborative' ? Icons.group : Icons.music_note, color: const Color(0xFF8B315B))),
              title: Text(playlist['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${playlist['visibility'] ?? ''} · ${playlist['description'] ?? ''}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlaylistDetailScreen(playlist: playlist))).then((_) => load()),
            ),
          )),
          const SizedBox(height: 18),
          const Text('BEELOVED shares links to authorised music services. It does not host copyrighted audio.', style: TextStyle(fontSize: 12, color: Colors.black54)),
        ])),
  );
}

class PlaylistDetailScreen extends StatefulWidget {
  const PlaylistDetailScreen({super.key, required this.playlist});
  final Map<String, dynamic> playlist;
  @override State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}
class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  List<Map<String, dynamic>> tracks = [];
  bool loading = true;
  bool canEdit = false;
  String get playlistId => widget.playlist['id'].toString();
  bool get collaborative => widget.playlist['visibility'] == 'collaborative';
  @override void initState() { super.initState(); load(); }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser!.id;
      final rows = await client.from('playlist_tracks')
          .select('id,position,track:music_tracks(id,title,artist,external_url)')
          .eq('playlist_id', playlistId).order('position');
      tracks = (rows as List).cast<Map<String, dynamic>>();
      final member = await client.from('playlist_members').select('role,status')
          .eq('playlist_id', playlistId).eq('user_id', uid).maybeSingle();
      canEdit = widget.playlist['owner_id'] == uid || (member != null && member['status'] == 'accepted' && member['role'] == 'editor');
    } catch (_) { tracks = []; }
    finally { if (mounted) setState(() => loading = false); }
  }

  Future<void> addTrack() async {
    final title = TextEditingController();
    final artist = TextEditingController();
    final link = TextEditingController();
    final value = await showDialog<Map<String, String>>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Add a song'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, maxLength: 160, decoration: const InputDecoration(labelText: 'Song title')),
        TextField(controller: artist, maxLength: 160, decoration: const InputDecoration(labelText: 'Artist')),
        TextField(controller: link, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Secure music link (https://)')),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, {'title': title.text.trim(), 'artist': artist.text.trim(), 'link': link.text.trim()}), child: const Text('Add')),
      ],
    ));
    title.dispose(); artist.dispose(); link.dispose();
    if (value == null || value['title']!.isEmpty) return;
    final uri = Uri.tryParse(value['link']!);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid HTTPS music link.')));
      return;
    }
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser!.id;
      final track = await client.from('music_tracks').insert({
        'submitted_by': uid, 'title': value['title'], 'artist': value['artist'], 'external_url': value['link'],
      }).select('id').single();
      await client.from('playlist_tracks').insert({'playlist_id': playlistId, 'track_id': track['id'], 'added_by': uid, 'position': tracks.length});
      await load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not add the song. Check your editing permission.')));
    }
  }

  Future<List<Map<String, dynamic>>> getMatches() async {
    final result = await Supabase.instance.client.rpc('my_matches');
    return (result as List).cast<Map<String, dynamic>>();
  }

  Future<void> invite() async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser!.id;
    final matches = await getMatches();
    if (!mounted) return;
    if (matches.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('You can invite someone after a mutual match.')));
      return;
    }
    String? target;
    var role = collaborative ? 'editor' : 'viewer';
    final chosen = await showDialog<Map<String, String>>(context: context, builder: (dialogContext) =>
      StatefulBuilder(builder: (context, refresh) => AlertDialog(
        title: const Text('Invite a match'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            value: target, decoration: const InputDecoration(labelText: 'Choose a match'),
            items: matches.map((m) => DropdownMenuItem<String>(value: m['other_user_id'].toString(), child: Text(m['display_name'].toString()))).toList(),
            onChanged: (v) => refresh(() => target = v),
          ),
          DropdownButtonFormField<String>(
            value: role, decoration: const InputDecoration(labelText: 'Permission'),
            items: [
              const DropdownMenuItem(value: 'viewer', child: Text('Can listen')),
              if (collaborative) const DropdownMenuItem(value: 'editor', child: Text('Can edit playlist')),
            ],
            onChanged: (v) => refresh(() => role = v ?? 'viewer'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: target == null ? null : () => Navigator.pop(dialogContext, {'target': target!, 'role': role}), child: const Text('Invite')),
        ],
      )));
    if (chosen == null) return;
    try {
      await client.from('playlist_members').insert({
        'playlist_id': playlistId, 'user_id': chosen['target'], 'role': chosen['role'],
        'status': 'invited', 'invited_by': uid,
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invitation sent to your match.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invitation failed. Only mutual matches can be invited.')));
    }
  }

  Future<void> share({String? trackId}) async {
    final client = Supabase.instance.client;
    final matches = await getMatches();
    if (!mounted) return;
    if (matches.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A mutual match is needed to share music in chat.')));
      return;
    }
    String? conversationId;
    final selected = await showDialog<String>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
      title: const Text('Share with a match'),
      content: DropdownButtonFormField<String>(
        value: conversationId, decoration: const InputDecoration(labelText: 'Choose a match'),
        items: matches.map((m) => DropdownMenuItem<String>(value: m['conversation_id'].toString(), child: Text(m['display_name'].toString()))).toList(),
        onChanged: (v) => refresh(() => conversationId = v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
        FilledButton(onPressed: conversationId == null ? null : () => Navigator.pop(dialogContext, conversationId), child: const Text('Share')),
      ],
    )));
    if (selected == null) return;
    try {
      await client.from('music_shares').insert({
        'conversation_id': selected, 'sender_id': client.auth.currentUser!.id,
        if (trackId != null) 'track_id': trackId else 'playlist_id': playlistId,
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Music shared in your chat.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not share this music.')));
    }
  }

  Future<void> removeTrack(String id) async {
    try { await Supabase.instance.client.from('playlist_tracks').delete().eq('id', id); await load(); }
    catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not remove this song.'))); }
  }
  Future<void> openLink(String raw) async {
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.scheme == 'https') await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.playlist['name'].toString()), actions: [
      IconButton(onPressed: () => share(), icon: const Icon(Icons.share_outlined), tooltip: 'Share in chat'),
      if (canEdit && widget.playlist['visibility'] != 'private') IconButton(onPressed: invite, icon: const Icon(Icons.person_add_alt_1), tooltip: 'Invite a match'),
      IconButton(onPressed: load, icon: const Icon(Icons.refresh)),
    ]),
    floatingActionButton: canEdit ? FloatingActionButton.extended(onPressed: addTrack, icon: const Icon(Icons.add), label: const Text('Add song')) : null,
    body: loading ? const Center(child: CircularProgressIndicator())
      : tracks.isEmpty ? const Center(child: Text('No songs yet. Add a music link to get started.'))
      : ListView.builder(
        padding: const EdgeInsets.all(12), itemCount: tracks.length,
        itemBuilder: (context, index) {
          final row = tracks[index];
          final track = (row['track'] as Map?)?.cast<String, dynamic>() ?? {};
          return Card(child: ListTile(
            leading: CircleAvatar(child: Text((index + 1).toString())),
            title: Text((track['title'] ?? 'Untitled').toString()),
            subtitle: Text((track['artist'] ?? '').toString()),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final url = (track['external_url'] ?? '').toString();
              try {
                final started = await BeelovedAudio.instance.play(
                  url: url,
                  title: (track['title'] ?? 'BEELOVED track').toString(),
                  artist: (track['artist'] ?? '').toString(),
                );
                if (!started) {
                  await openLink(url);
                  if (mounted) {
                    messenger.showSnackBar(const SnackBar(
                      content: Text('This music service opens externally. BEELOVED plays authorised direct audio streams in the background.'),
                    ));
                  }
                }
              } catch (_) {
                if (mounted) {
                  messenger.showSnackBar(const SnackBar(
                    content: Text('Could not play this audio stream. Check the link or try another authorised audio URL.'),
                  ));
                }
              }
            },
            trailing: PopupMenuButton<String>(
              onSelected: (v) { if (v == 'share') share(trackId: track['id'].toString()); if (v == 'remove') removeTrack(row['id'].toString()); },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'share', child: Text('Share in chat')),
                if (canEdit) const PopupMenuItem(value: 'remove', child: Text('Remove from playlist')),
              ],
            ),
          ));
        },
      ),
  );
}

class ConversationMusicSharesScreen extends StatefulWidget {
  const ConversationMusicSharesScreen({super.key, required this.conversationId});
  final String conversationId;
  @override State<ConversationMusicSharesScreen> createState() => _ConversationMusicSharesScreenState();
}
class _ConversationMusicSharesScreenState extends State<ConversationMusicSharesScreen> {
  List<Map<String, dynamic>> shares = [];
  bool loading = true;
  @override void initState() { super.initState(); load(); }
  Future<void> load() async {
    try {
      final rows = await Supabase.instance.client.from('music_shares')
        .select('id,note,created_at,track:music_tracks(title,artist,external_url),playlist:music_playlists(id,name,description)')
        .eq('conversation_id', widget.conversationId).order('created_at', ascending: false);
      shares = (rows as List).cast<Map<String, dynamic>>();
    } catch (_) { shares = []; }
    finally { if (mounted) setState(() => loading = false); }
  }
  Future<void> openLink(String raw) async {
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.scheme == 'https') await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Music shared in this chat')),
    body: loading ? const Center(child: CircularProgressIndicator())
      : shares.isEmpty ? const Center(child: Text('Music shared in this chat will appear here.'))
      : ListView.builder(
        padding: const EdgeInsets.all(12), itemCount: shares.length,
        itemBuilder: (context, index) {
          final share = shares[index];
          final track = (share['track'] as Map?)?.cast<String, dynamic>();
          final playlist = (share['playlist'] as Map?)?.cast<String, dynamic>();
          return Card(child: ListTile(
            leading: CircleAvatar(child: Icon(track != null ? Icons.music_note : Icons.queue_music)),
            title: Text((track?['title'] ?? playlist?['name'] ?? 'Shared playlist').toString()),
            subtitle: Text((track?['artist'] ?? playlist?['description'] ?? 'Music shared with you').toString()),
            trailing: Icon(track != null ? Icons.open_in_new : Icons.chevron_right),
            onTap: () {
              if (track != null && track['external_url'] != null) {
                openLink(track['external_url'].toString());
              } else if (playlist != null) {
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlaylistDetailScreen(playlist: playlist)));
              }
            },
          ));
        },
      ),
  );
}

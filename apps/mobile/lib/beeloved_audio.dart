import 'dart:async';

import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

/// One app-wide player. Do not create a player inside individual screens.
class BeelovedAudio {
  BeelovedAudio._();
  static final BeelovedAudio instance = BeelovedAudio._();

  final AudioPlayer player = AudioPlayer();
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.beeloved.audio',
      androidNotificationChannelName: 'BEELOVED Music',
      androidNotificationOngoing: true,
    );
    _initialized = true;
  }

  /// Reject known hosted-player pages. Signed stream URLs often have no file
  /// extension, so the media server response determines whether audio decodes.
  bool supportsDirectAudio(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
    final host = uri.host.toLowerCase();
    const hostedPlayers = <String>[
      'spotify.com', 'open.spotify.com', 'youtube.com', 'www.youtube.com',
      'm.youtube.com', 'youtu.be', 'music.youtube.com',
    ];
    if (hostedPlayers.any((domain) => host == domain || host.endsWith('.$domain'))) {
      return false;
    }
    return true;
  }

  Future<bool> play({
    required String url,
    required String title,
    String artist = '',
  }) async {
    if (!supportsDirectAudio(url)) return false;
    // Initialise Android's media session only when the user starts playback.
    await initialize();
    final uri = Uri.parse(url.trim());
    await player.setAudioSource(
      AudioSource.uri(
        uri,
        tag: MediaItem(
          id: uri.toString(),
          album: 'BEELOVED Vibes',
          title: title,
          artist: artist.isEmpty ? 'BEELOVED' : artist,
        ),
      ),
    );
    unawaited(player.play());
    return true;
  }

  Future<void> dispose() => player.dispose();
}

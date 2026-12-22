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

  /// Only direct, authorised audio streams can be played by the native player.
  /// YouTube pages, Spotify share pages and ordinary web pages are not audio
  /// streams and must continue to open in their authorised apps/web players.
  bool supportsDirectAudio(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return false;
    }
    final path = uri.path.toLowerCase();
    return const ['.mp3', '.m4a', '.aac', '.wav', '.ogg', '.opus', '.flac', '.m3u8']
        .any(path.endsWith);
  }

  Future<bool> play({
    required String url,
    required String title,
    String artist = '',
  }) async {
    if (!supportsDirectAudio(url)) return false;
    // Initialise Android's media session only when the user actually starts
    // playback. App launch and sign-in never wait for the audio service.
    await initialize();
    final uri = Uri.parse(url);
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

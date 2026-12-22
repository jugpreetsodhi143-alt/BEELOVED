# BEELOVED Native Music Player

BEELOVED Vibes uses one app-wide native audio player. Playback continues while users move between app screens and is integrated with Android's media notification and lock-screen controls.

## Personal music library

Users can create private, shared, and collaborative playlists, add song title/artist metadata and authorised HTTPS audio-stream URLs, invite mutual matches to shared playlists, and share tracks or playlists in matching chats.

## Supported playback

- The native player accepts HTTPS media-stream endpoints, including signed URLs that do not expose a file extension.
- The media server must return a supported audio stream (for example MP3, M4A, AAC, WAV, OGG, OPUS, FLAC or HLS M3U8).
- Spotify and YouTube hosted-player pages are recognised as external links and opened in their authorised apps/web players.
- Ordinary web pages and unsupported media formats may fail to decode; playback errors are shown in the app.
- Only use audio that the user owns or is licensed/authorised to stream. BEELOVED does not download, extract, proxy, or bypass Spotify/YouTube restrictions.

## Android behaviour

- One shared player is used across Vibes, matches, profiles and chats.
- Android MediaSession notification and lock-screen controls are provided by just_audio_background.
- The Android media foreground service supports playback while the app is backgrounded or the screen is locked.
- The persistent mini-player provides play/pause and stop controls.
- Audio service initialisation is lazy: it runs only when a user starts a supported track, not during app startup.

## Build and validate

From `apps/mobile` run `flutter pub get`, `flutter analyze`, and `flutter test`. Generate the Android project and media-service manifest with `bash ../../scripts/prepare-android.sh`, then build a debug APK using the BEELOVED Supabase public client configuration.

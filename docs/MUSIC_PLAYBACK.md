# BEELOVED background music

The mobile app now has one shared native audio player rather than a player owned by an individual screen.

## Supported playback sources

The in-app background player accepts direct HTTP(S) audio stream URLs ending in MP3, M4A, AAC, WAV, OGG, OPUS, FLAC or HLS M3U8. Only use audio that BEELOVED is licensed or otherwise authorised to stream.

YouTube watch links, Spotify share links, and ordinary web pages are not direct audio streams. They continue to open in their authorised app or web player; BEELOVED does not extract, proxy, or bypass those services' playback restrictions.

## Android behaviour

- The shared player remains mounted while users navigate between Vibes, matches, profiles and chats.
- Android MediaSession notification and lock-screen controls are provided by just_audio_background.
- Playback runs through an Android media foreground service and requests audio focus through the native audio stack.
- The persistent mini-player provides play/pause and stop controls.
- The player is not tied to Supabase chat lifecycle or any individual screen.

## Build

From `apps/mobile`:

```bash
flutter pub get
flutter analyze
flutter test
```

Generate the Android project and media-service manifest with:

```bash
bash ../../scripts/prepare-android.sh
```

Then build a debug APK:

```bash
flutter build apk --debug --dart-define=SUPABASE_URL=https://YOUR-BEELOVED-PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_BEELOVED_PUBLIC_ANON_KEY
```

A YouTube URL will not become background audio merely by adding this player. Add licensed direct-stream URLs to playlist tracks to use native in-app background playback.

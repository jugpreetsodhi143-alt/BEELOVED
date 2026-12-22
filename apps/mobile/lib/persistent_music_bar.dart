import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:flutter/material.dart';
import 'beeloved_audio.dart';

/// Persistent mini-player shown by MaterialApp.builder on every app route.
class PersistentMusicBar extends StatelessWidget {
  const PersistentMusicBar({super.key});

  @override
  Widget build(BuildContext context) {
    final player = BeelovedAudio.instance.player;
    return StreamBuilder(
      stream: player.sequenceStateStream,
      builder: (context, sequenceSnapshot) {
        final source = sequenceSnapshot.data?.currentSource;
        if (source == null) return const SizedBox.shrink();
        final tag = source.tag;
        final title = tag is MediaItem ? tag.title : 'BEELOVED Vibes';
        final artist = tag is MediaItem ? tag.artist ?? '' : '';
        return Material(
          elevation: 12,
          color: Theme.of(context).colorScheme.surface,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
              child: Row(
                children: [
                  const Icon(Icons.graphic_eq_rounded, color: Color(0xFF9D426C)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        if (artist.isNotEmpty)
                          Text(artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  StreamBuilder<PlayerState>(
                    stream: player.playerStateStream,
                    builder: (context, snapshot) {
                      final playing = snapshot.data?.playing ?? false;
                      final processing = snapshot.data?.processingState;
                      if (processing == ProcessingState.loading ||
                          processing == ProcessingState.buffering) {
                        return const SizedBox(
                          width: 44, height: 44,
                          child: Padding(
                            padding: EdgeInsets.all(12),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        );
                      }
                      return IconButton(
                        tooltip: playing ? 'Pause music' : 'Play music',
                        onPressed: () => playing ? player.pause() : player.play(),
                        icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'Stop music',
                    onPressed: player.stop,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/song_model.dart';
import '../providers/color_provider.dart';
import '../theme/transitions.dart';
import '../utils/helpers.dart';
import '../widgets/glass_surface.dart';
import '../widgets/lyrics_view.dart';

class LyricsScreen extends StatelessWidget {
  final Song song;

  const LyricsScreen({super.key, required this.song});

  static Future<void> open(BuildContext context, Song song) {
    return openModalScreen<void>(context, LyricsScreen(song: song));
  }

  @override
  Widget build(BuildContext context) {
    final colorProv = context.watch<ColorProvider>();
    final base =
        colorProv.dominantColor ?? AppHelpers.generateArtColor('$song-$song');

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: GlassBackdrop(
              baseColor: base,
              artwork: BlurredArtBackground(song: song),
            ),
          ),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: MediaQuery.sizeOf(context).width >= 600
                        ? 32
                        : 16,
                    vertical: 8,
                  ),
                  child: LyricsView(
                    song: song,
                    onBack: () => Navigator.of(context).maybePop(),
                    backLabel: 'Back',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

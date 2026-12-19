import 'package:flutter/material.dart';

import '../models/song_model.dart';
import 'album_art.dart';

/// Shared song identity header used at the top of song action sheets.
class SongSheetHeader extends StatelessWidget {
  final Song song;

  const SongSheetHeader({super.key, required this.song});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        AlbumArtWidget(
          albumId: song.albumId,
          title: song.displayTitle,
          artist: song.displayArtist,
          filePath: song.filePath,
          contentUri: song.contentUri,
          size: 44,
          borderRadius: 12,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                song.displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                song.displayArtist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}

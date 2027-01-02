import 'package:flutter/material.dart';

import '../models/song_model.dart';
import '../utils/helpers.dart';
import 'album_art.dart';
import 'desktop_interaction.dart';

/// Column header aligned with [DesktopSongRow] for desktop track tables.
class DesktopSongListHeader extends StatelessWidget {
  final bool showAlbum;
  final double trailingWidth;

  const DesktopSongListHeader({
    super.key,
    this.showAlbum = true,
    this.trailingWidth = 42,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w600,
      letterSpacing: 1.0,
      color: scheme.onSurfaceVariant.withValues(alpha: 0.72),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 0, 8, 6),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.35),
              width: 0.8,
            ),
          ),
        ),
        child: Row(
          children: [
            SizedBox(width: 30, child: Text('#', style: style)),
            const SizedBox(width: 8),
            const SizedBox(width: 44),
            const SizedBox(width: 12),
            Expanded(flex: 5, child: Text('TITLE', style: style)),
            if (showAlbum)
              Expanded(flex: 3, child: Text('ALBUM', style: style)),
            SizedBox(
              width: 56,
              child: Text('TIME', textAlign: TextAlign.right, style: style),
            ),
            SizedBox(width: trailingWidth),
          ],
        ),
      ),
    );
  }
}

/// Desktop track row with hover/focus affordances, a play indicator, an album
/// column and secondary-click actions.
class DesktopSongRow extends StatefulWidget {
  final Song song;
  final int index;
  final bool isCurrent;
  final bool isPlaying;
  final Color accent;
  final bool showAlbum;
  final VoidCallback onTap;
  final VoidCallback onMore;
  final List<Widget> trailingActions;
  final Widget? dragHandle;

  const DesktopSongRow({
    super.key,
    required this.song,
    required this.index,
    required this.isCurrent,
    required this.isPlaying,
    required this.accent,
    required this.onTap,
    required this.onMore,
    this.showAlbum = true,
    this.trailingActions = const [],
    this.dragHandle,
  });

  @override
  State<DesktopSongRow> createState() => _DesktopSongRowState();
}

class _DesktopSongRowState extends State<DesktopSongRow> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = widget.accent;
    final radius = BorderRadius.circular(10);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
      child: DesktopHoverRegion(
        key: ValueKey('desktop_song_row_${widget.song.id}'),
        onTap: widget.onTap,
        onSecondaryTap: widget.onMore,
        semanticLabel: widget.song.displayTitle,
        selected: widget.isCurrent,
        builder: (context, hovered, focused) {
          final highlighted = widget.isCurrent || hovered || focused;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            curve: Curves.easeOut,
            padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
            decoration: BoxDecoration(
              color: widget.isCurrent
                  ? accent.withValues(alpha: isDark ? 0.13 : 0.09)
                  : hovered
                  ? scheme.onSurface.withValues(alpha: isDark ? 0.055 : 0.04)
                  : focused
                  ? accent.withValues(alpha: isDark ? 0.1 : 0.07)
                  : Colors.transparent,
              borderRadius: radius,
              border: Border.all(
                color: focused
                    ? accent.withValues(alpha: 0.62)
                    : widget.isCurrent
                    ? accent.withValues(alpha: isDark ? 0.24 : 0.2)
                    : Colors.transparent,
                width: 0.8,
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 30,
                  child: Center(
                    child: widget.isCurrent
                        ? Icon(
                            widget.isPlaying
                                ? Icons.graphic_eq_rounded
                                : Icons.music_note_rounded,
                            size: 17,
                            color: accent,
                          )
                        : hovered || focused
                        ? Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: accent.withValues(
                                alpha: isDark ? 0.18 : 0.12,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.play_arrow_rounded,
                              size: 16,
                              color: accent,
                            ),
                          )
                        : Text(
                            '${widget.index + 1}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: scheme.onSurfaceVariant.withValues(
                                alpha: 0.72,
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: AlbumArtWidget(
                    albumId: widget.song.albumId,
                    title: widget.song.displayTitle,
                    artist: widget.song.displayArtist,
                    filePath: widget.song.filePath,
                    contentUri: widget.song.contentUri,
                    size: 44,
                    borderRadius: 9,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 5,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.song.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: widget.isCurrent
                              ? FontWeight.w600
                              : FontWeight.w500,
                          letterSpacing: -0.1,
                          color: widget.isCurrent ? accent : scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.song.displayArtist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.9),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.showAlbum) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: Text(
                      widget.song.displayAlbum,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 10),
                SizedBox(
                  width: 56,
                  child: Text(
                    AppHelpers.formatDuration(widget.song.duration),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: highlighted
                          ? scheme.onSurfaceVariant
                          : scheme.onSurfaceVariant.withValues(alpha: 0.72),
                    ),
                  ),
                ),
                for (final action in widget.trailingActions) action,
                IconButton(
                  key: ValueKey('desktop_song_more_${widget.song.id}'),
                  tooltip: 'Song actions',
                  onPressed: widget.onMore,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 34,
                    height: 34,
                  ),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    size: 19,
                    color: scheme.onSurfaceVariant.withValues(
                      alpha: highlighted ? 0.95 : 0.68,
                    ),
                  ),
                ),
                ?widget.dragHandle,
              ],
            ),
          );
        },
      ),
    );
  }
}

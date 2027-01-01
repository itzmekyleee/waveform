import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:provider/provider.dart';

import '../models/song_model.dart';
import '../providers/player_provider.dart';
import '../screens/now_playing_screen.dart';
import '../utils/constants.dart';
import 'album_art.dart';
import 'track_progress.dart';

/// Persistent player bar for the desktop shell. It exposes transport controls,
/// a scrubbable progress bar and the current track, and opens the in-shell
/// Now Playing workspace when the track or expand button is tapped.
class DesktopPlayerBar extends StatelessWidget {
  const DesktopPlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final song = player.currentSong;
    if (song == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return DecoratedBox(
      key: const ValueKey('desktop_player_bar'),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF101116) : scheme.surfaceContainerLowest,
        border: Border(
          top: BorderSide(
            color: scheme.outlineVariant.withValues(
              alpha: isDark ? 0.34 : 0.55,
            ),
            width: 0.8,
          ),
        ),
      ),
      child: SizedBox(
        height: AppConstants.desktopPlayerBarHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 540;
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 18),
              child: Row(
                children: [
                  Expanded(
                    flex: compact ? 4 : 3,
                    child: _TrackInfo(
                      player: player,
                      song: song,
                      compact: compact,
                      onOpen: () => openNowPlaying(context),
                    ),
                  ),
                  Expanded(
                    flex: compact ? 6 : 5,
                    child: _TransportControls(player: player, compact: compact),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _OpenNowPlayingButton(
                          onTap: () => openNowPlaying(context),
                        ),
                      ),
                    ),
                  ] else ...[
                    const SizedBox(width: 4),
                    _OpenNowPlayingButton(onTap: () => openNowPlaying(context)),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TrackInfo extends StatelessWidget {
  final PlayerProvider player;
  final Song song;
  final bool compact;
  final VoidCallback onOpen;

  const _TrackInfo({
    required this.player,
    required this.song,
    required this.compact,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final artSize = compact ? 40.0 : 44.0;

    return Semantics(
      button: true,
      label: 'Open now playing: ${song.displayTitle} by ${song.displayArtist}',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('desktop_player_track'),
          borderRadius: BorderRadius.circular(12),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Row(
              children: [
                Container(
                  width: artSize,
                  height: artSize,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: AlbumArtWidget(
                      albumId: song.albumId,
                      title: song.displayTitle,
                      artist: song.displayArtist,
                      filePath: song.filePath,
                      contentUri: song.contentUri,
                      size: artSize,
                      borderRadius: 10,
                      isPlaying: player.isPlaying,
                    ),
                  ),
                ),
                SizedBox(width: compact ? 10 : 12),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) =>
                        FadeTransition(opacity: animation, child: child),
                    child: Column(
                      key: ValueKey('desktop_player_meta_${song.id}'),
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          song.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            height: 1.2,
                            letterSpacing: -0.1,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          song.displayArtist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.2,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TransportControls extends StatelessWidget {
  final PlayerProvider player;
  final bool compact;

  const _TransportControls({required this.player, required this.compact});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _BarIconButton(
          key: const ValueKey('desktop_player_previous'),
          icon: PhosphorIconsBold.skipBack,
          tooltip: 'Previous track',
          size: 18,
          color: scheme.onSurfaceVariant,
          onTap: player.skipToPrevious,
        ),
        const SizedBox(width: 2),
        _PlayPauseButton(player: player),
        const SizedBox(width: 2),
        _BarIconButton(
          key: const ValueKey('desktop_player_next'),
          icon: PhosphorIconsBold.skipForward,
          tooltip: 'Next track',
          size: 18,
          color: scheme.onSurfaceVariant,
          onTap: player.skipToNext,
        ),
        SizedBox(width: compact ? 6 : 12),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showTimes = !compact && constraints.maxWidth >= 180;
              return TrackProgress(
                interactive: true,
                showTimes: showTimes,
                color: scheme.primary,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PlayPauseButton extends StatelessWidget {
  final PlayerProvider player;

  const _PlayPauseButton({required this.player});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isPlaying = player.isPlaying;

    return Tooltip(
      message: isPlaying ? 'Pause' : 'Play',
      child: Semantics(
        button: true,
        label: isPlaying ? 'Pause' : 'Play',
        child: Material(
          color: scheme.primary,
          shape: const CircleBorder(),
          elevation: 2,
          shadowColor: scheme.primary.withValues(alpha: 0.4),
          child: InkWell(
            key: const ValueKey('desktop_player_play_pause'),
            customBorder: const CircleBorder(),
            onTap: player.togglePlayPause,
            child: SizedBox(
              width: 38,
              height: 38,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (child, animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: Icon(
                  isPlaying ? PhosphorIconsBold.pause : PhosphorIconsBold.play,
                  key: ValueKey('desktop_player_playing_$isPlaying'),
                  size: 19,
                  color: scheme.onPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OpenNowPlayingButton extends StatelessWidget {
  final VoidCallback onTap;

  const _OpenNowPlayingButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _BarIconButton(
      key: const ValueKey('desktop_player_open'),
      icon: Icons.open_in_full_rounded,
      tooltip: 'Open Now Playing',
      size: 17,
      color: scheme.onSurfaceVariant,
      onTap: onTap,
    );
  }
}

class _BarIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final double size;
  final Color color;
  final VoidCallback onTap;

  const _BarIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.size,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
      icon: Icon(icon, size: size, color: color),
    );
  }
}

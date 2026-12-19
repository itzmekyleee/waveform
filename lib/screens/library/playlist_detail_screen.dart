import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/playlist_model.dart';
import '../../models/smart_playlist.dart';
import '../../models/song_model.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../utils/helpers.dart';
import '../../widgets/add_to_playlist_sheet.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/player_bar.dart';
import '../../widgets/playlist_cover.dart';
import '../../widgets/playlist_dialogs.dart';
import '../../widgets/song_actions_sheet.dart';
import '../../widgets/song_sheet_header.dart';
import '../../widgets/song_tile.dart';
import '../now_playing_screen.dart';

class PlaylistDetailScreen extends StatelessWidget {
  final String playlistId;

  const PlaylistDetailScreen({super.key, required this.playlistId});

  @override
  Widget build(BuildContext context) {
    final playlistProvider = context.watch<PlaylistProvider>();
    final library = context.watch<LibraryProvider>();

    final matches = playlistProvider.playlists.where((p) => p.id == playlistId);
    if (matches.isEmpty) {
      // The playlist was just deleted; the route is being popped.
      return Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        body: const SizedBox.shrink(),
      );
    }

    final playlist = matches.first;
    final songById = {for (final s in library.allSongs) s.id: s};
    final songs = [
      for (final id in playlist.songIds)
        if (songById[id] != null) songById[id]!,
    ];

    return _PlaylistScaffold(
      eyebrow: 'Playlist',
      title: playlist.name,
      meta: _formatMeta(songs),
      cover: PlaylistCover(
        songs: songs,
        size: 82,
        borderRadius: 20,
        elevated: true,
        fallbackGradient: const [kPlaylistIndigoStart, kPlaylistIndigoEnd],
      ),
      songs: songs,
      reorderable: true,
      onReorder: (oldIndex, newIndex) {
        playlistProvider.reorderSongInPlaylist(playlistId, oldIndex, newIndex);
      },
      onMore: () =>
          _showPlaylistOptions(context, playlist, playlistProvider, songs),
      onSongMore: (song) =>
          _showSongActions(context, song, removeFromPlaylistId: playlistId),
      emptyTitle: 'Empty playlist',
      emptySubtitle:
          'Open a song’s menu and choose “Add to Playlist” to bring it here.',
    );
  }

  void _showPlaylistOptions(
    BuildContext context,
    Playlist playlist,
    PlaylistProvider provider,
    List<Song> songs,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);
    final count = songs.length;

    showGlassBottomSheet(
      context,
      builder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
            child: Row(
              children: [
                PlaylistCover(
                  songs: songs,
                  size: 48,
                  borderRadius: 13,
                  fallbackGradient: const [
                    kPlaylistIndigoStart,
                    kPlaylistIndigoEnd,
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PLAYLIST',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.8,
                          color: accent,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        playlist.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.1,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$count ${count == 1 ? 'song' : 'songs'}',
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
            child: Divider(
              height: 1,
              thickness: 0.6,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.07),
            ),
          ),
          SheetActionTile(
            icon: Icons.edit_rounded,
            label: 'Rename playlist',
            subtitle: 'Pick a different name',
            onTap: () async {
              final renamed = await showRenamePlaylistDialog(
                context,
                playlist,
                provider,
              );
              if (renamed && context.mounted) {
                showAppToast(
                  context,
                  'Playlist renamed',
                  icon: Icons.edit_rounded,
                  severity: ToastSeverity.success,
                );
              }
            },
          ),
          SheetActionTile(
            icon: Icons.delete_outline_rounded,
            label: 'Delete playlist',
            subtitle: 'Your songs stay on this device',
            destructive: true,
            onTap: () async {
              final deleted = await showDeletePlaylistDialog(
                context,
                playlist,
                provider,
              );
              if (deleted && context.mounted) {
                Navigator.of(context).pop();
              }
            },
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class SmartPlaylistDetailScreen extends StatelessWidget {
  final SmartPlaylist smart;
  final List<Song> songs;

  const SmartPlaylistDetailScreen({
    super.key,
    required this.smart,
    required this.songs,
  });

  @override
  Widget build(BuildContext context) {
    return _PlaylistScaffold(
      eyebrow: 'Smart mix',
      title: smart.name,
      meta: _formatMeta(songs),
      cover: PlaylistCover(
        songs: const [],
        size: 82,
        borderRadius: 20,
        elevated: true,
        fallbackIcon: smart.icon,
        fallbackGradient: smartPlaylistGradient(smart.type),
      ),
      songs: songs,
      emptyTitle: 'Nothing here yet',
      emptySubtitle: smart.type == SmartPlaylistType.mostPlayed
          ? 'Play a few songs and your top tracks will show up here.'
          : 'Play or add some music and this mix will fill up automatically.',
      onSongMore: (song) => _showSongActions(context, song),
    );
  }
}

class _PlaylistScaffold extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String meta;
  final Widget cover;
  final List<Song> songs;
  final bool reorderable;
  final void Function(int oldIndex, int newIndex)? onReorder;
  final VoidCallback? onMore;
  final ValueChanged<Song> onSongMore;
  final String emptyTitle;
  final String emptySubtitle;

  const _PlaylistScaffold({
    required this.eyebrow,
    required this.title,
    required this.meta,
    required this.cover,
    required this.songs,
    this.reorderable = false,
    this.onReorder,
    this.onMore,
    required this.onSongMore,
    required this.emptyTitle,
    required this.emptySubtitle,
  });

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final hasSongs = songs.isNotEmpty;

    void onSongTap(int index) async {
      await player.playSongList(songs, startIndex: index);
      if (context.mounted) openNowPlaying(context);
    }

    Widget header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PlaylistDetailHero(
            eyebrow: eyebrow,
            title: title,
            meta: meta,
            cover: cover,
            onPlayAll: hasSongs ? () => player.playSongList(songs) : null,
            onShuffle: hasSongs
                ? () => player.playSongList(songs, shuffle: true)
                : null,
          ),
          const SizedBox(height: 18),
          _TrackSectionLabel(
            label: 'Tracks',
            trailing: hasSongs
                ? '${songs.length} ${songs.length == 1 ? 'song' : 'songs'}'
                : null,
          ),
        ],
      ),
    );

    Widget body;
    if (!hasSongs) {
      body = ListView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: const EdgeInsets.only(bottom: 90),
        children: [
          header,
          const SizedBox(height: 10),
          _EmptyTracks(title: emptyTitle, subtitle: emptySubtitle),
        ],
      );
    } else {
      body = Selector<PlayerProvider, int?>(
        selector: (_, p) => p.currentSong?.id,
        builder: (context, currentSongId, _) {
          Widget buildItem(int index, {required bool withDragHandle}) {
            final song = songs[index];
            return _SongRow(
              key: ValueKey('playlist_song_${song.id}'),
              song: song,
              index: index,
              isPlaying: currentSongId == song.id,
              onTap: () => onSongTap(index),
              onMore: () => onSongMore(song),
              dragHandle: withDragHandle && reorderable
                  ? ReorderableDragStartListener(
                      index: index,
                      child: const _DragHandle(),
                    )
                  : null,
            );
          }

          if (reorderable) {
            return ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 90),
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              buildDefaultDragHandles: false,
              header: header,
              itemCount: songs.length,
              onReorderItem: (oldIndex, newIndex) {
                onReorder?.call(oldIndex, newIndex);
              },
              proxyDecorator: (child, index, animation) {
                return AnimatedBuilder(
                  animation: animation,
                  builder: (context, child) {
                    final t = Curves.easeOutCubic.transform(animation.value);
                    return Transform.scale(
                      scale: 1 + 0.02 * t,
                      child: Material(
                        color: Colors.transparent,
                        elevation: 0,
                        child: child,
                      ),
                    );
                  },
                  child: child,
                );
              },
              itemBuilder: (context, index) =>
                  buildItem(index, withDragHandle: true),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 90),
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            itemCount: songs.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) return header;
              return buildItem(index - 1, withDragHandle: false);
            },
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 48,
        leading: const BackButton(),
        actions: [
          if (onMore != null)
            IconButton(
              tooltip: 'Playlist options',
              onPressed: onMore,
              icon: Icon(
                Icons.more_horiz_rounded,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      bottomNavigationBar: const SafeArea(child: PlayerBar()),
      body: body,
    );
  }
}

class _SongRow extends StatelessWidget {
  final Song song;
  final int index;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onMore;
  final Widget? dragHandle;

  const _SongRow({
    super.key,
    required this.song,
    required this.index,
    required this.isPlaying,
    required this.onTap,
    required this.onMore,
    this.dragHandle,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: AppHelpers.reduceMotion
          ? Duration.zero
          : Duration(milliseconds: 260 + (index % 12) * 22),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - value)),
            child: child,
          ),
        );
      },
      child: SongTile(
        song: song,
        index: index + 1,
        isPlaying: isPlaying,
        onTap: onTap,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(
                minWidth: 32,
                minHeight: 36,
                maxWidth: 32,
                maxHeight: 36,
              ),
              tooltip: 'Song actions',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.more_horiz_rounded,
                size: 19,
                color: scheme.onSurfaceVariant,
              ),
              onPressed: onMore,
            ),
            ?dragHandle,
          ],
        ),
      ),
    );
  }
}

class _DragHandle extends StatelessWidget {
  const _DragHandle();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 30,
      height: 36,
      child: Center(
        child: Icon(
          Icons.drag_handle_rounded,
          size: 19,
          color: Theme.of(
            context,
          ).colorScheme.onSurfaceVariant.withValues(alpha: 0.72),
        ),
      ),
    );
  }
}

class _PlaylistDetailHero extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String meta;
  final Widget cover;
  final VoidCallback? onPlayAll;
  final VoidCallback? onShuffle;

  const _PlaylistDetailHero({
    required this.eyebrow,
    required this.title,
    required this.meta,
    required this.cover,
    this.onPlayAll,
    this.onShuffle,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark
        ? const Color(0xFFF4F6FF)
        : const Color(0xFF111A38);
    final bodyColor = titleColor.withValues(alpha: 0.65);
    const accentDark = Color(0xFF9FB0E8);
    const accentLight = Color(0xFF314888);
    final accent = isDark ? accentDark : accentLight;

    final card = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF1A2138), Color(0xFF0C1020)]
              : const [Color(0xFFF5F7FF), Color(0xFFE4E9FB)],
        ),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.17 : 0.2),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.36)
                : accent.withValues(alpha: 0.12),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            Positioned(
              right: -26,
              top: -34,
              child: Icon(
                Icons.queue_music_rounded,
                size: 148,
                color: accent.withValues(alpha: isDark ? 0.06 : 0.08),
              ),
            ),
            Positioned(
              left: -54,
              bottom: -76,
              child: Container(
                width: 170,
                height: 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      accent.withValues(alpha: isDark ? 0.11 : 0.12),
                      accent.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      cover,
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              eyebrow.toUpperCase(),
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 2.1,
                                color: accent,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.5,
                                height: 1.08,
                                color: titleColor,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: bodyColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (onPlayAll != null && onShuffle != null) ...[
                    const SizedBox(height: 15),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: _HeroButton(
                            icon: Icons.play_arrow_rounded,
                            label: 'Play all',
                            primary: true,
                            onTap: onPlayAll!,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          flex: 2,
                          child: _HeroButton(
                            icon: Icons.shuffle_rounded,
                            label: 'Shuffle',
                            primary: false,
                            onTap: onShuffle!,
                            darkText: titleColor,
                            lightText: accentLight,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: AppHelpers.reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - value)),
            child: child,
          ),
        );
      },
      child: card,
    );
  }
}

class _HeroButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool primary;
  final VoidCallback onTap;
  final Color? darkText;
  final Color? lightText;

  const _HeroButton({
    required this.icon,
    required this.label,
    required this.primary,
    required this.onTap,
    this.darkText,
    this.lightText,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final content = Container(
      height: 40,
      alignment: Alignment.center,
      decoration: primary
          ? BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF3D4F8F), Color(0xFF2B3A67)],
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2B3A67).withValues(alpha: 0.38),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            )
          : BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.07)
                  : Colors.white.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : const Color(0xFF2B3A67).withValues(alpha: 0.16),
                width: 0.8,
              ),
            ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 18,
            color: primary
                ? Colors.white
                : (isDark
                      ? (darkText ?? const Color(0xFFF4F6FF))
                      : (lightText ?? const Color(0xFF2B3A67))),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.1,
              color: primary
                  ? Colors.white
                  : (isDark
                        ? (darkText ?? const Color(0xFFF4F6FF))
                        : (lightText ?? const Color(0xFF2B3A67))),
            ),
          ),
        ],
      ),
    );

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      behavior: HitTestBehavior.opaque,
      child: content,
    );
  }
}

class _TrackSectionLabel extends StatelessWidget {
  final String label;
  final String? trailing;

  const _TrackSectionLabel({required this.label, this.trailing});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 11,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label.toUpperCase(),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.1,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyTracks extends StatelessWidget {
  final String title;
  final String subtitle;

  const _EmptyTracks({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    const accent = Color(0xFF4F63AE);

    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 26, 32, 20),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      accent.withValues(alpha: isDark ? 0.2 : 0.14),
                      accent.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
              Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: isDark ? 0.14 : 0.1),
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.28 : 0.22),
                    width: 0.8,
                  ),
                ),
                child: const Icon(
                  Icons.music_note_rounded,
                  size: 28,
                  color: Color(0xFF8FA3D9),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

void _showSongActions(
  BuildContext context,
  Song song, {
  String? removeFromPlaylistId,
}) {
  final playlistProvider = context.read<PlaylistProvider>();
  final player = context.read<PlayerProvider>();
  final isFavorite = playlistProvider.isFavorite(song.id);

  showSongActionsSheet(
    context,
    header: SongSheetHeader(song: song),
    actions: [
      (
        icon: Icons.skip_next_rounded,
        label: 'Play next',
        onTap: () => player.playNext(song),
      ),
      (
        icon: Icons.queue_music_rounded,
        label: 'Add to queue',
        onTap: () async {
          await player.addToQueue(song);
          if (context.mounted) {
            showAppToast(
              context,
              'Added to queue',
              icon: Icons.queue_music_rounded,
              severity: ToastSeverity.success,
            );
          }
        },
      ),
      (
        icon: Icons.playlist_add_rounded,
        label: 'Add to Playlist',
        onTap: () => showAddToPlaylistSheet(context, song),
      ),
      (
        icon: isFavorite
            ? Icons.favorite_rounded
            : Icons.favorite_border_rounded,
        label: isFavorite ? 'Remove from Favorites' : 'Add to Favorites',
        onTap: () async {
          await playlistProvider.toggleFavorite(song.id);
          if (context.mounted) {
            showAppToast(
              context,
              isFavorite ? 'Removed from favorites' : 'Added to favorites',
              icon: Icons.favorite_rounded,
              severity: ToastSeverity.success,
            );
          }
        },
      ),
      if (removeFromPlaylistId != null)
        (
          icon: Icons.playlist_remove_rounded,
          label: 'Remove from Playlist',
          onTap: () async {
            await playlistProvider.removeSongFromPlaylist(
              removeFromPlaylistId,
              song.id,
            );
            if (context.mounted) {
              showAppToast(
                context,
                'Removed from playlist',
                icon: Icons.playlist_remove_rounded,
                severity: ToastSeverity.info,
              );
            }
          },
        ),
    ],
  );
}

String _formatMeta(List<Song> songs) {
  if (songs.isEmpty) return 'No songs yet';
  final total = songs.fold<Duration>(
    Duration.zero,
    (sum, song) => sum + song.duration,
  );
  final count = '${songs.length} ${songs.length == 1 ? 'song' : 'songs'}';
  if (total.inMinutes < 1) return '$count · ${total.inSeconds}s';
  final hours = total.inHours;
  final minutes = total.inMinutes.remainder(60);
  final duration = hours > 0 ? '${hours}h ${minutes}m' : '$minutes min';
  return '$count · $duration';
}

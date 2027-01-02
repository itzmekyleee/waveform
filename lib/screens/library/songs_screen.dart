import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/song_model.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../utils/helpers.dart';
import '../../widgets/album_art.dart';
import '../../widgets/desktop_song_list.dart';
import '../../widgets/desktop_workspace.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/pressable_scale.dart';
import '../../widgets/song_action_menu.dart';
import '../now_playing_screen.dart';

const _blueBright = Color(0xFF7DB7FF);
const _blueLight = Color(0xFF2468D6);
const _blueDeep = Color(0xFF1B54B8);
const _blueDarkest = Color(0xFF123A85);

class SongsScreen extends StatefulWidget {
  final TextEditingController searchQuery;

  const SongsScreen({super.key, required this.searchQuery});

  @override
  State<SongsScreen> createState() => _SongsScreenState();
}

class _SongsScreenState extends State<SongsScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final library = context.watch<LibraryProvider>();

    return _buildBody(library, theme);
  }

  Widget _buildBody(LibraryProvider library, ThemeData theme) {
    final songs = library.songs;
    final rawQuery = library.searchQuery.trim();
    final query = rawQuery.toLowerCase();

    if (songs.isEmpty && (library.isScanning || library.isLoading)) {
      return const SkeletonLoader(itemCount: 10, itemHeight: 64);
    }

    if (songs.isEmpty && query.isEmpty) {
      return _LibraryEmpty(query: '', onScan: () => library.scanLibrary());
    }

    if (songs.isEmpty && query.isNotEmpty) {
      return _LibraryEmpty(query: rawQuery);
    }

    final hasQuery = query.isNotEmpty;
    final desktop = DesktopWorkspaceScope.isDesktopOf(context);
    final recentSongs = hasQuery
        ? const <Song>[]
        : context
              .watch<PlaylistProvider>()
              .getRecentlyPlayed()
              .take(10)
              .toList();

    return Column(
      children: [
        if (library.isScanning)
          LinearProgressIndicator(
            minHeight: 2,
            backgroundColor: Colors.transparent,
            valueColor: AlwaysStoppedAnimation<Color>(
              theme.colorScheme.primary,
            ),
          ),
        Expanded(
          child: Selector<PlayerProvider, ({int? songId, bool playing})>(
            selector: (_, player) =>
                (songId: player.currentSong?.id, playing: player.isPlaying),
            builder: (context, playback, _) {
              final player = context.read<PlayerProvider>();
              final header = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (hasQuery)
                    _LibrarySearchSummary(
                      count: songs.length,
                      query: rawQuery,
                      sortLabel: _sortLabel(
                        library.sortField,
                        library.sortAscending,
                      ),
                    )
                  else
                    _buildLibraryHeader(
                      context,
                      library,
                      songs,
                      recentSongs,
                      playback.songId,
                      playback.playing,
                      desktop,
                    ),
                  if (desktop) const DesktopSongListHeader(),
                ],
                    );

              return RefreshIndicator(
                onRefresh: () => library.scanLibrary(),
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(bottom: desktop ? 24 : 80, top: 2),
                  itemCount: songs.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) return header;
                    final songIndex = index - 1;
                    final song = songs[songIndex];
                    final isCurrent = playback.songId == song.id;
                    void onTap() async {
                      await player.playSongList(songs, startIndex: songIndex);
                      if (context.mounted) openNowPlaying(context);
                    }

                    final row = desktop
                        ? DesktopSongRow(
                            song: song,
                            index: songIndex,
                            isCurrent: isCurrent,
                            isPlaying: isCurrent && playback.playing,
                            accent: theme.brightness == Brightness.dark
                                ? _blueBright
                                : _blueLight,
                            onTap: onTap,
                            onMore: () => showSongMenu(context, song),
                          )
                        : _LibrarySongRow(
                            song: song,
                            isCurrent: isCurrent,
                            isPlaying: isCurrent && playback.playing,
                            onTap: onTap,
                            onMore: () => showSongMenu(context, song),
                          );
                    if (desktop) return row;
                    return TweenAnimationBuilder<double>(
                      key: ValueKey('library_anim_${song.id}'),
                      tween: Tween(begin: 0.0, end: 1.0),
                      duration: AppHelpers.reduceMotion
                          ? Duration.zero
                          : Duration(milliseconds: 260 + (songIndex % 14) * 22),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, child) {
                        return Opacity(
                          opacity: value,
                          child: Transform.translate(
                            offset: Offset(0, 12 * (1 - value)),
                            child: child,
                          ),
                        );
                      },
                      child: row,
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildLibraryHeader(
    BuildContext context,
    LibraryProvider library,
    List<Song> songs,
    List<Song> recentSongs,
    int? currentSongId,
    bool isPlaying,
    bool desktop,
  ) {
    final player = context.read<PlayerProvider>();
    final hasRecent = recentSongs.isNotEmpty;
    final sortLabel = _sortLabel(library.sortField, library.sortAscending);
    final horizontal = desktop ? 4.0 : 18.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasRecent) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 8),
            child: _SectionLabel(
              label: 'Recently played',
              trailing: '${recentSongs.length}',
            ),
          ),
          if (desktop)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (final song in recentSongs)
                    _RecentCard(
                      song: song,
                      isCurrent: currentSongId == song.id,
                      isPlaying: isPlaying && currentSongId == song.id,
                      onTap: () async {
                        final start = recentSongs.indexWhere(
                          (s) => s.id == song.id,
                        );
                        await player.playSongList(
                          recentSongs,
                          startIndex: start < 0 ? 0 : start,
                        );
                        if (context.mounted) openNowPlaying(context);
                      },
                    ),
                ],
              ),
            )
          else
          _RecentPlayedStrip(
            songs: recentSongs,
            currentSongId: currentSongId,
            isPlaying: isPlaying,
            onPlay: (song) async {
              final start = recentSongs.indexWhere((s) => s.id == song.id);
              await player.playSongList(
                recentSongs,
                startIndex: start < 0 ? 0 : start,
              );
              if (context.mounted) openNowPlaying(context);
            },
          ),
          const SizedBox(height: 16),
        ],
        Padding(
          padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 8),
          child: _SectionLabel(
            label: 'All songs',
            trailing: '${songs.length} · $sortLabel',
          ),
        ),
      ],
    );
  }
}

String _sortLabel(String field, bool ascending) {
  final label = switch (field) {
    'artist' => 'Artist',
    'album' => 'Album',
    'date_added' => 'Date added',
    'duration' => 'Duration',
    _ => 'Title',
  };
  final direction = ascending
      ? (field == 'date_added' || field == 'duration' ? '↑' : 'A–Z')
      : (field == 'date_added' || field == 'duration' ? '↓' : 'Z–A');
  return '$label $direction';
}

class _RecentPlayedStrip extends StatelessWidget {
  final List<Song> songs;
  final int? currentSongId;
  final bool isPlaying;
  final ValueChanged<Song> onPlay;

  const _RecentPlayedStrip({
    required this.songs,
    required this.currentSongId,
    required this.isPlaying,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 148,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: songs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final song = songs[index];
          return _RecentCard(
            song: song,
            isCurrent: currentSongId == song.id,
            isPlaying: isPlaying && currentSongId == song.id,
            onTap: () => onPlay(song),
          );
        },
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  final Song song;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;

  const _RecentCard({
    required this.song,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? _blueBright : _blueLight;

    return PressableScale(
      onTap: onTap,
      pressedScale: 0.96,
      child: SizedBox(
        width: 104,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AlbumArtWidget(
                  albumId: song.albumId,
                  title: song.displayTitle,
                  artist: song.displayArtist,
                  filePath: song.filePath,
                  contentUri: song.contentUri,
                  size: 104,
                  borderRadius: 16,
                ),
                if (isCurrent)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [_blueBright, _blueDeep],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.55),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.35),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(
                        isPlaying
                            ? Icons.graphic_eq_rounded
                            : Icons.music_note_rounded,
                        size: 12,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              song.displayTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
                color: isCurrent ? accent : theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              song.displayArtist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w400,
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.88,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LibrarySongRow extends StatelessWidget {
  final Song song;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onMore;

  const _LibrarySongRow({
    required this.song,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? _blueBright : _blueLight;
    final radius = BorderRadius.circular(14);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2.5),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            color: isCurrent
                ? accent.withValues(alpha: isDark ? 0.13 : 0.08)
                : Colors.transparent,
            borderRadius: radius,
            border: Border.all(
              color: isCurrent
                  ? accent.withValues(alpha: isDark ? 0.22 : 0.18)
                  : Colors.transparent,
              width: 0.8,
            ),
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            onLongPress: onMore,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(9, 7, 5, 7),
              child: Row(
                children: [
                  _LibraryArtwork(
                    song: song,
                    isCurrent: isCurrent,
                    isPlaying: isPlaying,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (isCurrent) ...[
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: accent,
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                song.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: isCurrent
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  letterSpacing: -0.1,
                                  color: isCurrent ? accent : scheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isCurrent
                              ? '${song.displayArtist} · ${song.displayAlbum}'
                              : song.displayArtist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.92,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppHelpers.formatDuration(song.duration),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.78),
                    ),
                  ),
                  const SizedBox(width: 2),
                  IconButton(
                    tooltip: 'Song actions',
                    onPressed: onMore,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 32,
                      height: 36,
                    ),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.more_horiz_rounded,
                      size: 20,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LibraryArtwork extends StatelessWidget {
  final Song song;
  final bool isCurrent;
  final bool isPlaying;

  const _LibraryArtwork({
    required this.song,
    required this.isCurrent,
    required this.isPlaying,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      height: 52,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (isCurrent)
            Positioned(
              left: -3,
              top: -3,
              right: -3,
              bottom: -3,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15),
                  gradient: RadialGradient(
                    colors: [
                      _blueBright.withValues(alpha: 0.2),
                      _blueBright.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          AlbumArtWidget(
            albumId: song.albumId,
            title: song.displayTitle,
            artist: song.displayArtist,
            filePath: song.filePath,
            contentUri: song.contentUri,
            size: 52,
            borderRadius: 12,
          ),
          if (isCurrent)
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [_blueBright, _blueDeep],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.55),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(
                  isPlaying
                      ? Icons.graphic_eq_rounded
                      : Icons.music_note_rounded,
                  size: 11,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LibrarySearchSummary extends StatelessWidget {
  final int count;
  final String query;
  final String sortLabel;

  const _LibrarySearchSummary({
    required this.count,
    required this.query,
    required this.sortLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? _blueBright : _blueLight;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.black.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.05),
          width: 0.7,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.14 : 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.search_rounded, size: 16, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count ${count == 1 ? 'result' : 'results'} for “$query”',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.1,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Sorted by $sortLabel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w400,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  final String? trailing;

  const _SectionLabel({required this.label, this.trailing});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? _blueBright : _blueLight;

    return Row(
      children: [
        Container(
          width: 3,
          height: 11,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.85),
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
    );
  }
}

class _LibraryEmpty extends StatelessWidget {
  final String query;
  final VoidCallback? onScan;

  const _LibraryEmpty({required this.query, this.onScan});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasQuery = query.isNotEmpty;
    final accent = isDark ? _blueBright : _blueDeep;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 132,
                  height: 132,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        accent.withValues(alpha: isDark ? 0.18 : 0.14),
                        accent.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withValues(alpha: isDark ? 0.13 : 0.1),
                    border: Border.all(
                      color: accent.withValues(alpha: isDark ? 0.28 : 0.22),
                      width: 0.8,
                    ),
                  ),
                  child: Icon(
                    hasQuery
                        ? Icons.search_off_rounded
                        : Icons.library_music_rounded,
                    size: 30,
                    color: accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
              hasQuery ? 'No songs for “$query”' : 'Your library is empty',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasQuery
                  ? 'Try a different title, artist, or album.'
                  : 'Scan your device to bring your music into one place.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (!hasQuery && onScan != null) ...[
              const SizedBox(height: 22),
              PressableScale(
                onTap: onScan!,
                pressedScale: 0.96,
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [_blueLight, _blueDarkest],
                    ),
                    borderRadius: BorderRadius.circular(13),
                    boxShadow: [
                      BoxShadow(
                        color: _blueDarkest.withValues(alpha: 0.38),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.refresh_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Scan Library',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

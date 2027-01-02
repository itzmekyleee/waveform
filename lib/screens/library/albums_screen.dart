import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/song_model.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../theme/tokens.dart';
import '../../utils/helpers.dart';
import '../../widgets/album_art.dart';
import '../../widgets/desktop_interaction.dart';
import '../../widgets/desktop_song_list.dart';
import '../../widgets/desktop_workspace.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/pressable_scale.dart';
import '../../widgets/song_action_menu.dart';
import '../../widgets/song_tile.dart';
import '../now_playing_screen.dart';

const _tealBright = Color(0xFF5CC8C4);
const _tealLight = Color(0xFF0F7B78);
const _tealDeep = Color(0xFF0B5E5D);
const _tealDarkest = Color(0xFF073D3C);

class AlbumsScreen extends StatelessWidget {
  final TextEditingController searchQuery;

  const AlbumsScreen({super.key, required this.searchQuery});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final desktop = DesktopWorkspaceScope.isDesktopOf(context);
    final rawQuery = searchQuery.text.trim();
    final query = rawQuery.toLowerCase();

    if (library.isLoading) {
      return const SkeletonLoader(itemCount: 8, itemHeight: 88);
    }

    final albumsMap = <String, List<Song>>{};
    for (final song in library.allSongs) {
      albumsMap.putIfAbsent(song.displayAlbum, () => []).add(song);
    }
    final allAlbums = albumsMap.keys.toList()..sort();
    var albums = allAlbums;
    if (query.isNotEmpty) {
      albums = allAlbums.where((album) {
        if (album.toLowerCase().contains(query)) return true;
        return albumsMap[album]!.any(
          (song) => song.displayArtist.toLowerCase().contains(query),
        );
      }).toList();
    }

    if (albums.isEmpty) {
      return _AlbumsEmpty(query: rawQuery, onScan: () => library.scanLibrary());
    }

    Widget header;
    if (query.isNotEmpty) {
      header = _AlbumSearchSummary(count: albums.length, query: rawQuery);
    } else {
      header = Padding(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
        child: _SectionLabel(label: 'All albums', trailing: '${albums.length}'),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 14.0;
        const horizontalPadding = 16.0;
        final available = constraints.maxWidth - horizontalPadding * 2;
        final columns = (((available + spacing) / (180 + spacing)).floor())
            .clamp(2, 8);
        final cardWidth = (available - (columns - 1) * spacing) / columns;
        final artSize = cardWidth - 20;
        final cardHeight = artSize + 76;

        return CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(child: header),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                horizontalPadding,
                0,
                horizontalPadding,
                80,
              ),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: spacing,
                  mainAxisSpacing: 14,
                  childAspectRatio: cardWidth / cardHeight,
                ),
                delegate: SliverChildBuilderDelegate((context, index) {
                  final albumName = albums[index];
                  final songs = albumsMap[albumName]!;
                  return TweenAnimationBuilder<double>(
                    key: ValueKey('album_anim_$albumName'),
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration: AppHelpers.reduceMotion
                        ? Duration.zero
                        : Duration(milliseconds: 260 + (index % 12) * 22),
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
                    child: _AlbumCard(
                      albumName: albumName,
                      songs: songs,
                      artSize: artSize,
                      desktop: desktop,
                      onTap: () => _openAlbum(context, albumName, songs),
                    ),
                  );
                }, childCount: albums.length),
              ),
            ),
          ],
        );
      },
    );
  }

  void _openAlbum(BuildContext context, String albumName, List<Song> songs) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: AppDuration.page,
        reverseTransitionDuration: AppDuration.page,
        pageBuilder: (_, _, _) =>
            AlbumDetailScreen(albumName: albumName, songs: songs),
        transitionsBuilder: (_, anim, _, child) {
          final curved = CurvedAnimation(
            parent: anim,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }
}

class _AlbumCard extends StatelessWidget {
  final String albumName;
  final List<Song> songs;
  final double artSize;
  final bool desktop;
  final VoidCallback onTap;

  const _AlbumCard({
    required this.albumName,
    required this.songs,
    required this.artSize,
    this.desktop = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (!desktop) {
      return PressableScale(
        onTap: onTap,
        pressedScale: 0.96,
        child: _buildCard(context, hovered: false, focused: false),
      );
    }
    return DesktopHoverRegion(
      onTap: onTap,
      semanticLabel: albumName,
      builder: (context, hovered, focused) =>
          _buildCard(context, hovered: hovered, focused: focused),
    );
  }

  Widget _buildCard(
    BuildContext context, {
    required bool hovered,
    required bool focused,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(18);
    final firstSong = songs.first;
    final artist = firstSong.displayArtist;
    final songCount = songs.length;
    final meta = '$artist · $songCount ${songCount == 1 ? 'song' : 'songs'}';
    final active = hovered || focused;
    final accent = isDark ? _tealBright : _tealLight;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131419) : Colors.white,
          borderRadius: radius,
          border: Border.all(
          color: focused
              ? accent.withValues(alpha: 0.7)
              : active
              ? accent.withValues(alpha: isDark ? 0.34 : 0.3)
              : (isDark
                ? Colors.white.withValues(alpha: 0.07)
                    : Colors.black.withValues(alpha: 0.06)),
          width: focused ? 1.2 : 0.7,
          ),
          boxShadow: [
            BoxShadow(
            color: Colors.black.withValues(
              alpha: isDark ? (active ? 0.42 : 0.32) : (active ? 0.1 : 0.05),
            ),
            blurRadius: active ? 24 : 18,
            offset: Offset(0, active ? 9 : 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            children: [
              if (isDark)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                          Colors.white.withValues(alpha: active ? 0.06 : 0.035),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.55],
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                  children: [
                    Hero(
                      tag: 'album_art_$albumName',
                      child: AlbumArtWidget(
                        albumId: firstSong.albumId,
                        title: albumName,
                        artist: artist,
                        filePath: firstSong.filePath,
                        contentUri: firstSong.contentUri,
                        size: artSize,
                        borderRadius: 13,
                        querySize: 256,
                      ),
                    ),
                      if (desktop)
                        Positioned(
                          right: 7,
                          bottom: 7,
                          child: IgnorePointer(
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 140),
                              opacity: active ? 1 : 0,
                              child: AnimatedScale(
                                duration: const Duration(milliseconds: 140),
                                scale: active ? 1 : 0.85,
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: accent,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.3,
                                        ),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 21,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                    const SizedBox(height: 9),
                    Text(
                      albumName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                      color: active && desktop
                          ? accent
                          : theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w400,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.88,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    );
  }
}

class _AlbumCover extends StatelessWidget {
  final String albumName;
  final Song song;
  final double size;
  final double borderRadius;
  final Color glowColor;
  final String? heroTag;

  const _AlbumCover({
    required this.albumName,
    required this.song,
    required this.size,
    required this.borderRadius,
    required this.glowColor,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget art = AlbumArtWidget(
      albumId: song.albumId,
      title: albumName,
      artist: song.displayArtist,
      filePath: song.filePath,
      contentUri: song.contentUri,
      size: size,
      borderRadius: borderRadius,
      querySize: 512,
    );

    if (heroTag != null) {
      art = Hero(tag: heroTag!, child: art);
    }

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Positioned(
            left: -10,
            top: -10,
            width: size + 20,
            height: size + 20,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(borderRadius + 8),
                  gradient: RadialGradient(
                    colors: [
                      glowColor.withValues(alpha: isDark ? 0.2 : 0.16),
                      glowColor.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.white.withValues(alpha: 0.85),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.16),
                  blurRadius: 16,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: art,
          ),
        ],
      ),
    );
  }
}

class _AlbumSearchSummary extends StatelessWidget {
  final int count;
  final String query;

  const _AlbumSearchSummary({required this.count, required this.query});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            size: 15,
            color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              '$count ${count == 1 ? 'album' : 'albums'} for “$query”',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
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
  final Color? tickColor;

  const _SectionLabel({required this.label, this.trailing, this.tickColor});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tick = tickColor ?? (isDark ? _tealBright : _tealLight);
    return Row(
      children: [
        Container(
          width: 3,
          height: 11,
          decoration: BoxDecoration(
            color: tick.withValues(alpha: 0.85),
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

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool primary;
  final List<Color> primaryGradient;
  final Color shadowColor;
  final Color secondaryText;
  final Color secondaryBorder;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.primary,
    required this.primaryGradient,
    required this.shadowColor,
    required this.secondaryText,
    required this.secondaryBorder,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = primary ? Colors.white : secondaryText;

    final button = Container(
      height: 34,
      alignment: Alignment.center,
      decoration: primary
          ? BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: primaryGradient,
              ),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: shadowColor,
                  blurRadius: 9,
                  offset: const Offset(0, 3),
                ),
              ],
            )
          : BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.075)
                  : Colors.white.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: secondaryBorder, width: 0.8),
            ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );

    return PressableScale(onTap: onTap, pressedScale: 0.96, child: button);
  }
}

class _AlbumsEmpty extends StatelessWidget {
  final String query;
  final VoidCallback onScan;

  const _AlbumsEmpty({required this.query, required this.onScan});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasQuery = query.isNotEmpty;
    final accent = isDark ? _tealBright : _tealDeep;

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
                    hasQuery ? Icons.search_off_rounded : Icons.album_rounded,
                    size: 30,
                    color: accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
              hasQuery ? 'No albums for “$query”' : 'No albums yet',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasQuery
                  ? 'Try a different album or artist name.'
                  : 'Albums will appear once your music library is scanned.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (!hasQuery) ...[
              const SizedBox(height: 22),
              PressableScale(
                onTap: onScan,
                pressedScale: 0.96,
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [_tealDeep, _tealDarkest],
                    ),
                    borderRadius: BorderRadius.circular(13),
                    boxShadow: [
                      BoxShadow(
                        color: _tealDarkest.withValues(alpha: 0.38),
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
                        'Scan library',
                        style: TextStyle(
                          fontSize: 13.5,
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

class AlbumDetailScreen extends StatelessWidget {
  final String albumName;
  final List<Song> songs;

  const AlbumDetailScreen({
    super.key,
    required this.albumName,
    required this.songs,
  });

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final desktop = DesktopWorkspaceScope.isDesktopOf(context);
    final base = AppHelpers.generateArtColor(albumName);
    final accent = isDark
        ? Color.lerp(base, Colors.white, 0.42)!
        : Color.lerp(base, Colors.black, 0.42)!;
    final subtitle = songs.isEmpty
        ? 'No songs'
        : '${songs.first.displayArtist} · ${_formatMeta(songs)}';

    return DesktopDetailScaffold(
      title: albumName,
      subtitle: subtitle,
      body: Selector<PlayerProvider, ({int? songId, bool playing})>(
        selector: (_, p) => (songId: p.currentSong?.id, playing: p.isPlaying),
        builder: (context, playback, _) {
          final currentSongId = playback.songId;
          return ListView.builder(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: EdgeInsets.only(bottom: desktop ? 24 : 90),
            itemCount: songs.length + 2,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    desktop ? 0 : 16,
                    2,
                    desktop ? 0 : 16,
                    6,
                  ),
                  child: _AlbumDetailHero(
                    albumName: albumName,
                    songs: songs,
                    base: base,
                    onPlayAll: songs.isEmpty
                        ? null
                        : () => player.playSongList(songs),
                    onShuffle: songs.isEmpty
                        ? null
                        : () => player.playSongList(songs, shuffle: true),
                  ),
                );
              }
              if (index == 1) {
                final songCount = songs.length;
                if (desktop) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 12, 2),
                          child: _SectionLabel(
                            label: 'Tracks',
                            trailing:
                                '$songCount ${songCount == 1 ? 'song' : 'songs'}',
                            tickColor: accent,
                          ),
                        ),
                        const DesktopSongListHeader(showAlbum: false),
                      ],
                    ),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
                  child: _SectionLabel(
                    label: 'Tracks',
                    trailing: '$songCount ${songCount == 1 ? 'song' : 'songs'}',
                    tickColor: accent,
                  ),
                );
              }

              final songIndex = index - 2;
              final song = songs[songIndex];
              if (desktop) {
                return DesktopSongRow(
                  song: song,
                  index: songIndex,
                  isCurrent: currentSongId == song.id,
                  isPlaying: playback.playing && currentSongId == song.id,
                  accent: accent,
                  showAlbum: false,
                  onTap: () async {
                    await player.playSongList(songs, startIndex: songIndex);
                    if (context.mounted) openNowPlaying(context);
                  },
                  onMore: () => showSongMenu(context, song),
                );
              }
              return TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: AppHelpers.reduceMotion
                    ? Duration.zero
                    : Duration(milliseconds: 260 + (songIndex % 12) * 22),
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
                  index: songIndex + 1,
                  isPlaying: currentSongId == song.id,
                  onTap: () async {
                    await player.playSongList(songs, startIndex: songIndex);
                    if (context.mounted) openNowPlaying(context);
                  },
                  trailing: IconButton(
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
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () => showSongMenu(context, song),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _AlbumDetailHero extends StatelessWidget {
  final String albumName;
  final List<Song> songs;
  final Color base;
  final VoidCallback? onPlayAll;
  final VoidCallback? onShuffle;

  const _AlbumDetailHero({
    required this.albumName,
    required this.songs,
    required this.base,
    this.onPlayAll,
    this.onShuffle,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? Color.lerp(base, Colors.white, 0.42)!
        : Color.lerp(base, Colors.black, 0.42)!;
    final titleColor = isDark
        ? const Color(0xFFFFF9F7)
        : Color.lerp(base, Colors.black, 0.66)!;
    final bodyColor = titleColor.withValues(alpha: 0.68);
    final heroStart = isDark
        ? Color.lerp(base, Colors.black, 0.52)!
        : Color.lerp(base, Colors.white, 0.88)!;
    final heroEnd = isDark
        ? Color.lerp(base, Colors.black, 0.8)!
        : Color.lerp(base, Colors.white, 0.78)!;
    final primaryStart = Color.lerp(base, Colors.black, 0.45)!;
    final primaryEnd = Color.lerp(base, Colors.black, 0.64)!;
    final firstSong = songs.first;
    final artist = firstSong.displayArtist;
    final meta = '$artist · ${_formatMeta(songs)}';

    final cover = _AlbumCover(
                        albumName: albumName,
                        song: firstSong,
                        size: 82,
                        borderRadius: 18,
                        glowColor: base,
                        heroTag: 'album_art_$albumName',
    );
    final info = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'ALBUM',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 2.1,
                                color: accent,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              albumName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 23,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.5,
                                height: 1.06,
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
    );
    final actions = (onPlayAll != null && onShuffle != null)
        ? Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: _ActionButton(
                            icon: Icons.play_arrow_rounded,
                            label: 'Play all',
                            primary: true,
                            primaryGradient: [primaryStart, primaryEnd],
                            shadowColor: base.withValues(alpha: 0.38),
                            secondaryText: isDark ? titleColor : accent,
                            secondaryBorder: isDark
                                ? Colors.white.withValues(alpha: 0.14)
                                : base.withValues(alpha: 0.22),
                            onTap: onPlayAll!,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          flex: 2,
                          child: _ActionButton(
                            icon: Icons.shuffle_rounded,
                            label: 'Shuffle',
                            primary: false,
                            primaryGradient: [primaryStart, primaryEnd],
                            shadowColor: base.withValues(alpha: 0.38),
                            secondaryText: isDark ? titleColor : accent,
                            secondaryBorder: isDark
                                ? Colors.white.withValues(alpha: 0.14)
                                : base.withValues(alpha: 0.22),
                            onTap: onShuffle!,
                          ),
                        ),
                      ],
          )
        : null;

    final card = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [heroStart, heroEnd],
        ),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.28 : 0.24),
          width: 0.8,
                    ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.38)
                : base.withValues(alpha: 0.16),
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
                Icons.album_rounded,
                size: 148,
                color: accent.withValues(alpha: isDark ? 0.08 : 0.1),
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
                      base.withValues(alpha: isDark ? 0.22 : 0.16),
                      base.withValues(alpha: 0),
                  ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(15),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 680;
                  final titleRow = Row(
                    children: [
                      cover,
                      SizedBox(width: wide ? 16 : 14),
                      Expanded(child: info),
                ],
                  );
                  if (wide) {
                    return Row(
                      children: [
                        Expanded(child: titleRow),
                        if (actions != null) ...[
                          const SizedBox(width: 24),
                          SizedBox(width: 300, child: actions),
                        ],
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      titleRow,
                      if (actions != null) ...[
                        const SizedBox(height: 15),
                        actions,
                      ],
                    ],
                  );
                },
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

String _formatMeta(List<Song> songs) {
  if (songs.isEmpty) return 'No songs';
  final total = songs.fold<Duration>(
    Duration.zero,
    (sum, song) => sum + song.duration,
  );
  final count = '${songs.length} ${songs.length == 1 ? 'song' : 'songs'}';
  final duration = _formatTotalDuration(total);
  return '$count · $duration';
}

String _formatTotalDuration(Duration duration) {
  if (duration.inMinutes < 1) return '${duration.inSeconds}s';
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  return hours > 0 ? '${hours}h ${minutes}m' : '$minutes min';
}

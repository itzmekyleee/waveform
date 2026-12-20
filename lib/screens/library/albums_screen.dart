import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/song_model.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../theme/tokens.dart';
import '../../utils/helpers.dart';
import '../../widgets/album_art.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/player_bar.dart';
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
    final player = context.read<PlayerProvider>();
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

    final featuredName = query.isEmpty
        ? _featuredAlbum(albums, albumsMap)
        : null;

    Widget header;
    if (featuredName != null) {
      final featuredSongs = albumsMap[featuredName]!;
      header = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
            child: _FeaturedAlbumCard(
              albumName: featuredName,
              songs: featuredSongs,
              onOpen: () => _openAlbum(context, featuredName, featuredSongs),
              onPlayAll: () => player.playSongList(featuredSongs),
              onShuffle: () =>
                  player.playSongList(featuredSongs, shuffle: true),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: _SectionLabel(
              label: 'All albums',
              trailing: '${albums.length}',
            ),
          ),
        ],
      );
    } else {
      header = _AlbumSearchSummary(count: albums.length, query: rawQuery);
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

String _featuredAlbum(List<String> albums, Map<String, List<Song>> albumsMap) {
  var best = albums.first;
  var bestSongs = albumsMap[best]!;
  var bestLatest = _latestAdded(bestSongs);
  for (final album in albums.skip(1)) {
    final songs = albumsMap[album]!;
    final latest = _latestAdded(songs);
    if (songs.length > bestSongs.length ||
        (songs.length == bestSongs.length && latest.isAfter(bestLatest))) {
      best = album;
      bestSongs = songs;
      bestLatest = latest;
    }
  }
  return best;
}

DateTime _latestAdded(List<Song> songs) {
  var latest = DateTime.fromMillisecondsSinceEpoch(0);
  for (final song in songs) {
    if (song.dateAdded.isAfter(latest)) latest = song.dateAdded;
  }
  return latest;
}

class _AlbumCard extends StatelessWidget {
  final String albumName;
  final List<Song> songs;
  final double artSize;
  final VoidCallback onTap;

  const _AlbumCard({
    required this.albumName,
    required this.songs,
    required this.artSize,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(18);
    final firstSong = songs.first;
    final artist = firstSong.displayArtist;
    final songCount = songs.length;
    final meta = '$artist · $songCount ${songCount == 1 ? 'song' : 'songs'}';

    return PressableScale(
      onTap: onTap,
      pressedScale: 0.96,
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131419) : Colors.white,
          borderRadius: radius,
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : Colors.black.withValues(alpha: 0.06),
            width: 0.7,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.32 : 0.05),
              blurRadius: 18,
              offset: const Offset(0, 6),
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
                            Colors.white.withValues(alpha: 0.035),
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
                    const SizedBox(height: 9),
                    Text(
                      albumName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                        color: theme.colorScheme.onSurface,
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
      ),
    );
  }
}

class _FeaturedAlbumCard extends StatelessWidget {
  final String albumName;
  final List<Song> songs;
  final VoidCallback onOpen;
  final VoidCallback onPlayAll;
  final VoidCallback onShuffle;

  const _FeaturedAlbumCard({
    required this.albumName,
    required this.songs,
    required this.onOpen,
    required this.onPlayAll,
    required this.onShuffle,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark
        ? const Color(0xFFF2FCFB)
        : const Color(0xFF0B3B3A);
    final bodyColor = titleColor.withValues(alpha: 0.68);
    final accent = isDark ? _tealBright : _tealLight;
    final firstSong = songs.first;
    final artist = firstSong.displayArtist;
    final meta = _formatMeta(songs);

    final card = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF0F2D2C), Color(0xFF071413)]
              : const [Color(0xFFF2FCFB), Color(0xFFCDEEEA)],
        ),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.2 : 0.24),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.38)
                : _tealDeep.withValues(alpha: 0.14),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            Positioned(
              right: -28,
              top: -36,
              child: Icon(
                Icons.album_rounded,
                size: 164,
                color: accent.withValues(alpha: isDark ? 0.08 : 0.1),
              ),
            ),
            Positioned(
              right: 26,
              bottom: -70,
              child: Container(
                width: 168,
                height: 168,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      accent.withValues(alpha: isDark ? 0.13 : 0.15),
                      accent.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: isDark ? 0.14 : 0.12),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: accent.withValues(
                              alpha: isDark ? 0.3 : 0.26,
                            ),
                            width: 0.7,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.auto_awesome_rounded,
                              size: 11,
                              color: accent,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'FEATURED ALBUM',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.5,
                                color: accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'View',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: titleColor.withValues(alpha: 0.6),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: titleColor.withValues(alpha: 0.6),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  Row(
                    children: [
                      _FeaturedAlbumArt(
                        albumName: albumName,
                        song: firstSong,
                        accent: accent,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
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
                            const SizedBox(height: 5),
                            Text(
                              artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: bodyColor,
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
                                color: bodyColor.withValues(alpha: 0.86),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: _ActionButton(
                          icon: Icons.play_arrow_rounded,
                          label: 'Play',
                          primary: true,
                          primaryGradient: const [_tealDeep, _tealDarkest],
                          shadowColor: _tealDarkest.withValues(alpha: 0.4),
                          secondaryText: isDark ? titleColor : _tealDeep,
                          secondaryBorder: isDark
                              ? Colors.white.withValues(alpha: 0.14)
                              : _tealDeep.withValues(alpha: 0.2),
                          onTap: onPlayAll,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        flex: 2,
                        child: _ActionButton(
                          icon: Icons.shuffle_rounded,
                          label: 'Shuffle',
                          primary: false,
                          primaryGradient: const [_tealDeep, _tealDarkest],
                          shadowColor: _tealDarkest.withValues(alpha: 0.4),
                          secondaryText: isDark ? titleColor : _tealDeep,
                          secondaryBorder: isDark
                              ? Colors.white.withValues(alpha: 0.14)
                              : _tealDeep.withValues(alpha: 0.2),
                          onTap: onShuffle,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return TweenAnimationBuilder<double>(
      key: const ValueKey('featured_album'),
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
      child: PressableScale(onTap: onOpen, pressedScale: 0.985, child: card),
    );
  }
}

class _FeaturedAlbumArt extends StatelessWidget {
  final String albumName;
  final Song song;
  final Color accent;

  const _FeaturedAlbumArt({
    required this.albumName,
    required this.song,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final base = AppHelpers.generateArtColor(albumName);
    final labelColor = Color.lerp(base, Colors.white, 0.2)!;

    return SizedBox(
      width: 120,
      height: 82,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 46,
            top: 5,
            child: Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.14),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.42),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipOval(
                child: CustomPaint(
                  painter: _VinylDiscPainter(labelColor: labelColor),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            child: _AlbumCover(
              albumName: albumName,
              song: song,
              size: 82,
              borderRadius: 17,
              glowColor: accent,
              heroTag: null,
            ),
          ),
        ],
      ),
    );
  }
}

class _VinylDiscPainter extends CustomPainter {
  final Color labelColor;

  const _VinylDiscPainter({required this.labelColor});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final rect = Offset.zero & size;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2C3037), Color(0xFF0A0B0E)],
        ).createShader(rect),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.16),
            Colors.transparent,
            Colors.white.withValues(alpha: 0.05),
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect),
    );

    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = Colors.white.withValues(alpha: 0.1);
    for (final t in const [0.88, 0.8, 0.72, 0.64, 0.56]) {
      canvas.drawCircle(center, radius * t, groove);
    }

    final labelRadius = radius * 0.32;
    canvas.drawCircle(center, labelRadius, Paint()..color = labelColor);
    canvas.drawCircle(
      center,
      labelRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withValues(alpha: 0.35),
    );
    canvas.drawCircle(
      center,
      labelRadius * 0.58,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6
        ..color = Colors.black.withValues(alpha: 0.22),
    );
    canvas.drawCircle(
      center,
      radius * 0.09,
      Paint()..color = const Color(0xFF090A0C),
    );
    canvas.drawCircle(
      center,
      radius * 0.09,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.white.withValues(alpha: 0.28),
    );
  }

  @override
  bool shouldRepaint(covariant _VinylDiscPainter oldDelegate) {
    return oldDelegate.labelColor != labelColor;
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
      height: 40,
      alignment: Alignment.center,
      decoration: primary
          ? BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: primaryGradient,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: shadowColor,
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            )
          : BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.075)
                  : Colors.white.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: secondaryBorder, width: 0.8),
            ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.1,
              color: fg,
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
    final base = AppHelpers.generateArtColor(albumName);
    final accent = isDark
        ? Color.lerp(base, Colors.white, 0.42)!
        : Color.lerp(base, Colors.black, 0.42)!;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 48,
        leading: const BackButton(),
      ),
      bottomNavigationBar: const SafeArea(child: PlayerBar()),
      body: Selector<PlayerProvider, int?>(
        selector: (_, p) => p.currentSong?.id,
        builder: (context, currentSongId, _) {
          return ListView.builder(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: const EdgeInsets.only(bottom: 90),
            itemCount: songs.length + 2,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _AlbumCover(
                        albumName: albumName,
                        song: firstSong,
                        size: 82,
                        borderRadius: 18,
                        glowColor: base,
                        heroTag: 'album_art_$albumName',
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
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

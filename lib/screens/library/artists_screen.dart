import 'dart:math' as math;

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

const _amberBright = Color(0xFFF0C56A);
const _amberLight = Color(0xFF9A620E);
const _amberDeep = Color(0xFF8F5A0C);
const _amberDarkest = Color(0xFF6B3D05);

class ArtistsScreen extends StatelessWidget {
  final TextEditingController searchQuery;

  const ArtistsScreen({super.key, required this.searchQuery});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final player = context.read<PlayerProvider>();
    final rawQuery = searchQuery.text.trim();
    final query = rawQuery.toLowerCase();

    if (library.isLoading) {
      return const SkeletonLoader(itemCount: 8, itemHeight: 88);
    }

    final songMap = <String, List<Song>>{};
    for (final song in library.allSongs) {
      songMap.putIfAbsent(song.displayArtist, () => []).add(song);
    }

    final allArtists = library.artists;
    var artists = allArtists;
    if (query.isNotEmpty) {
      artists = allArtists
          .where((a) => a.toLowerCase().contains(query))
          .toList();
    }

    if (artists.isEmpty) {
      return _ArtistsEmpty(
        query: rawQuery,
        onScan: () => library.scanLibrary(),
      );
    }

    final featuredName = query.isEmpty
        ? _featuredArtist(artists, songMap)
        : null;

    Widget? header;
    if (query.isNotEmpty) {
      header = _ArtistSearchSummary(count: artists.length, query: rawQuery);
    } else {
      final featuredSongs = songMap[featuredName] ?? const <Song>[];
      header = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
            child: _FeaturedArtistCard(
              artistName: featuredName!,
              songs: featuredSongs,
              onOpen: () => _openArtist(context, featuredName, featuredSongs),
              onPlayAll: () => player.playSongList(featuredSongs),
              onShuffle: () =>
                  player.playSongList(featuredSongs, shuffle: true),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: _SectionLabel(
              label: 'All artists',
              trailing: '${artists.length}',
            ),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 14.0;
        const horizontalPadding = 16.0;
        final available = constraints.maxWidth - horizontalPadding * 2;
        final columns = (((available + spacing) / (170 + spacing)).floor())
            .clamp(2, 8);
        final cardWidth = (available - (columns - 1) * spacing) / columns;
        final artSize = math.min(cardWidth - 42, 130.0);
        final cardHeight = artSize + 66;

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
                  final artistName = artists[index];
                  final songs = songMap[artistName] ?? const <Song>[];
                  return TweenAnimationBuilder<double>(
                    key: ValueKey('artist_anim_$artistName'),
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
                    child: _ArtistCard(
                      artistName: artistName,
                      songs: songs,
                      artSize: artSize,
                      onTap: () => _openArtist(context, artistName, songs),
                    ),
                  );
                }, childCount: artists.length),
              ),
            ),
          ],
        );
      },
    );
  }

  void _openArtist(BuildContext context, String artistName, List<Song> songs) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: AppDuration.page,
        reverseTransitionDuration: AppDuration.page,
        pageBuilder: (_, _, _) =>
            ArtistDetailScreen(artistName: artistName, songs: songs),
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

String _featuredArtist(List<String> artists, Map<String, List<Song>> songMap) {
  var best = artists.first;
  var bestCount = songMap[best]?.length ?? 0;
  for (final artist in artists.skip(1)) {
    final count = songMap[artist]?.length ?? 0;
    if (count > bestCount) {
      best = artist;
      bestCount = count;
    }
  }
  return best;
}

class _ArtistCard extends StatelessWidget {
  final String artistName;
  final List<Song> songs;
  final double artSize;
  final VoidCallback onTap;

  const _ArtistCard({
    required this.artistName,
    required this.songs,
    required this.artSize,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final firstSong = songs.isNotEmpty ? songs.first : null;
    final songCount = songs.length;
    final albumCount = songs.map((s) => s.displayAlbum).toSet().length;
    final songLabel = '$songCount ${songCount == 1 ? 'song' : 'songs'}';
    final albumLabel = '$albumCount ${albumCount == 1 ? 'album' : 'albums'}';
    final radius = BorderRadius.circular(20);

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
                  children: [
                    Expanded(
                      child: Center(
                        child: _ArtistAvatar(
                          size: artSize,
                          artistName: artistName,
                          song: firstSong,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      artistName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$songLabel · $albumLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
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

class _ArtistAvatar extends StatelessWidget {
  final double size;
  final String artistName;
  final Song? song;
  final Color? glowColor;

  const _ArtistAvatar({
    required this.size,
    required this.artistName,
    this.song,
    this.glowColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glow = glowColor ?? _amberBright;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Positioned(
            left: -8,
            top: -8,
            width: size + 16,
            height: size + 16,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      glow.withValues(alpha: isDark ? 0.18 : 0.14),
                      glow.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.85),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.38 : 0.14),
                  blurRadius: 16,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: ClipOval(
              child: AlbumArtWidget(
                albumId: song?.albumId,
                title: artistName,
                artist: artistName,
                filePath: song?.filePath,
                contentUri: song?.contentUri,
                size: size,
                borderRadius: size / 2,
                querySize: 256,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeaturedArtistCard extends StatelessWidget {
  final String artistName;
  final List<Song> songs;
  final VoidCallback onOpen;
  final VoidCallback onPlayAll;
  final VoidCallback onShuffle;

  const _FeaturedArtistCard({
    required this.artistName,
    required this.songs,
    required this.onOpen,
    required this.onPlayAll,
    required this.onShuffle,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark
        ? const Color(0xFFFFF7E6)
        : const Color(0xFF3A2708);
    final bodyColor = titleColor.withValues(alpha: 0.68);
    final accent = isDark ? _amberBright : _amberLight;
    final firstSong = songs.isNotEmpty ? songs.first : null;
    final songCount = songs.length;
    final albumCount = songs.map((s) => s.displayAlbum).toSet().length;
    final total = songs.fold<Duration>(
      Duration.zero,
      (sum, song) => sum + song.duration,
    );
    final durationLabel = total.inHours > 0
        ? '${total.inHours}h ${total.inMinutes.remainder(60)}m'
        : total.inMinutes < 1
        ? '${total.inSeconds}s'
        : '${total.inMinutes} min';
    final meta =
        '$songCount ${songCount == 1 ? 'song' : 'songs'} · '
        '$albumCount ${albumCount == 1 ? 'album' : 'albums'} · '
        '$durationLabel';

    final card = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF332813), Color(0xFF15100A)]
              : const [Color(0xFFFFFAEF), Color(0xFFF7E2B9)],
        ),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.2 : 0.24),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.38)
                : _amberDeep.withValues(alpha: 0.14),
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
                Icons.mic_rounded,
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
                              'FEATURED ARTIST',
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
                      _ArtistAvatar(
                        size: 88,
                        artistName: artistName,
                        song: firstSong,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              artistName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 25,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.6,
                                height: 1.05,
                                color: titleColor,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              meta,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                height: 1.3,
                                color: bodyColor,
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
                        child: _HeroActionButton(
                          icon: Icons.play_arrow_rounded,
                          label: 'Play',
                          primary: true,
                          primaryGradient: const [_amberDeep, _amberDarkest],
                          shadowColor: _amberDarkest.withValues(alpha: 0.4),
                          secondaryText: isDark ? titleColor : _amberDeep,
                          secondaryBorder: isDark
                              ? Colors.white.withValues(alpha: 0.14)
                              : _amberDeep.withValues(alpha: 0.2),
                          onTap: onPlayAll,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        flex: 2,
                        child: _HeroActionButton(
                          icon: Icons.shuffle_rounded,
                          label: 'Shuffle',
                          primary: false,
                          primaryGradient: const [_amberDeep, _amberDarkest],
                          shadowColor: _amberDarkest.withValues(alpha: 0.4),
                          secondaryText: isDark ? titleColor : _amberDeep,
                          secondaryBorder: isDark
                              ? Colors.white.withValues(alpha: 0.14)
                              : _amberDeep.withValues(alpha: 0.2),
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
      key: const ValueKey('featured_artist'),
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

class _ArtistSearchSummary extends StatelessWidget {
  final int count;
  final String query;

  const _ArtistSearchSummary({required this.count, required this.query});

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
              '$count ${count == 1 ? 'artist' : 'artists'} for “$query”',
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
    final tick = tickColor ?? (isDark ? _amberBright : _amberLight);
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

class _HeroActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool primary;
  final List<Color> primaryGradient;
  final Color shadowColor;
  final Color secondaryText;
  final Color secondaryBorder;
  final VoidCallback onTap;

  const _HeroActionButton({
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

class _ArtistsEmpty extends StatelessWidget {
  final String query;
  final VoidCallback onScan;

  const _ArtistsEmpty({required this.query, required this.onScan});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasQuery = query.isNotEmpty;
    final accent = isDark ? _amberBright : _amberDeep;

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
                        : Icons.mic_none_rounded,
                    size: 30,
                    color: accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
              hasQuery ? 'No artists for “$query”' : 'No artists yet',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasQuery
                  ? 'Try a different name or spelling.'
                  : 'Artists will appear once your music library is scanned.',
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
                      colors: [_amberDeep, _amberDarkest],
                    ),
                    borderRadius: BorderRadius.circular(13),
                    boxShadow: [
                      BoxShadow(
                        color: _amberDarkest.withValues(alpha: 0.38),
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

class ArtistDetailScreen extends StatelessWidget {
  final String artistName;
  final List<Song> songs;

  const ArtistDetailScreen({
    super.key,
    required this.artistName,
    required this.songs,
  });

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = AppHelpers.generateArtColor(artistName);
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
                  child: _ArtistDetailHero(
                    artistName: artistName,
                    songs: songs,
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

class _ArtistDetailHero extends StatelessWidget {
  final String artistName;
  final List<Song> songs;
  final VoidCallback? onPlayAll;
  final VoidCallback? onShuffle;

  const _ArtistDetailHero({
    required this.artistName,
    required this.songs,
    this.onPlayAll,
    this.onShuffle,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = AppHelpers.generateArtColor(artistName);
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
    final firstSong = songs.isNotEmpty ? songs.first : null;
    final songCount = songs.length;
    final albumCount = songs.map((s) => s.displayAlbum).toSet().length;
    final meta =
        '$songCount ${songCount == 1 ? 'song' : 'songs'} · '
        '$albumCount ${albumCount == 1 ? 'album' : 'albums'}';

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
                Icons.mic_rounded,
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
                      _ArtistAvatar(
                        size: 82,
                        artistName: artistName,
                        song: firstSong,
                        glowColor: base,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'ARTIST',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 2.1,
                                color: accent,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              artistName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 24,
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
                          child: _HeroActionButton(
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
                          child: _HeroActionButton(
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

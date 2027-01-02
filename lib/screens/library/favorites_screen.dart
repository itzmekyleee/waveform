import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/song_model.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../utils/helpers.dart';
import '../../widgets/album_art.dart';
import '../../widgets/desktop_song_list.dart';
import '../../widgets/desktop_workspace.dart';
import '../../widgets/pressable_scale.dart';
import '../../widgets/song_action_menu.dart';
import '../../widgets/song_tile.dart';
import '../now_playing_screen.dart';

const _rose = Color(0xFFFF5D8F);
const _roseDeep = Color(0xFFD6336C);

class FavoritesScreen extends StatelessWidget {
  final TextEditingController searchQuery;

  const FavoritesScreen({super.key, required this.searchQuery});

  @override
  Widget build(BuildContext context) {
    final playlistProvider = context.watch<PlaylistProvider>();
    final player = context.read<PlayerProvider>();
    final desktop = DesktopWorkspaceScope.isDesktopOf(context);
    final rawQuery = searchQuery.text.trim();
    final query = rawQuery.toLowerCase();

    final allFavorites = playlistProvider.getFavoriteSongs();
    if (allFavorites.isEmpty) {
      return const _FavoritesEmpty();
    }

    final favorites = query.isEmpty
        ? allFavorites
        : allFavorites
              .where(
                (s) =>
                    s.displayTitle.toLowerCase().contains(query) ||
                    s.displayArtist.toLowerCase().contains(query),
              )
              .toList();

    if (favorites.isEmpty) {
      return _FavoritesEmpty(searching: true, query: rawQuery);
    }

    final accent = Theme.of(context).brightness == Brightness.dark
        ? _rose
        : _roseDeep;

    return Selector<PlayerProvider, ({int? songId, bool playing})>(
      selector: (_, p) => (songId: p.currentSong?.id, playing: p.isPlaying),
      builder: (context, playback, _) {
        final currentSongId = playback.songId;
        return ListView.builder(
          padding: EdgeInsets.only(top: 2, bottom: desktop ? 24 : 80),
          itemCount: favorites.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              final hero = Padding(
                padding: EdgeInsets.fromLTRB(
                  desktop ? 0 : 16,
                  2,
                  desktop ? 0 : 16,
                  10,
                ),
                child: query.isEmpty
                    ? _FavoritesHero(
                        songs: allFavorites,
                        onPlayAll: () => player.playSongList(allFavorites),
                        onShuffle: () =>
                            player.playSongList(allFavorites, shuffle: true),
                      )
                    : _SearchSummary(count: favorites.length, query: rawQuery),
              );
              if (!desktop) return hero;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  hero,
                  const DesktopSongListHeader(trailingWidth: 76),
                ],
              );
            }

            final song = favorites[index - 1];
            final isCurrent = currentSongId == song.id;
            void onTap() async {
              await player.playSongList(favorites, startIndex: index - 1);
              if (context.mounted) openNowPlaying(context);
            }

            if (desktop) {
              return DesktopSongRow(
                song: song,
                index: index - 1,
                isCurrent: isCurrent,
                isPlaying: isCurrent && playback.playing,
                accent: accent,
                onTap: onTap,
                onMore: () => showSongMenu(context, song),
                trailingActions: [
                  _FavoriteButton(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      playlistProvider.toggleFavorite(song.id);
                    },
                  ),
                ],
              );
            }

            return TweenAnimationBuilder<double>(
              key: ValueKey('favorite_anim_${song.id}'),
              tween: Tween(begin: 0.0, end: 1.0),
              duration: AppHelpers.reduceMotion
                  ? Duration.zero
                  : Duration(milliseconds: 260 + (index % 12) * 25),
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
              child: SongTile(
                song: song,
                index: index,
                isPlaying: isCurrent,
                onTap: onTap,
                trailing: _FavoriteButton(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    playlistProvider.toggleFavorite(song.id);
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _FavoritesHero extends StatelessWidget {
  final List<Song> songs;
  final VoidCallback onPlayAll;
  final VoidCallback onShuffle;

  const _FavoritesHero({
    required this.songs,
    required this.onPlayAll,
    required this.onShuffle,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark
        ? const Color(0xFFFFF2F6)
        : const Color(0xFF3D0C21);
    final bodyColor = titleColor.withValues(alpha: 0.66);

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'YOUR COLLECTION',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 2.1,
            color: isDark ? _rose.withValues(alpha: 0.9) : _roseDeep,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Favorites',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            height: 1.0,
            color: titleColor,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          _collectionMeta(songs),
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
    final actions = Row(
      children: [
        Expanded(
          flex: 3,
          child: _HeroButton(
            icon: Icons.play_arrow_rounded,
            label: 'Play all',
            primary: true,
            onTap: onPlayAll,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          flex: 2,
          child: _HeroButton(
            icon: Icons.shuffle_rounded,
            label: 'Shuffle',
            primary: false,
            onTap: onShuffle,
          ),
        ),
      ],
    );

    final card = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF2C101D), Color(0xFF160A11)]
              : const [Color(0xFFFFF4F8), Color(0xFFFFE1EB)],
        ),
        border: Border.all(
          color: _rose.withValues(alpha: isDark ? 0.16 : 0.2),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.35)
                : _rose.withValues(alpha: 0.12),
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
                Icons.favorite_rounded,
                size: 148,
                color: _rose.withValues(alpha: isDark ? 0.07 : 0.09),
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
                      _rose.withValues(alpha: isDark ? 0.1 : 0.12),
                      _rose.withValues(alpha: 0),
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
                      _FavoritesMosaic(songs: songs),
                      SizedBox(width: wide ? 16 : 14),
                      Expanded(child: info),
                    ],
                  );
                  if (wide) {
                    return Row(
                    children: [
                        Expanded(child: titleRow),
                        const SizedBox(width: 24),
                        SizedBox(width: 300, child: actions),
                ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [titleRow, const SizedBox(height: 15), actions],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    return TweenAnimationBuilder<double>(
      key: const ValueKey('favorites_hero'),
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

  String _collectionMeta(List<Song> songs) {
    final total = songs.fold<Duration>(
      Duration.zero,
      (sum, song) => sum + song.duration,
    );
    final songsLabel = songs.length == 1 ? '1 song' : '${songs.length} songs';
    if (total.inMinutes < 1) return songsLabel;

    final hours = total.inHours;
    final minutes = total.inMinutes.remainder(60);
    final durationLabel = hours > 0 ? '${hours}h ${minutes}m' : '$minutes min';
    return '$songsLabel · $durationLabel';
  }
}

class _FavoritesMosaic extends StatelessWidget {
  final List<Song> songs;

  const _FavoritesMosaic({required this.songs});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 78,
      height: 78,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.16),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ColoredBox(
          color: _rose.withValues(alpha: 0.16),
          child: Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Expanded(child: _cell(0)),
                    const SizedBox(width: 1),
                    Expanded(child: _cell(1)),
                  ],
                ),
              ),
              const SizedBox(height: 1),
              Expanded(
                child: Row(
                  children: [
                    Expanded(child: _cell(2)),
                    const SizedBox(width: 1),
                    Expanded(child: _cell(3)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cell(int index) {
    if (index >= songs.length) {
      return ColoredBox(
        color: _rose.withValues(alpha: 0.16),
        child: Center(
          child: Icon(
            Icons.favorite_rounded,
            size: 12,
            color: Colors.white.withValues(alpha: 0.4),
          ),
        ),
      );
    }

    final song = songs[index];
    return AlbumArtWidget(
      albumId: song.albumId,
      title: song.displayTitle,
      artist: song.displayArtist,
      filePath: song.filePath,
      contentUri: song.contentUri,
      size: 38.5,
      borderRadius: 0,
      querySize: 128,
    );
  }
}

class _HeroButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool primary;
  final VoidCallback onTap;

  const _HeroButton({
    required this.icon,
    required this.label,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final child = Container(
      height: 40,
      alignment: Alignment.center,
      decoration: primary
          ? BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_roseDeep, Color(0xFFAE2155)],
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: _roseDeep.withValues(alpha: 0.35),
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
                    : _roseDeep.withValues(alpha: 0.16),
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
                : (isDark ? const Color(0xFFFFF2F6) : _roseDeep),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
                color: primary
                    ? Colors.white
                    : (isDark ? const Color(0xFFFFF2F6) : _roseDeep),
              ),
            ),
          ),
        ],
      ),
    );

    return PressableScale(onTap: onTap, pressedScale: 0.96, child: child);
  }
}

class _FavoriteButton extends StatelessWidget {
  final VoidCallback onTap;

  const _FavoriteButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Semantics(
      button: true,
      label: 'Remove from favorites',
      child: PressableScale(
        onTap: onTap,
        pressedScale: 0.85,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _rose.withValues(alpha: isDark ? 0.14 : 0.1),
            border: Border.all(
              color: _rose.withValues(alpha: isDark ? 0.24 : 0.18),
              width: 0.6,
            ),
          ),
          child: Icon(
            Icons.favorite_rounded,
            size: 17,
            color: isDark ? const Color(0xFFFF8FB0) : _roseDeep,
          ),
        ),
      ),
    );
  }
}

class _SearchSummary extends StatelessWidget {
  final int count;
  final String query;

  const _SearchSummary({required this.count, required this.query});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            size: 15,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              '$count ${count == 1 ? 'result' : 'results'} for “$query”',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FavoritesEmpty extends StatelessWidget {
  final bool searching;
  final String? query;

  const _FavoritesEmpty({this.searching = false, this.query});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = searching
        ? 'No matches for “${query ?? ''}”'
        : 'No favorites yet';
    final subtitle = searching
        ? 'Try a different title or artist.'
        : 'Tap the heart on any song and it will be collected here.';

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
                        _rose.withValues(alpha: 0.18),
                        _rose.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _rose.withValues(alpha: 0.12),
                    border: Border.all(
                      color: _rose.withValues(alpha: 0.26),
                      width: 0.8,
                    ),
                  ),
                  child: Icon(
                    searching
                        ? Icons.search_off_rounded
                        : Icons.favorite_rounded,
                    size: 30,
                    color: _rose,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

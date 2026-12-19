import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/playlist_model.dart';
import '../../models/smart_playlist.dart';
import '../../models/song_model.dart';
import '../../providers/library_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/playlist_cover.dart';
import '../../widgets/playlist_dialogs.dart';
import '../../widgets/pressable_scale.dart';
import 'playlist_detail_screen.dart';

class PlaylistsScreen extends StatelessWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final playlistProvider = context.watch<PlaylistProvider>();
    final library = context.watch<LibraryProvider>();
    final playlists = playlistProvider.playlists;
    final songById = {for (final s in library.allSongs) s.id: s};

    List<Song> songsFor(Playlist playlist) => [
      for (final id in playlist.songIds)
        if (songById[id] != null) songById[id]!,
    ];

    return Column(
      children: [
        if (playlists.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _GradientButton(
                  icon: Icons.add_rounded,
                  label: 'New playlist',
                  onTap: () => _createPlaylist(context, playlistProvider),
                ),
              ],
            ),
          ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.only(bottom: 80),
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            buildDefaultDragHandles: false,
            onReorderItem: (oldIndex, newIndex) {
              playlistProvider.reorderPlaylists(oldIndex, newIndex);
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
            header: _buildHeader(
              context,
              theme,
              playlistProvider,
              library,
              playlists.isNotEmpty,
            ),
            footer: playlists.isEmpty
                ? _EmptyPlaylists(
                    onCreate: () => _createPlaylist(context, playlistProvider),
                  )
                : const SizedBox(height: 8),
            itemCount: playlists.length,
            itemBuilder: (context, index) {
              final playlist = playlists[index];
              return _buildPlaylistCard(
                context,
                theme,
                playlist,
                songsFor(playlist),
                index,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(
    BuildContext context,
    ThemeData theme,
    PlaylistProvider playlistProvider,
    LibraryProvider library,
    bool hasPlaylists,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        _SectionLabel(
          label: 'Smart mixes',
          trailing: '${SmartPlaylist.all.length}',
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 122,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: SmartPlaylist.all.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final smart = SmartPlaylist.all[index];
              return _SmartPlaylistCard(
                smart: smart,
                onTap: () {
                  final songs = playlistProvider.getSmartPlaylistSongs(
                    smart.type,
                    library.allSongs,
                  );
                  _pushPage(
                    context,
                    SmartPlaylistDetailScreen(smart: smart, songs: songs),
                  );
                },
              );
            },
          ),
        ),
        const SizedBox(height: 18),
        if (hasPlaylists) ...[
          _SectionLabel(label: 'My playlists'),
          const SizedBox(height: 4),
        ],
      ],
    );
  }

  Widget _buildPlaylistCard(
    BuildContext context,
    ThemeData theme,
    Playlist playlist,
    List<Song> songs,
    int index,
  ) {
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(18);
    final total = songs.fold<Duration>(
      Duration.zero,
      (sum, song) => sum + song.duration,
    );
    final count = songs.length;
    final meta = count == 0
        ? 'No songs yet'
        : '${count == 1 ? '1 song' : '$count songs'} · '
              '${_formatTotalDuration(total)}';

    return Padding(
      key: ValueKey(playlist.id),
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Ink(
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
          child: InkWell(
            borderRadius: radius,
            onTap: () => _pushPage(
              context,
              PlaylistDetailScreen(playlistId: playlist.id),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
              child: Row(
                children: [
                  PlaylistCover(
                    songs: songs,
                    size: 54,
                    borderRadius: 14,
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
                          playlist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.15,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.9),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
                      child: Icon(
                        Icons.drag_handle_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.72,
                        ),
                      ),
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

  Future<void> _createPlaylist(
    BuildContext context,
    PlaylistProvider provider,
  ) async {
    final created = await showCreatePlaylistDialog(context, provider);
    if (created != null && context.mounted) {
      showAppToast(
        context,
        'Created “${created.name}”',
        icon: Icons.playlist_add_check_rounded,
        severity: ToastSeverity.success,
      );
    }
  }

  void _pushPage(BuildContext context, Widget page) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: AppDuration.page,
        reverseTransitionDuration: AppDuration.page,
        pageBuilder: (_, _, _) => page,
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

class _SectionLabel extends StatelessWidget {
  final String label;
  final String? trailing;

  const _SectionLabel({required this.label, this.trailing});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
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

class _SmartPlaylistCard extends StatelessWidget {
  final SmartPlaylist smart;
  final VoidCallback onTap;

  const _SmartPlaylistCard({required this.smart, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final gradient = smartPlaylistGradient(smart.type);
    final radius = BorderRadius.circular(18);

    return PressableScale(
      onTap: onTap,
      pressedScale: 0.96,
      child: Container(
        width: 138,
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
              color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            children: [
              Positioned(
                right: -20,
                top: -24,
                child: Container(
                  width: 86,
                  height: 86,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        gradient.first.withValues(alpha: isDark ? 0.22 : 0.16),
                        gradient.first.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: gradient,
                        ),
                        borderRadius: BorderRadius.circular(11),
                        boxShadow: [
                          BoxShadow(
                            color: gradient.last.withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Icon(smart.icon, size: 18, color: Colors.white),
                    ),
                    const Spacer(),
                    Text(
                      smart.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      smart.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        height: 1.28,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.85,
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

class _GradientButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool expanded;

  const _GradientButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.expanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final button = PressableScale(
      onTap: onTap,
      pressedScale: 0.96,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF3D4F8F), Color(0xFF2B3A67)],
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF2B3A67).withValues(alpha: 0.35),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: Colors.white),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );

    return expanded ? SizedBox(width: double.infinity, child: button) : button;
  }
}

class _EmptyPlaylists extends StatelessWidget {
  final VoidCallback onCreate;

  const _EmptyPlaylists({required this.onCreate});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [Color(0xFF141A2E), Color(0xFF0B0E18)]
                : const [Color(0xFFF7F9FF), Color(0xFFE8EDFB)],
          ),
          border: Border.all(
            color: kPlaylistIndigoStart.withValues(alpha: isDark ? 0.18 : 0.2),
            width: 0.8,
          ),
        ),
        child: Column(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        kPlaylistIndigoStart.withValues(
                          alpha: isDark ? 0.22 : 0.16,
                        ),
                        kPlaylistIndigoStart.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
                Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [kPlaylistIndigoStart, kPlaylistIndigoEnd],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: kPlaylistIndigoEnd.withValues(alpha: 0.4),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.queue_music_rounded,
                    size: 28,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Start a collection',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Group songs into playlists for moods, road trips, and '
              'everything in between.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            _GradientButton(
              icon: Icons.add_rounded,
              label: 'New playlist',
              expanded: true,
              onTap: onCreate,
            ),
          ],
        ),
      ),
    );
  }
}

String _formatTotalDuration(Duration duration) {
  if (duration.inMinutes < 1) return '${duration.inSeconds}s';
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  return hours > 0 ? '${hours}h ${minutes}m' : '$minutes min';
}

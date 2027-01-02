import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/playlist_model.dart';
import '../../models/smart_playlist.dart';
import '../../models/song_model.dart';
import '../../providers/library_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/desktop_interaction.dart';
import '../../widgets/desktop_workspace.dart';
import '../../widgets/playlist_cover.dart';
import '../../widgets/playlist_dialogs.dart';
import '../../widgets/pressable_scale.dart';
import 'playlist_detail_screen.dart';

class PlaylistsScreen extends StatelessWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final desktop = DesktopWorkspaceScope.isDesktopOf(context);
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
                _PrimaryActionButton(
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
              desktop,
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
                desktop,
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
    bool desktop,
  ) {
    void openSmart(SmartPlaylist smart) {
      final songs = playlistProvider.getSmartPlaylistSongs(
        smart.type,
        library.allSongs,
      );
      _pushPage(context, SmartPlaylistDetailScreen(smart: smart, songs: songs));
    }

    Widget smartMixes;
    if (desktop) {
      smartMixes = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 12.0;
            const minWidth = 152.0;
            final count = SmartPlaylist.all.length;
            final columns =
                ((constraints.maxWidth + spacing) / (minWidth + spacing))
                    .floor()
                    .clamp(1, count);
            final cardWidth =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
      children: [
                for (final smart in SmartPlaylist.all)
        SizedBox(
                    width: cardWidth,
                    height: 122,
                    child: _SmartPlaylistCard(
                      smart: smart,
                      desktop: true,
                      onTap: () => openSmart(smart),
                    ),
                  ),
              ],
            );
          },
        ),
      );
    } else {
      smartMixes = SizedBox(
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
              onTap: () => openSmart(smart),
              );
            },
          ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        _SectionLabel(
          label: 'Smart mixes',
          trailing: '${SmartPlaylist.all.length}',
        ),
        const SizedBox(height: 8),
        smartMixes,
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
    bool desktop,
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
    final accent = theme.colorScheme.primary;

    void open() =>
        _pushPage(context, PlaylistDetailScreen(playlistId: playlist.id));

    Widget content({
      required bool hovered,
      required bool focused,
      required bool decorated,
    }) {
      final active = hovered || focused;
      final body = Padding(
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
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.9,
                      ),
                          ),
                        ),
                      ],
                    ),
                  ),
            if (desktop && active)
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: accent.withValues(alpha: 0.8),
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
                    alpha: desktop ? 0.52 : 0.72,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      );

      if (!decorated) return body;
      return AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: isDark
              ? (active ? const Color(0xFF191A20) : const Color(0xFF131419))
              : Colors.white,
          borderRadius: radius,
          border: Border.all(
            color: focused
                ? accent.withValues(alpha: 0.65)
                : active
                ? accent.withValues(alpha: isDark ? 0.32 : 0.24)
                : (isDark
                      ? Colors.white.withValues(alpha: 0.07)
                      : Colors.black.withValues(alpha: 0.06)),
            width: focused ? 1.2 : 0.7,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: isDark ? (active ? 0.38 : 0.32) : (active ? 0.09 : 0.05),
              ),
              blurRadius: active ? 22 : 18,
              offset: Offset(0, active ? 8 : 6),
            ),
          ],
        ),
        child: body,
      );
    }

    return Padding(
      key: ValueKey(playlist.id),
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
      child: desktop
          ? DesktopHoverRegion(
              onTap: open,
              semanticLabel: playlist.name,
              builder: (context, hovered, focused) =>
                  content(hovered: hovered, focused: focused, decorated: true),
            )
          : Material(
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
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.32 : 0.05,
                      ),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: InkWell(
                  borderRadius: radius,
                  onTap: open,
                  child: content(
                    hovered: false,
                    focused: false,
                    decorated: false,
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
  final bool desktop;

  const _SmartPlaylistCard({
    required this.smart,
    required this.onTap,
    this.desktop = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!desktop) {
      return PressableScale(
        onTap: onTap,
        pressedScale: 0.96,
        child: SizedBox(
          width: 138,
          child: _buildCard(context, hovered: false, focused: false),
        ),
      );
    }
    return DesktopHoverRegion(
      onTap: onTap,
      semanticLabel: smart.name,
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
    final gradient = smartPlaylistGradient(smart.type);
    final radius = BorderRadius.circular(18);
    final active = hovered || focused;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
        decoration: BoxDecoration(
        color: isDark
            ? (active ? const Color(0xFF191A20) : const Color(0xFF131419))
            : Colors.white,
          borderRadius: radius,
          border: Border.all(
          color: focused
              ? gradient.first.withValues(alpha: 0.8)
              : active
              ? gradient.first.withValues(alpha: isDark ? 0.5 : 0.38)
              : (isDark
                ? Colors.white.withValues(alpha: 0.07)
                    : Colors.black.withValues(alpha: 0.06)),
          width: focused ? 1.2 : 0.7,
          ),
          boxShadow: [
            BoxShadow(
            color: gradient.first.withValues(
              alpha: active ? (isDark ? 0.22 : 0.16) : 0,
            ),
              blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(
              alpha: isDark ? (active ? 0.38 : 0.3) : (active ? 0.09 : 0.05),
            ),
            blurRadius: active ? 20 : 16,
            offset: Offset(0, active ? 7 : 5),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            AnimatedScale(
              duration: const Duration(milliseconds: 150),
              scale: active ? 1.06 : 1.0,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: gradient.first,
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: [
                    BoxShadow(
                      color: gradient.first.withValues(alpha: 0.22),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Icon(smart.icon, size: 18, color: Colors.white),
              ),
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
                color: active && desktop
                    ? gradient.first
                    : theme.colorScheme.onSurface,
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
    );
  }
}

class _PrimaryActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool expanded;

  const _PrimaryActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.expanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final button = PressableScale(
      onTap: onTap,
      pressedScale: 0.96,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: scheme.primary,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: scheme.primary.withValues(alpha: 0.28),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: scheme.onPrimary),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.onPrimary,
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
          color: isDark ? const Color(0xFF131419) : Colors.white,
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : Colors.black.withValues(alpha: 0.06),
            width: 0.7,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: theme.colorScheme.primary.withValues(alpha: 0.28),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Icon(
                Icons.queue_music_rounded,
                size: 28,
                color: theme.colorScheme.onPrimary,
              ),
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
            _PrimaryActionButton(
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

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:audio_service/audio_service.dart';
import '../providers/theme_provider.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../providers/playlist_provider.dart';
import '../models/song_model.dart';
import '../services/audio_handler.dart';
import '../services/permission_service.dart';
import '../main.dart' show audioServiceInitError;
import '../theme/glass_theme.dart';
import '../theme/tokens.dart';
import '../widgets/song_tile.dart';
import '../widgets/app_toast.dart';
import 'now_playing_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final themeProvider = context.watch<ThemeProvider>();
    final player = context.read<PlayerProvider>();
    final isShuffle = context.select<PlayerProvider, bool>((p) => p.isShuffle);
    final repeatMode = context.select<PlayerProvider, AudioRepeatMode>(
      (p) => p.repeatMode,
    );
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 60),
        children: [
          _buildSectionHeader(context, 'Appearance'),
          const SizedBox(height: 4),
          _buildThemeSelector(context, themeProvider, isDark),
          const SizedBox(height: 20),

          _buildSectionHeader(context, 'Playback'),
          const SizedBox(height: 4),
          GlassPanel(
            borderRadius: 16,
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Column(
                children: [
                  _buildIosTile(
                    context: context,
                    icon: Icons.shuffle_rounded,
                    iconColor: isShuffle ? theme.colorScheme.primary : null,
                    title: 'Shuffle',
                    subtitle: 'Randomize playback order',
                    trailing: _IOSSwitch(
                      value: isShuffle,
                      onChanged: (_) {
                        HapticFeedback.lightImpact();
                        player.toggleShuffle();
                      },
                    ),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      player.toggleShuffle();
                    },
                  ),
                  _buildIosDivider(),
                  _buildIosTile(
                    context: context,
                    icon: repeatMode != AudioRepeatMode.off
                        ? (repeatMode == AudioRepeatMode.one
                            ? Icons.repeat_one_rounded
                            : Icons.repeat_rounded)
                        : Icons.repeat_rounded,
                    iconColor: repeatMode != AudioRepeatMode.off
                        ? theme.colorScheme.primary
                        : null,
                    title: 'Repeat',
                    subtitle: 'Mode: ${repeatMode.name}',
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      player.cycleRepeat();
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          _buildSectionHeader(context, 'Library'),
          const SizedBox(height: 4),
          GlassPanel(
            borderRadius: 16,
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Column(
                children: [
                  _buildIosTile(
                    context: context,
                    icon: Icons.refresh_rounded,
                    iconColor: theme.colorScheme.primary,
                    title: 'Rescan Library',
                    subtitle:
                        '${context.read<LibraryProvider>().allSongs.length} songs found',
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onTap: () async {
                      HapticFeedback.mediumImpact();
                      final library = context.read<LibraryProvider>();
                      await library.scanLibrary();
                      if (context.mounted) {
                        showAppToast(
                          context,
                          'Found ${library.allSongs.length} songs',
                          icon: Icons.check_rounded,
                          severity: ToastSeverity.success,
                        );
                      }
                    },
                  ),
                  _buildIosDivider(),
                  _buildIosTile(
                    context: context,
                    icon: Icons.history_rounded,
                    iconColor: Colors.teal,
                    title: 'Recently Played',
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      final recent = context
                          .read<PlaylistProvider>()
                          .getRecentlyPlayed();
                      Navigator.of(context).push(
                        PageRouteBuilder(
                          transitionDuration: AppDuration.page,
                          reverseTransitionDuration: AppDuration.page,
                           pageBuilder: (_, a, b) => _SongListScreen(
                            title: 'Recently Played',
                            songs: recent,
                          ),
                          transitionsBuilder: (_, anim, c, child) {
                            return FadeTransition(
                              opacity: CurvedAnimation(
                                parent: anim,
                                curve: Curves.easeOutCubic,
                              ),
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.04),
                                  end: Offset.zero,
                                ).animate(CurvedAnimation(
                                  parent: anim,
                                  curve: Curves.easeOutCubic,
                                )),
                                child: child,
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                  _buildIosDivider(),
                  _buildIosTile(
                    context: context,
                    icon: Icons.trending_up_rounded,
                    iconColor: Colors.orange,
                    title: 'Most Played',
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      final mostPlayed = context
                          .read<PlaylistProvider>()
                          .getMostPlayed();
                      Navigator.of(context).push(
                        PageRouteBuilder(
                          transitionDuration: AppDuration.page,
                          reverseTransitionDuration: AppDuration.page,
                           pageBuilder: (_, a, b) => _SongListScreen(
                            title: 'Most Played',
                            songs: mostPlayed,
                          ),
                          transitionsBuilder: (_, anim, c, child) {
                            return FadeTransition(
                              opacity: CurvedAnimation(
                                parent: anim,
                                curve: Curves.easeOutCubic,
                              ),
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.04),
                                  end: Offset.zero,
                                ).animate(CurvedAnimation(
                                  parent: anim,
                                  curve: Curves.easeOutCubic,
                                )),
                                child: child,
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          _buildSectionHeader(context, 'About'),
          const SizedBox(height: 4),
          GlassPanel(
            borderRadius: 16,
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Column(
                children: [
                  _buildIosTile(
                    context: context,
                    icon: Icons.graphic_eq_rounded,
                    iconColor: theme.colorScheme.primary,
                    title: 'Waveform',
                    subtitle: 'Version 1.0.0 • Offline Music Player',
                    trailing: const SizedBox.shrink(),
                    onTap: null,
                  ),
                  _buildIosDivider(),
                  _buildIosTile(
                    context: context,
                    icon: Icons.privacy_tip_rounded,
                    iconColor: Colors.indigo,
                    title: 'Privacy',
                    subtitle: 'No data ever leaves your device.',
                    trailing: const SizedBox.shrink(),
                    onTap: null,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          _buildSectionHeader(context, 'Diagnostics'),
          const SizedBox(height: 4),
          GlassPanel(
            borderRadius: 16,
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: _buildIosTile(
                context: context,
                icon: Icons.bug_report_rounded,
                iconColor: Colors.amber,
                title: 'Playback diagnostics',
                subtitle: 'Notification, session, and playback state',
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  showDialog<void>(
                    context: context,
                    builder: (_) => const _PlaybackDiagnosticsDialog(),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildThemeSelector(
    BuildContext context,
    ThemeProvider themeProvider,
    bool isDark,
  ) {
    final theme = Theme.of(context);
    final modes = [
      (ThemeMode.system, Icons.brightness_auto_rounded, 'Auto'),
      (ThemeMode.light, Icons.light_mode_rounded, 'Light'),
      (ThemeMode.dark, Icons.dark_mode_rounded, 'Dark'),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Container(
        height: 56,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.04)
              : Colors.black.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.05),
            width: 0.5,
          ),
        ),
        child: Row(
          children: modes.map((mode) {
            final isSelected = themeProvider.themeMode == mode.$1;
            return Expanded(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  themeProvider.setThemeMode(mode.$1);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    gradient: isSelected
                        ? LinearGradient(
                            colors: [
                              theme.colorScheme.primary,
                              theme.colorScheme.primary.withValues(alpha: 0.85),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    color: isSelected ? null : Colors.transparent,
                    borderRadius: BorderRadius.circular(13),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: theme.colorScheme.primary
                                  .withValues(alpha: 0.35),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                              spreadRadius: -1,
                            ),
                          ]
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        width: isSelected ? 28 : 24,
                        height: isSelected ? 28 : 24,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          mode.$2,
                          size: isSelected ? 16 : 15,
                          color: isSelected
                              ? Colors.white
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 200),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: isSelected
                              ? Colors.white
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        child: Text(mode.$3),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildIosTile({
    required BuildContext context,
    required IconData icon,
    Color? iconColor,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return _PressableTile(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: (iconColor ?? Colors.grey).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }

  Widget _buildIosDivider() {
    return Divider(
      height: 0.5,
      thickness: 0.5,
      indent: 60,
      color: Colors.white.withValues(alpha: 0.06),
    );
  }
}

class _PressableTile extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget child;

  const _PressableTile({this.onTap, required this.child});

  @override
  State<_PressableTile> createState() => _PressableTileState();
}

class _PressableTileState extends State<_PressableTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _press = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scale = Tween<double>(begin: 1, end: 0.98).animate(
      CurvedAnimation(parent: _press, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.onTap != null ? (_) => _press.forward() : null,
      onTapUp: widget.onTap != null ? (_) => _press.reverse() : null,
      onTapCancel: () => _press.reverse(),
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedBuilder(
        animation: _scale,
        builder: (context, child) =>
            Transform.scale(scale: _scale.value, child: child),
        child: widget.child,
      ),
    );
  }
}

class _IOSSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;

  const _IOSSwitch({required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GestureDetector(
      onTap: onChanged != null ? () => onChanged!(!value) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        width: 51,
        height: 31,
        decoration: BoxDecoration(
          color: value
              ? theme.colorScheme.primary
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(15.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.all(2),
        child: Align(
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            width: 27,
            height: 27,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SongListScreen extends StatelessWidget {
  final String title;
  final List<Song> songs;

  const _SongListScreen({required this.title, required this.songs});

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: songs.isEmpty
          ? const Center(child: Text('No songs'))
          : ListView.builder(
              padding: const EdgeInsets.only(top: 4),
              itemCount: songs.length,
              itemBuilder: (context, index) {
                final song = songs[index];
                final isPlaying = player.currentSong?.id == song.id;
                return SongTile(
                  song: song,
                  index: index + 1,
                  isPlaying: isPlaying,
                  onTap: () {
                    player.playSongList(songs, startIndex: index);
                    openNowPlaying(context);
                  },
                  trailing: song.playCount > 0
                      ? Text(
                          '${song.playCount} plays',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        )
                      : null,
                );
              },
            ),
    );
  }
}

class _PlaybackDiagnosticsDialog extends StatelessWidget {
  const _PlaybackDiagnosticsDialog();

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final handler = player.audioHandler;
    final theme = Theme.of(context);

    return AlertDialog(
      title: const Text('Playback diagnostics'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _diagRow(
                context,
                'Audio service init',
                audioServiceInitError ?? 'ok',
                isError: audioServiceInitError != null,
              ),
              FutureBuilder<bool>(
                future: PermissionService().checkNotificationPermission(),
                builder: (context, snapshot) {
                  final value = snapshot.hasData
                      ? (snapshot.data! ? 'granted' : 'not granted')
                      : 'checking...';
                  return _diagRow(
                    context,
                    'Notification permission',
                    value,
                    isError: snapshot.hasData && snapshot.data == false,
                  );
                },
              ),
              _diagRow(context, 'Notification channel', 'com.waveform.audio.playback'),
              const SizedBox(height: 8),
              StreamBuilder<MediaItem?>(
                stream: handler.mediaItem,
                builder: (context, snapshot) {
                  final item = snapshot.data;
                  return _diagRow(
                    context,
                    'Current media item',
                    item == null ? 'none' : '${item.title} — ${item.artist ?? ''}',
                  );
                },
              ),
              StreamBuilder<PlaybackState>(
                stream: handler.playbackState,
                builder: (context, snapshot) {
                  final state = snapshot.data;
                  if (state == null) {
                    return _diagRow(context, 'Playback state', 'no state yet');
                  }
                  final controls = state.controls.map((c) => c.label).join(', ');
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _diagRow(context, 'Playing', '${state.playing}'),
                      _diagRow(context, 'Processing', state.processingState.name),
                      _diagRow(context, 'Queue index', '${state.queueIndex}'),
                      _diagRow(context, 'Position', '${state.updatePosition.inSeconds}s'),
                      _diagRow(context, 'Controls', controls.isEmpty ? 'none' : controls),
                      _diagRow(
                        context,
                        'Compact actions',
                        state.androidCompactActionIndices?.join(', ') ?? 'default',
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              Text(
                'If permission is granted but no notification appears on MIUI/Xiaomi, also check: lock screen notifications, battery = No restrictions, and Autostart.',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _diagRow(BuildContext context, String label, String value,
      {bool isError = false}) {
    final theme = Theme.of(context);
    final color = isError ? theme.colorScheme.error : theme.colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 12, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

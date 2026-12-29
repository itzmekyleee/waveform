import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/song_model.dart';
import '../../providers/color_provider.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/audio_handler.dart';
import '../../services/backup_service.dart';
import '../../services/file_transfer_service.dart';
import '../../services/playlist_transfer_service.dart';
import '../../services/storage_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../theme/transitions.dart';
import '../../utils/helpers.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/audio_enhancement_sheets.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/lyrics_controls.dart';
import '../../widgets/playback_diagnostics_dialog.dart';
import '../../widgets/song_actions_sheet.dart';
import '../../widgets/song_tile.dart';
import '../batch_actions_screen.dart';
import '../duplicate_finder_screen.dart';
import '../equalizer_screen.dart';
import '../excluded_folders_screen.dart';
import '../now_playing_screen.dart';

class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key});

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _stagger;
  late final List<Animation<double>> _fadeAnims;
  late final List<Animation<Offset>> _slideAnims;

  static const _sectionCount = 7;

  @override
  void initState() {
    super.initState();
    _stagger = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    );

    _fadeAnims = List.generate(_sectionCount, (i) {
      final start = (i * 0.1).clamp(0.0, 1.0);
      final end = (start + 0.45).clamp(0.0, 1.0);
      return CurvedAnimation(
        parent: _stagger,
        curve: Interval(start, end, curve: Curves.easeOutCubic),
      );
    });

    _slideAnims = List.generate(_sectionCount, (i) {
      final start = (i * 0.1).clamp(0.0, 1.0);
      final end = (start + 0.45).clamp(0.0, 1.0);
      return Tween<Offset>(
        begin: const Offset(0, 0.05),
        end: Offset.zero,
      ).animate(
        CurvedAnimation(
          parent: _stagger,
          curve: Interval(start, end, curve: Curves.easeOutCubic),
        ),
      );
    });

    if (AppHelpers.reduceMotion) {
      _stagger.value = 1.0;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _stagger.forward();
      });
    }
  }

  @override
  void dispose() {
    _stagger.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final themeProvider = context.watch<ThemeProvider>();
    final library = context.watch<LibraryProvider>();
    final player = context.read<PlayerProvider>();
    final storage = context.read<StorageService>();
    final isShuffle = context.select<PlayerProvider, bool>((p) => p.isShuffle);
    final repeatMode = context.select<PlayerProvider, AudioRepeatMode>(
      (p) => p.repeatMode,
    );
    final equalizerEnabled = context.select<PlayerProvider, bool>(
      (p) => p.equalizerEnabled,
    );
    final equalizerPreset = context.select<PlayerProvider, String>(
      (p) => p.equalizerPreset,
    );
    final playbackSpeed = context.select<PlayerProvider, double>(
      (p) => p.playbackSpeed,
    );
    final pitch = context.select<PlayerProvider, double>((p) => p.pitch);
    final crossfadeSeconds = context.select<PlayerProvider, int>(
      (p) => p.crossfadeSeconds,
    );
    final gaplessEnabled = context.select<PlayerProvider, bool>(
      (p) => p.gaplessEnabled,
    );
    final skipSilence = context.select<PlayerProvider, bool>(
      (p) => p.skipSilence,
    );
    final replayGainEnabled = context.select<PlayerProvider, bool>(
      (p) => p.replayGainEnabled,
    );
    final supportsAudioEffects = context.select<PlayerProvider, bool>(
      (p) => p.supportsAudioEffects,
    );
    final isDark = theme.brightness == Brightness.dark;
    final isScanning = library.isScanning;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      children: [
        _buildAnimatedSection(
          index: 0,
          label: 'Appearance',
          children: [
            _ThemeSelector(
              selected: themeProvider.themeMode,
              onSelected: (mode) {
                HapticFeedback.lightImpact();
                themeProvider.setThemeMode(mode);
              },
            ),
            const _SettingsDivider(),
            _AccentColorPicker(
              selected: themeProvider.accentColor,
              onSelected: (color) {
                HapticFeedback.lightImpact();
                themeProvider.setAccentColor(color);
              },
            ),
          ],
        ),
        const SizedBox(height: 26),

        _buildAnimatedSection(
          index: 1,
          label: 'Playback',
          children: [
            _SettingsTile(
              icon: Icons.shuffle_rounded,
              iconColor: isShuffle
                  ? scheme.primary
                  : scheme.onSurfaceVariant.withValues(alpha: 0.85),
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
            const _SettingsDivider(),
            _SettingsTile(
              icon: repeatMode == AudioRepeatMode.one
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              iconColor: repeatMode != AudioRepeatMode.off
                  ? scheme.primary
                  : scheme.onSurfaceVariant.withValues(alpha: 0.85),
              title: 'Repeat',
              subtitle: switch (repeatMode) {
                AudioRepeatMode.off => 'Play through the queue once',
                AudioRepeatMode.all => 'Loop the whole queue',
                AudioRepeatMode.one => 'Loop the current track',
              },
              trailing: _RepeatPill(mode: repeatMode),
              onTap: () {
                HapticFeedback.lightImpact();
                player.cycleRepeat();
              },
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.lyrics_rounded,
              iconColor: const Color(0xFF5BB8A6),
              title: 'Lyrics',
              subtitle:
                  'Text size ${storage.lyricsFontSize.round()} pt • '
                  '${storage.lyricsCacheCount} saved',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                showLyricsPreferencesSheet(
                  context,
                  onChanged: () {
                    if (mounted) setState(() {});
                  },
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 26),

        _buildAnimatedSection(
          index: 2,
          label: 'Audio',
          children: [
            _SettingsTile(
              icon: Icons.equalizer_rounded,
              iconColor: supportsAudioEffects && equalizerEnabled
                  ? scheme.primary
                  : scheme.onSurfaceVariant.withValues(alpha: 0.85),
              title: 'Equalizer',
              subtitle: supportsAudioEffects
                  ? (equalizerEnabled
                        ? '$equalizerPreset preset • On'
                        : 'Off • $equalizerPreset preset')
                  : 'Available on Android',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                EqualizerScreen.open(context);
              },
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.speed_rounded,
              iconColor: (playbackSpeed - 1).abs() > 0.001 || (pitch - 1).abs() > 0.001
                  ? scheme.primary
                  : scheme.onSurfaceVariant.withValues(alpha: 0.85),
              title: 'Speed & Pitch',
              subtitle:
                  '${formatPlaybackSpeed(playbackSpeed)} speed • '
                  '${formatPitchSemitones(pitch)} pitch',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                showSpeedPitchSheet(context);
              },
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.compare_arrows_rounded,
              iconColor: crossfadeSeconds > 0
                  ? scheme.primary
                  : scheme.onSurfaceVariant.withValues(alpha: 0.85),
              title: 'Crossfade',
              subtitle: crossfadeSeconds > 0
                  ? 'Fade tracks over $crossfadeSeconds seconds'
                  : 'Off — tracks change instantly',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                showCrossfadeSheet(context);
              },
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.all_inclusive_rounded,
              iconColor: gaplessEnabled
                  ? scheme.primary
                  : scheme.onSurfaceVariant.withValues(alpha: 0.85),
              title: 'Gapless Playback',
              subtitle: gaplessEnabled
                  ? 'No silence between consecutive tracks'
                  : 'Short pause between tracks',
              trailing: _IOSSwitch(
                value: gaplessEnabled,
                onChanged: (v) {
                  HapticFeedback.lightImpact();
                  player.setGaplessEnabled(v);
                },
              ),
              onTap: () {
                HapticFeedback.lightImpact();
                player.setGaplessEnabled(!gaplessEnabled);
              },
            ),
            const _SettingsDivider(),
            Opacity(
              opacity: supportsAudioEffects ? 1 : 0.55,
              child: _SettingsTile(
                icon: Icons.fast_forward_rounded,
                iconColor: supportsAudioEffects && skipSilence
                    ? scheme.primary
                    : scheme.onSurfaceVariant.withValues(alpha: 0.85),
                title: 'Skip Silence',
                subtitle: supportsAudioEffects
                    ? (skipSilence
                          ? 'Skips silent passages automatically'
                          : 'Play silent passages normally')
                    : 'Available on Android',
                trailing: _IOSSwitch(
                  value: skipSilence,
                  onChanged: supportsAudioEffects
                      ? (v) {
                          HapticFeedback.lightImpact();
                          player.setSkipSilence(v);
                        }
                      : null,
                ),
                onTap: supportsAudioEffects
                    ? () {
                        HapticFeedback.lightImpact();
                        player.setSkipSilence(!skipSilence);
                      }
                    : null,
              ),
            ),
            const _SettingsDivider(),
            Opacity(
              opacity: supportsAudioEffects ? 1 : 0.55,
              child: _SettingsTile(
                icon: Icons.graphic_eq_rounded,
                iconColor: supportsAudioEffects && replayGainEnabled
                    ? scheme.primary
                    : scheme.onSurfaceVariant.withValues(alpha: 0.85),
                title: 'ReplayGain',
                subtitle: supportsAudioEffects
                    ? 'Boosts quiet tracks using embedded gain tags'
                    : 'Available on Android',
                trailing: _IOSSwitch(
                  value: replayGainEnabled,
                  onChanged: supportsAudioEffects
                      ? (v) {
                          HapticFeedback.lightImpact();
                          player.setReplayGainEnabled(v);
                        }
                      : null,
                ),
                onTap: supportsAudioEffects
                    ? () {
                        HapticFeedback.lightImpact();
                        player.setReplayGainEnabled(!replayGainEnabled);
                      }
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),

        _buildAnimatedSection(
          index: 3,
          label: 'Library',
          children: [
            _SettingsTile(
              icon: Icons.refresh_rounded,
              iconColor: scheme.primary,
              title: 'Rescan Library',
              subtitle: isScanning
                  ? 'Scanning your device...'
                  : '${library.allSongs.length} songs in your library',
              trailing: isScanning
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.primary,
                        backgroundColor: scheme.primary.withValues(alpha: 0.16),
                      ),
                    )
                  : _Chevron(color: scheme.onSurfaceVariant),
              onTap: isScanning
                  ? null
                  : () async {
                      HapticFeedback.mediumImpact();
                      await library.scanLibrary();
                      if (!context.mounted) return;
                      showAppToast(
                        context,
                        'Found ${library.allSongs.length} songs',
                        icon: Icons.check_rounded,
                        severity: ToastSeverity.success,
                      );
                    },
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.history_rounded,
              iconColor: const Color(0xFF5BB8A6),
              title: 'Recently Played',
              subtitle: 'Pick up where you left off',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                final recent = context
                    .read<PlaylistProvider>()
                    .getRecentlyPlayed();
                _openSongList(context, 'Recently Played', recent);
              },
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.trending_up_rounded,
              iconColor: const Color(0xFFE0C25A),
              title: 'Most Played',
              subtitle: 'Your top tracks by play count',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                final mostPlayed = context
                    .read<PlaylistProvider>()
                    .getMostPlayed();
                _openSongList(context, 'Most Played', mostPlayed);
              },
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.checklist_rounded,
              iconColor: const Color(0xFF7DB7FF),
              title: 'Batch Actions',
              subtitle: 'Select multiple songs to tag, organize, or hide',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                openModalScreen(context, const BatchActionsScreen());
              },
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.copy_all_rounded,
              iconColor: const Color(0xFF9E8FDB),
              title: 'Duplicate Finder',
              subtitle: 'Review repeated tracks and keep the best copy',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                openModalScreen(context, const DuplicateFinderScreen());
              },
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.folder_off_rounded,
              iconColor: const Color(0xFFFF9F6B),
              title: 'Excluded Folders',
              subtitle: library.excludedFolders.isEmpty
                  ? 'Choose folders to leave out of your library'
                  : '${library.excludedFolders.length} folder'
                        '${library.excludedFolders.length == 1 ? '' : 's'} '
                        'excluded',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                openModalScreen(context, const ExcludedFoldersScreen());
              },
            ),
          ],
        ),
        const SizedBox(height: 26),

        _buildAnimatedSection(
          index: 4,
          label: 'Data',
          children: [
            _SettingsTile(
              icon: Icons.playlist_add_rounded,
              iconColor: const Color(0xFF5BB8A6),
              title: 'Import M3U Playlist',
              subtitle: 'Match songs from an .m3u or .m3u8 file',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                _importM3u(context);
              },
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.playlist_play_rounded,
              iconColor: const Color(0xFF7DB7FF),
              title: 'Export M3U Playlist',
              subtitle: 'Save a playlist as a portable file',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                _showM3uExportSheet(context);
              },
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.backup_outlined,
              iconColor: const Color(0xFF8FA3D9),
              title: 'Export Backup',
              subtitle: 'Songs, playlists, favorites, and settings',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                _exportBackup(context);
              },
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.settings_backup_restore_rounded,
              iconColor: const Color(0xFFE0C25A),
              title: 'Restore Backup',
              subtitle: 'Import a Waveform backup file',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                _restoreBackup(context);
              },
            ),
          ],
        ),
        const SizedBox(height: 26),

        _buildAnimatedSection(
          index: 5,
          label: 'Now Playing',
          children: [
            _SettingsTile(
              icon: Icons.queue_music_rounded,
              iconColor: scheme.primary,
              title: 'Show Queue Sidebar',
              subtitle: 'Up next queue on wide screens',
              trailing: _IOSSwitch(
                value: storage.showQueueSidebar,
                onChanged: (v) {
                  HapticFeedback.lightImpact();
                  storage.setShowQueueSidebar(v);
                  setState(() {});
                },
              ),
              onTap: () {
                HapticFeedback.lightImpact();
                storage.setShowQueueSidebar(!storage.showQueueSidebar);
                setState(() {});
              },
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.view_sidebar_rounded,
              iconColor: const Color(0xFF9E8FDB),
              title: 'Hide Navigation Sidebar',
              subtitle: 'Collapse nav while playing',
              trailing: _IOSSwitch(
                value: storage.hideSidebarOnNowPlaying,
                onChanged: (v) {
                  HapticFeedback.lightImpact();
                  storage.setHideSidebarOnNowPlaying(v);
                  setState(() {});
                },
              ),
              onTap: () {
                HapticFeedback.lightImpact();
                storage.setHideSidebarOnNowPlaying(
                  !storage.hideSidebarOnNowPlaying,
                );
                setState(() {});
              },
            ),
          ],
        ),
        const SizedBox(height: 26),

        _buildAnimatedSection(
          index: 6,
          label: 'About',
          children: [
            _SettingsTile(
              leading: _BrandMark(color: scheme.primary),
              title: 'Waveform',
              subtitle: 'Version 1.0.0 • Offline music player',
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.privacy_tip_rounded,
              iconColor: const Color(0xFF5BB8A6),
              title: 'Privacy',
              subtitle: 'No data ever leaves your device.',
            ),
            const _SettingsDivider(),
            _SettingsTile(
              icon: Icons.monitor_heart_outlined,
              iconColor: const Color(0xFFE0C25A),
              title: 'Playback diagnostics',
              subtitle: 'Notification, session, and playback state',
              trailing: _Chevron(color: scheme.onSurfaceVariant),
              onTap: () {
                HapticFeedback.lightImpact();
                showDialog<void>(
                  context: context,
                  builder: (_) => const PlaybackDiagnosticsDialog(),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            'MADE FOR YOUR LIBRARY',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 2.4,
              color: scheme.onSurfaceVariant.withValues(
                alpha: isDark ? 0.38 : 0.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAnimatedSection({
    required int index,
    required String label,
    required List<Widget> children,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
  }) {
    return AnimatedBuilder(
      animation: _stagger,
      builder: (context, _) {
        return FadeTransition(
          opacity: _fadeAnims[index],
          child: SlideTransition(
            position: _slideAnims[index],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionLabel(label: label),
                _SettingsCard(
                  padding: padding,
                  child: Column(children: children),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _importM3u(BuildContext context) async {
    final library = context.read<LibraryProvider>();
    final playlistProvider = context.read<PlaylistProvider>();
    try {
      final preview = await PlaylistTransferService.pickM3u(library.allSongs);
      if (preview == null || !context.mounted) return;
      if (preview.resolution.totalEntries == 0) {
        showAppToast(
          context,
          'No tracks found in that M3U file',
          icon: Icons.error_outline_rounded,
          severity: ToastSeverity.error,
        );
        return;
      }
      if (!preview.hasMatches) {
        showAppToast(
          context,
          'No tracks matched your library',
          icon: Icons.search_off_rounded,
          severity: ToastSeverity.warning,
        );
        return;
      }

      final matched = preview.resolution.matchedSongs.length;
      final total = preview.resolution.totalEntries;
      final summary = matched >= total
          ? 'All $total tracks were matched in your library.'
          : '$matched of $total tracks matched your library. Unmatched '
                'entries will be skipped.';
      final confirmed = await showWaveformConfirmDialog(
        context,
        title: 'Import “${preview.suggestedName}”?',
        message:
            '$summary\n\nA new playlist will be created with the matched '
            'songs.',
        confirmLabel: 'Import',
      );
      if (!confirmed || !context.mounted) return;

      final playlist = playlistProvider.createPlaylist(preview.suggestedName);
      await playlistProvider.addSongsToPlaylist(playlist.id, [
        for (final song in preview.resolution.matchedSongs) song.id,
      ]);
      if (!context.mounted) return;
      showAppToast(
        context,
        'Imported $matched song${matched == 1 ? '' : 's'}',
        icon: Icons.playlist_add_check_rounded,
        severity: ToastSeverity.success,
      );
    } catch (_) {
      if (!context.mounted) return;
      showAppToast(
        context,
        'Could not import playlist',
        icon: Icons.error_outline_rounded,
        severity: ToastSeverity.error,
      );
    }
  }

  void _showM3uExportSheet(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);
    final library = context.read<LibraryProvider>();
    final playlistProvider = context.read<PlaylistProvider>();
    final songById = {for (final song in library.allSongs) song.id: song};
    final entries = <(String, List<Song>)>[
      ('All Songs', List<Song>.from(library.allSongs)),
      for (final playlist in playlistProvider.playlists)
        (
          playlist.name,
          [
            for (final id in playlist.songIds)
              if (songById[id] != null) songById[id]!,
          ],
        ),
    ];

    showGlassBottomSheet(
      context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'EXPORT M3U',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.8,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Choose a playlist',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.1,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
            child: Divider(
              height: 1,
              thickness: 0.6,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.07),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.45,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 4),
              children: [
                for (final entry in entries)
                  SheetActionTile(
                    icon: Icons.queue_music_rounded,
                    label: entry.$1,
                    subtitle: entry.$2.isEmpty
                        ? 'No songs'
                        : '${entry.$2.length} song'
                              '${entry.$2.length == 1 ? '' : 's'}',
                    onTap: entry.$2.isEmpty
                        ? null
                        : () => _exportM3u(context, entry.$1, entry.$2),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _exportM3u(
    BuildContext context,
    String name,
    List<Song> songs,
  ) async {
    try {
      final saved = await PlaylistTransferService.exportM3u(
        name: name,
        songs: songs,
      );
      if (!context.mounted) return;
      if (saved) {
        showAppToast(
          context,
          'Playlist exported',
          icon: Icons.file_download_done_rounded,
          severity: ToastSeverity.success,
        );
      }
    } catch (_) {
      if (!context.mounted) return;
      showAppToast(
        context,
        'Could not export playlist',
        icon: Icons.error_outline_rounded,
        severity: ToastSeverity.error,
      );
    }
  }

  Future<void> _exportBackup(BuildContext context) async {
    final storage = context.read<StorageService>();
    try {
      final content = BackupService.encodeBackup(storage);
      final saved = await FileTransferService.saveTextFile(
        fileName: BackupService.defaultFileName(),
        content: content,
        mimeType: 'application/json',
      );
      if (!context.mounted) return;
      if (saved != null) {
        showAppToast(
          context,
          'Backup exported',
          icon: Icons.file_download_done_rounded,
          severity: ToastSeverity.success,
        );
      }
    } catch (_) {
      if (!context.mounted) return;
      showAppToast(
        context,
        'Could not export backup',
        icon: Icons.error_outline_rounded,
        severity: ToastSeverity.error,
      );
    }
  }

  Future<void> _restoreBackup(BuildContext context) async {
    final storage = context.read<StorageService>();
    final themeProvider = context.read<ThemeProvider>();
    final library = context.read<LibraryProvider>();
    final playlistProvider = context.read<PlaylistProvider>();
    final player = context.read<PlayerProvider>();
    try {
      final file = await FileTransferService.pickTextFile(
        dialogTitle: 'Choose a Waveform backup',
      );
      if (file == null || !context.mounted) return;
      final snapshot = BackupService.parseBackup(file.text);
      final confirmed = await showWaveformConfirmDialog(
        context,
        title: 'Restore backup?',
        message:
            'This replaces your playlists and favorites and imports settings '
            'from ${file.name}. Songs are matched against your current '
            'library (${snapshot.songs.length} song entries in the backup).',
        confirmLabel: 'Restore',
        destructive: true,
      );
      if (!confirmed || !context.mounted) return;

      final result = await BackupService.restoreBackup(storage, snapshot);
      themeProvider.reloadFromStorage();
      await library.reloadFromStorage();
      playlistProvider.loadPlaylists();
      player.refreshMetadataFromStorage();
      await player.reloadFromStorage();
      if (!context.mounted) return;
      showAppToast(
        context,
        'Restored ${result.songsUpdated} songs and '
        '${result.playlistsRestored} playlists',
        icon: Icons.settings_backup_restore_rounded,
        severity: ToastSeverity.success,
      );
    } on BackupFormatException catch (error) {
      if (!context.mounted) return;
      showAppToast(
        context,
        error.message,
        icon: Icons.error_outline_rounded,
        severity: ToastSeverity.error,
      );
    } catch (_) {
      if (!context.mounted) return;
      showAppToast(
        context,
        'Could not restore that backup',
        icon: Icons.error_outline_rounded,
        severity: ToastSeverity.error,
      );
    }
  }

  void _openSongList(BuildContext context, String title, List<Song> songs) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: AppDuration.page,
        reverseTransitionDuration: AppDuration.page,
        pageBuilder: (_, _, _) => _SongListScreen(title: title, songs: songs),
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

  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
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
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.1,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _SettingsCard({required this.child, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(18);

    return Container(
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
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Divider(
      height: 1,
      thickness: 0.5,
      indent: 61,
      color: isDark
          ? Colors.white.withValues(alpha: 0.07)
          : Colors.black.withValues(alpha: 0.07),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingsTile({
    this.icon,
    this.leading,
    this.iconColor,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = iconColor ?? theme.colorScheme.onSurfaceVariant;

    return _PressableTile(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            leading ?? _IconChip(icon: icon!, color: color),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.1,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.82,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ],
        ),
      ),
    );
  }
}

class _IconChip extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _IconChip({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.11),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.24 : 0.18),
          width: 0.6,
        ),
      ),
      child: Icon(icon, size: 17, color: color),
    );
  }
}

class _BrandMark extends StatelessWidget {
  final Color color;

  const _BrandMark({required this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.11),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.24 : 0.18),
          width: 0.6,
        ),
      ),
      child: Image.asset(
        'assets/icons/waveform-official.png',
        width: 22,
        height: 22,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) =>
            Icon(Icons.graphic_eq_rounded, size: 17, color: color),
      ),
    );
  }
}

class _Chevron extends StatelessWidget {
  final Color color;

  const _Chevron({required this.color});

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.chevron_right_rounded,
      size: 19,
      color: color.withValues(alpha: 0.75),
    );
  }
}

class _RepeatPill extends StatelessWidget {
  final AudioRepeatMode mode;

  const _RepeatPill({required this.mode});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final active = mode != AudioRepeatMode.off;
    final label = switch (mode) {
      AudioRepeatMode.off => 'Off',
      AudioRepeatMode.all => 'All',
      AudioRepeatMode.one => 'One',
    };

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: active
            ? scheme.primary.withValues(alpha: isDark ? 0.16 : 0.12)
            : (isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.05)),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: active
              ? scheme.primary.withValues(alpha: 0.35)
              : Colors.transparent,
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            mode == AudioRepeatMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            size: 14,
            color: active ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
              color: active ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

const _accentPresets = <(Color, String)>[
  (Color(0xFF8FA3D9), 'Indigo'),
  (Color(0xFF60A5FA), 'Blue'),
  (Color(0xFF38BDF8), 'Sky'),
  (Color(0xFF2DD4BF), 'Teal'),
  (Color(0xFF34D399), 'Green'),
  (Color(0xFFA3E635), 'Lime'),
  (Color(0xFFFBBF24), 'Amber'),
  (Color(0xFFFB923C), 'Orange'),
  (Color(0xFFFB7185), 'Rose'),
  (Color(0xFFF472B6), 'Pink'),
  (Color(0xFFA78BFA), 'Violet'),
];

class _AccentColorPicker extends StatelessWidget {
  final Color? selected;
  final ValueChanged<Color?> onSelected;

  const _AccentColorPicker({required this.selected, required this.onSelected});

  String? _presetName(Color color) {
    for (final preset in _accentPresets) {
      if (preset.$1.toARGB32() == color.toARGB32()) return preset.$2;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final palette = context.watch<ColorProvider>().paletteColors;

    final presetName = selected == null ? null : _presetName(selected!);
    final isCustom = selected != null && presetName == null;
    final label = selected == null ? 'Dynamic' : (presetName ?? 'Custom');
    final activeColor = selected == null
        ? null
        : AppTheme.accentTone(selected!, isDark: isDark);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Accent color',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      selected == null
                          ? 'Follows the current album art'
                          : 'Used for buttons, highlights, and controls',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.82),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: activeColor != null
                      ? activeColor.withValues(alpha: isDark ? 0.16 : 0.12)
                      : (isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.05)),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color:
                        activeColor?.withValues(alpha: 0.35) ??
                        Colors.transparent,
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (activeColor != null) ...[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: activeColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: activeColor ?? scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _AccentSwatch(
                tooltip: 'Dynamic (album art)',
                selected: selected == null,
                gradients: palette,
                icon: Icons.auto_awesome_rounded,
                onTap: () => onSelected(null),
              ),
              for (final preset in _accentPresets)
                _AccentSwatch(
                  tooltip: preset.$2,
                  selected:
                      selected != null &&
                      selected!.toARGB32() == preset.$1.toARGB32(),
                  color: AppTheme.accentTone(preset.$1, isDark: isDark),
                  onTap: () => onSelected(preset.$1),
                ),
              _AccentSwatch(
                tooltip: 'Custom color',
                selected: isCustom,
                color: isCustom ? activeColor : null,
                icon: isCustom ? null : Icons.palette_rounded,
                gradients: isCustom
                    ? null
                    : const [
                        Color(0xFF60A5FA),
                        Color(0xFFA78BFA),
                        Color(0xFFFB7185),
                      ],
                onTap: () async {
                  final picked = await showDialog<Color>(
                    context: context,
                    builder: (_) => _CustomAccentDialog(
                      initial: selected ?? const Color(0xFF8FA3D9),
                    ),
                  );
                  if (picked != null) onSelected(picked);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  final String tooltip;
  final bool selected;
  final Color? color;
  final List<Color>? gradients;
  final IconData? icon;
  final VoidCallback onTap;

  const _AccentSwatch({
    required this.tooltip,
    required this.selected,
    this.color,
    this.gradients,
    this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors =
        gradients ??
        const [Color(0xFF60A5FA), Color(0xFFA78BFA), Color(0xFFFB7185)];
    final fill = color != null
        ? BoxDecoration(color: color, shape: BoxShape.circle)
        : BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(colors: [...colors, colors.first]),
          );
    final iconColor = color != null
        ? (ThemeData.estimateBrightnessForColor(color!) == Brightness.light
              ? const Color(0xFF15161C)
              : Colors.white)
        : Colors.white;

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: selected,
        label: tooltip,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: 36,
            height: 36,
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? scheme.onSurface : Colors.transparent,
                width: 1.8,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: (color ?? scheme.primary).withValues(alpha: 0.4),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Container(
              decoration: fill,
              alignment: Alignment.center,
              child: selected
                  ? Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: iconColor,
                      shadows: [
                        Shadow(
                          color: Colors.black.withValues(
                            alpha: iconColor == Colors.white ? 0.3 : 0.12,
                          ),
                          blurRadius: 3,
                        ),
                      ],
                    )
                  : (icon != null
                        ? Icon(
                            icon,
                            size: 15,
                            color: Colors.white.withValues(alpha: 0.95),
                            shadows: [
                              Shadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 3,
                              ),
                            ],
                          )
                        : null),
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomAccentDialog extends StatefulWidget {
  final Color initial;

  const _CustomAccentDialog({required this.initial});

  @override
  State<_CustomAccentDialog> createState() => _CustomAccentDialogState();
}

class _CustomAccentDialogState extends State<_CustomAccentDialog> {
  late HSVColor _hsv;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initial);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _hsv.toColor();
    final hex =
        '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

    return AlertDialog(
      title: const Text('Custom accent'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                      width: 1,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  hex,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _AccentSlider(
              label: 'Hue',
              value: _hsv.hue,
              max: 360,
              onChanged: (v) => setState(() => _hsv = _hsv.withHue(v)),
            ),
            _AccentSlider(
              label: 'Saturation',
              value: _hsv.saturation,
              max: 1,
              onChanged: (v) => setState(() => _hsv = _hsv.withSaturation(v)),
            ),
            _AccentSlider(
              label: 'Brightness',
              value: _hsv.value,
              min: 0.1,
              max: 1,
              onChanged: (v) => setState(() => _hsv = _hsv.withValue(v)),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(color),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

class _AccentSlider extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  const _AccentSlider({
    required this.label,
    required this.value,
    this.min = 0,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _ThemeSelector extends StatelessWidget {
  final ThemeMode selected;
  final ValueChanged<ThemeMode> onSelected;

  const _ThemeSelector({required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final options = const [
      (ThemeMode.system, Icons.brightness_auto_rounded, 'Auto'),
      (ThemeMode.light, Icons.light_mode_rounded, 'Light'),
      (ThemeMode.dark, Icons.dark_mode_rounded, 'Dark'),
    ];

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 9),
            Expanded(
              child: _ThemeOption(
                mode: options[i].$1,
                icon: options[i].$2,
                label: options[i].$3,
                selected: selected == options[i].$1,
                onTap: () => onSelected(options[i].$1),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ThemeOption extends StatelessWidget {
  final ThemeMode mode;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeOption({
    required this.mode,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return _PressableTile(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary.withValues(alpha: isDark ? 0.14 : 0.10)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.03)
                    : Colors.black.withValues(alpha: 0.025)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? scheme.primary.withValues(alpha: 0.7)
                : (isDark
                      ? Colors.white.withValues(alpha: 0.07)
                      : Colors.black.withValues(alpha: 0.06)),
            width: selected ? 1.2 : 0.7,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.22),
                    blurRadius: 16,
                    spreadRadius: -2,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: double.infinity,
                    height: 58,
                    child: _ThemePreview(mode: mode),
                  ),
                ),
                Positioned(
                  top: 5,
                  right: 5,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: selected ? 1 : 0,
                    child: Container(
                      width: 17,
                      height: 17,
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF131419)
                              : Colors.white,
                          width: 1.5,
                        ),
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        size: 10,
                        color: scheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 13,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
          ],
        ),
      ),
    );
  }
}

class _ThemePreview extends StatelessWidget {
  final ThemeMode mode;

  const _ThemePreview({required this.mode});

  static const _lightBg = Color(0xFFF2F2F7);
  static const _darkBg = Color(0xFF0B0D13);
  static const _lightInk = Color(0xFF3E5497);
  static const _darkInk = Color(0xFFA6B8E8);
  static const _autoInk = Color(0xFF5E76B8);
  static const _heights = [9.0, 17.0, 26.0, 20.0, 12.0, 9.0];

  @override
  Widget build(BuildContext context) {
    final (ink, background) = switch (mode) {
      ThemeMode.light => (
        _lightInk,
        const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFAFAFD), Color(0xFFE7E8EF)],
          ),
        ),
      ),
      ThemeMode.dark => (
        _darkInk,
        const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.25),
            radius: 1.1,
            colors: [Color(0xFF1D2538), _darkBg],
          ),
        ),
      ),
      ThemeMode.system => (
        _autoInk,
        const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_lightBg, _lightBg, _darkBg, _darkBg],
            stops: [0.0, 0.47, 0.53, 1.0],
          ),
        ),
      ),
    };

    return DecoratedBox(
      decoration: background,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (var i = 0; i < _heights.length; i++) ...[
              if (i > 0) const SizedBox(width: 1.7),
              Container(
                width: 3.4,
                height: _heights[i],
                decoration: BoxDecoration(
                  color: ink,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ],
        ),
      ),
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
    _scale = Tween<double>(
      begin: 1,
      end: 0.98,
    ).animate(CurvedAnimation(parent: _press, curve: Curves.easeOutCubic));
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
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Semantics(
      toggled: value,
      child: GestureDetector(
        onTap: onChanged != null ? () => onChanged!(!value) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          width: 50,
          height: 30,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value
                ? scheme.primary
                : (isDark ? const Color(0xFF2B2C31) : const Color(0xFFE3E3E8)),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: value
                  ? scheme.primary
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.06)),
              width: 0.6,
            ),
            boxShadow: value
                ? [
                    BoxShadow(
                      color: scheme.primary.withValues(alpha: 0.28),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 25,
              height: 25,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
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

class _SongListScreen extends StatelessWidget {
  final String title;
  final List<Song> songs;

  const _SongListScreen({required this.title, required this.songs});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final player = context.read<PlayerProvider>();

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: songs.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.queue_music_rounded,
                      size: 40,
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Nothing here yet',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Play a few songs and this list will fill up.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.only(top: 4, bottom: 40),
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
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : null,
                );
              },
            ),
    );
  }
}

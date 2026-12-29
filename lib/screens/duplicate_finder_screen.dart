import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/song_model.dart';
import '../providers/library_provider.dart';
import '../providers/playlist_provider.dart';
import '../utils/helpers.dart';
import '../utils/library_tools.dart';
import '../widgets/album_art.dart';
import '../widgets/app_toast.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/subscreen_header.dart';

class DuplicateFinderScreen extends StatefulWidget {
  const DuplicateFinderScreen({super.key});

  @override
  State<DuplicateFinderScreen> createState() => _DuplicateFinderScreenState();
}

class _DuplicateFinderScreenState extends State<DuplicateFinderScreen> {
  final Map<String, int> _keepByGroup = {};
  bool _busy = false;

  int _keepIdFor(DuplicateGroup group) {
    final chosen = _keepByGroup[group.key];
    if (chosen != null && group.songs.any((song) => song.id == chosen)) {
      return chosen;
    }
    return group.keep.id;
  }

  Future<void> _removeDuplicates(
    BuildContext context,
    List<Song> removable,
  ) async {
    if (_busy || removable.isEmpty) return;
    final count = removable.length;
    final confirmed = await showWaveformConfirmDialog(
      context,
      title: 'Hide $count duplicate${count == 1 ? '' : 's'}?',
      message:
          'The unselected copies will be removed from your Waveform library, '
          'along with any playlist and favorite entries. Audio files on your '
          'device are not deleted.',
      confirmLabel: 'Remove duplicates',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;

    setState(() => _busy = true);
    final library = context.read<LibraryProvider>();
    final playlistProvider = context.read<PlaylistProvider>();
    try {
      await library.removeSongsFromLibrary(removable);
      playlistProvider.loadPlaylists();
      if (!context.mounted) return;
      setState(() {
        _busy = false;
        _keepByGroup.clear();
      });
      showAppToast(
        context,
        'Removed $count duplicate${count == 1 ? '' : 's'}',
        icon: Icons.check_rounded,
        severity: ToastSeverity.success,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(
        context,
        'Could not remove duplicates',
        icon: Icons.error_outline_rounded,
        severity: ToastSeverity.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final library = context.watch<LibraryProvider>();
    final groups = findDuplicateSongs(library.allSongs);

    final removable = <Song>[];
    for (final group in groups) {
      final keepId = _keepIdFor(group);
      for (final song in group.songs) {
        if (song.id != keepId) removable.add(song);
      }
    }
    final removableBytes = removable.fold<int>(
      0,
      (sum, song) => sum + song.fileSize,
    );

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            SubscreenHeader(
              title: 'Duplicate Finder',
              subtitle: groups.isEmpty
                  ? 'No duplicate tracks found'
                  : '${groups.length} group${groups.length == 1 ? '' : 's'}'
                        ' • ${removable.length} removable',
            ),
            if (_busy)
              LinearProgressIndicator(
                minHeight: 2,
                color: scheme.primary,
                backgroundColor: Colors.transparent,
              ),
            Expanded(
              child: groups.isEmpty
                  ? _buildEmpty(context, isDark)
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
                      physics: const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      children: [
                        _SummaryCard(
                          groupCount: groups.length,
                          removableCount: removable.length,
                          removableBytes: removableBytes,
                        ),
                        const SizedBox(height: 14),
                        for (final group in groups) ...[
                          _DuplicateGroupCard(
                            group: group,
                            keepId: _keepIdFor(group),
                            onSelectKeep: (song) {
                              HapticFeedback.selectionClick();
                              setState(() => _keepByGroup[group.key] = song.id);
                            },
                          ),
                          const SizedBox(height: 12),
                        ],
                      ],
                    ),
            ),
            if (groups.isNotEmpty && removable.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  height: 52,
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _removeDuplicates(context, removable),
                    icon: const Icon(Icons.auto_delete_outlined, size: 20),
                    label: Text(
                      'Remove ${removable.length} duplicate'
                      '${removable.length == 1 ? '' : 's'}',
                    ),
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context, bool isDark) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.08),
              ),
              child: Icon(
                Icons.library_music_outlined,
                size: 34,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Your library is tidy',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Waveform didn’t find any tracks that share a title and artist, '
              'or matching file fingerprints.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final int groupCount;
  final int removableCount;
  final int removableBytes;

  const _SummaryCard({
    required this.groupCount,
    required this.removableCount,
    required this.removableBytes,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.1 : 0.07),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.22 : 0.16),
          width: 0.7,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.11),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.auto_awesome_motion_rounded,
                  size: 19,
                  color: accent,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  'Pick which copy to keep in each group. The recommended '
                  'keeper is preselected.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _StatChip(label: '$groupCount groups'),
              const SizedBox(width: 8),
              _StatChip(label: '$removableCount removable'),
              if (removableBytes > 0) ...[
                const SizedBox(width: 8),
                _StatChip(label: _formatBytes(removableBytes)),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;

  const _StatChip({required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.white.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.05),
          width: 0.6,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _DuplicateGroupCard extends StatelessWidget {
  final DuplicateGroup group;
  final int keepId;
  final ValueChanged<Song> onSelectKeep;

  const _DuplicateGroupCard({
    required this.group,
    required this.keepId,
    required this.onSelectKeep,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lead = group.songs.first;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131419) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.06),
          width: 0.7,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.05),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          lead.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.1,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${lead.displayArtist} • ${group.songs.length} copies',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              thickness: 0.5,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.05),
            ),
            for (var i = 0; i < group.songs.length; i++)
              _DuplicateSongRow(
                song: group.songs[i],
                selected: group.songs[i].id == keepId,
                showDivider: i < group.songs.length - 1,
                onTap: () => onSelectKeep(group.songs[i]),
              ),
          ],
        ),
      ),
    );
  }
}

class _DuplicateSongRow extends StatelessWidget {
  final Song song;
  final bool selected;
  final bool showDivider;
  final VoidCallback onTap;

  const _DuplicateSongRow({
    required this.song,
    required this.selected,
    required this.showDivider,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);
    final fileName = song.filePath.split('/').last;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: isDark ? 0.1 : 0.06)
                : Colors.transparent,
            border: showDivider
                ? Border(
                    bottom: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.black.withValues(alpha: 0.04),
                      width: 0.5,
                    ),
                  )
                : null,
          ),
          child: Row(
            children: [
              AlbumArtWidget(
                albumId: song.albumId,
                title: song.displayTitle,
                artist: song.displayArtist,
                filePath: song.filePath,
                contentUri: song.contentUri,
                size: 42,
                borderRadius: 10,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName.isEmpty ? song.displayTitle : fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${AppHelpers.formatDuration(song.duration)}'
                      '${song.fileSize > 0 ? ' • ${_formatBytes(song.fileSize)}' : ''}'
                      '${song.album.isNotEmpty && song.album != 'Unknown Album' ? ' • ${song.album}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 21,
                color: selected ? accent : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                decoration: BoxDecoration(
                  color: selected
                      ? accent.withValues(alpha: isDark ? 0.18 : 0.12)
                      : (isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : Colors.black.withValues(alpha: 0.04)),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  selected ? 'Keep' : 'Hide',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                    color: selected ? accent : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = value >= 100 || unit == 0 ? 0 : 1;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/song_model.dart';
import '../providers/player_provider.dart';
import '../providers/playlist_provider.dart';
import 'app_toast.dart';
import 'playlist_dialogs.dart';
import 'song_actions_sheet.dart';

/// Opens the actions for the current playback queue: save it as a playlist or
/// clear it entirely.
void showQueueActionsSheet(BuildContext context) {
  final hostContext = context;
  final player = context.read<PlayerProvider>();
  final playlistProvider = context.read<PlaylistProvider>();
  final queue = List<Song>.from(player.queue);
  if (queue.isEmpty) return;

  showSongActionsSheet(
    context,
    header: _QueueSheetHeader(count: queue.length),
    actions: [
      (
        icon: Icons.playlist_add_rounded,
        label: 'Save queue as playlist',
        onTap: () async {
          final created = await showCreatePlaylistDialog(
            hostContext,
            playlistProvider,
            addSongs: queue,
          );
          if (created != null && hostContext.mounted) {
            final count = queue.length;
            showAppToast(
              hostContext,
              'Saved $count ${count == 1 ? 'song' : 'songs'} to “${created.name}”',
              icon: Icons.playlist_add_check_rounded,
              severity: ToastSeverity.success,
            );
          }
        },
      ),
      (
        icon: Icons.clear_all_rounded,
        label: 'Clear queue',
        onTap: () async {
          await player.clearQueue();
          if (hostContext.mounted) {
            showAppToast(
              hostContext,
              'Queue cleared',
              icon: Icons.clear_all_rounded,
              severity: ToastSeverity.info,
            );
          }
        },
      ),
    ],
  );
}

class _QueueSheetHeader extends StatelessWidget {
  final int count;

  const _QueueSheetHeader({required this.count});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);

    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: isDark ? 0.16 : 0.1),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: accent.withValues(alpha: isDark ? 0.26 : 0.18),
              width: 0.6,
            ),
          ),
          child: Icon(Icons.queue_music_rounded, size: 24, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'QUEUE',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.8,
                  color: accent,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Playback queue',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$count ${count == 1 ? 'song' : 'songs'}',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

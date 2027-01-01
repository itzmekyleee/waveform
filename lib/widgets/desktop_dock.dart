import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:provider/provider.dart';

import '../models/song_model.dart';
import '../providers/player_provider.dart';
import 'glass_surface.dart';
import 'lyrics_view.dart';
import 'queue_actions_sheet.dart';
import 'queue_list.dart';
import 'section_switcher.dart';

/// What the desktop shell's right-hand dock is showing.
enum DesktopDockSection { upNext, lyrics }

/// Right-hand dock used by the desktop shell for both the Up Next queue and
/// desktop Now Playing's lyrics. The two sections share the same frame so
/// switching between them never changes the workspace geometry.
class DesktopDock extends StatelessWidget {
  final DesktopDockSection section;
  final double width;
  final Song? song;
  final bool slideOver;
  final VoidCallback? onClose;

  const DesktopDock({
    super.key,
    required this.section,
    required this.width,
    this.song,
    this.slideOver = false,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('desktop_dock'),
      width: width,
      child: SafeArea(
        left: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 10, 10),
          child: SectionSwitcher(
            section: section.index,
            child: switch (section) {
              DesktopDockSection.upNext => _UpNextDockPanel(
                slideOver: slideOver,
                onClose: onClose,
              ),
              DesktopDockSection.lyrics => _LyricsDockPanel(
                song: song,
                slideOver: slideOver,
                onClose: onClose,
              ),
            },
          ),
        ),
      ),
    );
  }
}

class _UpNextDockPanel extends StatelessWidget {
  final bool slideOver;
  final VoidCallback? onClose;

  const _UpNextDockPanel({required this.slideOver, this.onClose});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent =
        Color.lerp(theme.colorScheme.primary, Colors.white, 0.28) ??
        theme.colorScheme.primary;
    final queue = context.watch<PlayerProvider>().queue;

    return KeyedSubtree(
      key: const ValueKey('desktop_dock_up_next'),
      child: GlassPanel(
        borderRadius: BorderRadius.circular(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
              child: Row(
                children: [
                  Icon(PhosphorIconsBold.queue, size: 16, color: accent),
                  const SizedBox(width: 8),
                  Text(
                    'Up Next',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${queue.length}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                  ),
                  if (queue.isNotEmpty) ...[
                    const SizedBox(width: 2),
                    IconButton(
                      onPressed: () => showQueueActionsSheet(context),
                      tooltip: 'Queue actions',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 30,
                        minHeight: 30,
                        maxWidth: 30,
                        maxHeight: 30,
                      ),
                      icon: Icon(
                        Icons.more_horiz_rounded,
                        size: 19,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                  if (slideOver && onClose != null) ...[
                    const SizedBox(width: 2),
                    IconButton(
                      key: const ValueKey('desktop_dock_close'),
                      onPressed: onClose,
                      tooltip: 'Close dock',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 30,
                        minHeight: 30,
                        maxWidth: 30,
                        maxHeight: 30,
                      ),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.09)),
            Expanded(child: _QueueBody(compact: slideOver)),
          ],
        ),
      ),
    );
  }
}

class _QueueBody extends StatelessWidget {
  final bool compact;

  const _QueueBody({required this.compact});

  @override
  Widget build(BuildContext context) {
    final queue = context.watch<PlayerProvider>().queue;

    if (queue.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                PhosphorIconsBold.musicNotes,
                size: 36,
                color: Colors.white.withValues(alpha: 0.26),
              ),
              const SizedBox(height: 10),
              Text(
                'Queue is empty',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.62),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Add songs to see them here',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.38),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return QueueList(
      artSize: compact ? 36 : 40,
      dismissible: true,
      reorderable: true,
    );
  }
}

class _LyricsDockPanel extends StatelessWidget {
  final Song? song;
  final bool slideOver;
  final VoidCallback? onClose;

  const _LyricsDockPanel({
    required this.song,
    required this.slideOver,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final current = song;
    if (current == null) {
      return KeyedSubtree(
        key: const ValueKey('desktop_dock_lyrics'),
        child: GlassPanel(
          borderRadius: BorderRadius.circular(22),
          child: Center(
            child: Text(
              'No track playing',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }

    return LyricsView(
      key: const ValueKey('desktop_dock_lyrics'),
      song: current,
      onBack: slideOver ? onClose : null,
      backLabel: 'Close',
    );
  }
}

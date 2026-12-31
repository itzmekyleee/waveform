import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:provider/provider.dart';

import '../providers/player_provider.dart';
import '../utils/constants.dart';
import 'glass_surface.dart';
import 'queue_actions_sheet.dart';
import 'queue_list.dart';

class QueueSidebar extends StatelessWidget {
  final bool compact;
  final double? width;

  const QueueSidebar({super.key, this.compact = false, this.width});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent =
        Color.lerp(theme.colorScheme.primary, Colors.white, 0.28) ??
        theme.colorScheme.primary;
    final queue = context.watch<PlayerProvider>().queue;
    final resolved =
        width ??
        (compact
            ? AppConstants.queueSidebarWidthCompact
            : AppConstants.queueSidebarWidthMedium);

    return SizedBox(
      width: resolved,
      child: SafeArea(
        left: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 0, 6),
          child: GlassPanel(
            borderRadius: BorderRadius.circular(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 16 : 18,
                    14,
                    12,
                    10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        PhosphorIconsBold.queue,
                        size: 16,
                        color: accent,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Up Next',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const Spacer(),
                      if (queue.isNotEmpty)
                        IconButton(
                          onPressed: () => showQueueActionsSheet(context),
                          tooltip: 'Queue actions',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                            maxWidth: 32,
                            maxHeight: 32,
                          ),
                          icon: Icon(
                            Icons.more_horiz_rounded,
                            size: 20,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.09),
                ),
                Expanded(child: _QueueBody(compact: compact)),
              ],
            ),
          ),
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
                size: 32,
                color: Colors.white.withValues(alpha: 0.26),
              ),
              const SizedBox(height: 8),
              Text(
                'Queue is empty',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.55),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // The sidebar is a peek, not a workbench: no swipe-to-remove, no drag
    // handles. Reordering lives in the full queue panel.
    return QueueList(
      artSize: compact ? 32 : 40,
      dismissible: false,
      reorderable: false,
    );
  }
}

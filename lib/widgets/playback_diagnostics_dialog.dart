import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../main.dart' show audioServiceInitError;
import '../providers/player_provider.dart';
import '../services/permission_service.dart';

/// Shows the live state of the audio session and media notification so
/// notification problems can be diagnosed on-device.
class PlaybackDiagnosticsDialog extends StatelessWidget {
  const PlaybackDiagnosticsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final handler = player.audioHandler;
    final theme = Theme.of(context);

    return AlertDialog(
      backgroundColor: theme.colorScheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 6),
      contentPadding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
      title: Row(
        children: [
          Icon(
            Icons.monitor_heart_outlined,
            size: 20,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 10),
          const Expanded(child: Text('Playback diagnostics')),
        ],
      ),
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
              _diagRow(
                context,
                'Notification channel',
                'com.waveform.audio.playback',
              ),
              const SizedBox(height: 8),
              StreamBuilder<MediaItem?>(
                stream: handler.mediaItem,
                builder: (context, snapshot) {
                  final item = snapshot.data;
                  return _diagRow(
                    context,
                    'Current media item',
                    item == null
                        ? 'none'
                        : '${item.title} — ${item.artist ?? ''}',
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
                  final controls = state.controls
                      .map((c) => c.label)
                      .join(', ');
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _diagRow(context, 'Playing', '${state.playing}'),
                      _diagRow(
                        context,
                        'Processing',
                        state.processingState.name,
                      ),
                      _diagRow(context, 'Queue index', '${state.queueIndex}'),
                      _diagRow(
                        context,
                        'Position',
                        '${state.updatePosition.inSeconds}s',
                      ),
                      _diagRow(
                        context,
                        'Controls',
                        controls.isEmpty ? 'none' : controls,
                      ),
                      _diagRow(
                        context,
                        'Compact actions',
                        state.androidCompactActionIndices?.join(', ') ??
                            'default',
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'If permission is granted but no notification appears on '
                  'MIUI/Xiaomi, also check: lock screen notifications, '
                  'battery = No restrictions, and Autostart.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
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

  Widget _diagRow(
    BuildContext context,
    String label,
    String value, {
    bool isError = false,
  }) {
    final theme = Theme.of(context);
    final color = isError
        ? theme.colorScheme.error
        : theme.colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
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
              style: TextStyle(fontSize: 12, height: 1.35, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

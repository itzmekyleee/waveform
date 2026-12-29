import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/playlist_model.dart';
import '../models/song_model.dart';
import '../providers/playlist_provider.dart';
import '../utils/helpers.dart';
import 'pressable_scale.dart';

const _confirmStart = Color(0xFF3D4F8F);
const _confirmEnd = Color(0xFF2B3A67);
const _dangerStart = Color(0xFFD64545);
const _dangerEnd = Color(0xFFA82828);

/// Opens the "New playlist" modal. When [addSong] is provided the new
/// playlist is created and the song is added to it in one step.
Future<Playlist?> showCreatePlaylistDialog(
  BuildContext context,
  PlaylistProvider provider, {
  Song? addSong,
  List<Song>? addSongs,
}) {
  final extraCount = (addSongs?.length ?? 0) + (addSong == null ? 0 : 1);
  final subtitle = switch (extraCount) {
    0 => 'Give this collection a name.',
    1 when addSong != null =>
      'Name it, and “${addSong.displayTitle}” will be added right away.',
    1 => 'Name it, and the song will be added right away.',
    _ => 'Name it, and $extraCount songs will be added right away.',
  };
  return showDialog<Playlist>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.58),
    builder: (_) => _PlaylistNameDialog<Playlist>(
      title: 'New playlist',
      subtitle: subtitle,
      hintText: 'Playlist name',
      confirmLabel: 'Create',
      icon: Icons.playlist_add_rounded,
      prefixIcon: Icons.queue_music_rounded,
      onSubmit: (name) async {
        final playlist = provider.createPlaylist(name);
        final songIds = <int>[
          if (addSong != null) addSong.id,
          if (addSongs != null) ...addSongs.map((s) => s.id),
        ];
        if (songIds.isNotEmpty) {
          await provider.addSongsToPlaylist(playlist.id, songIds);
        }
        return playlist;
      },
    ),
  );
}

Future<bool> showRenamePlaylistDialog(
  BuildContext context,
  Playlist playlist,
  PlaylistProvider provider,
) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.58),
    builder: (_) => _PlaylistNameDialog<bool>(
      title: 'Rename playlist',
      subtitle: 'Pick a new name for “${playlist.name}”.',
      initialValue: playlist.name,
      hintText: 'Playlist name',
      confirmLabel: 'Save',
      icon: Icons.edit_rounded,
      prefixIcon: Icons.drive_file_rename_outline_rounded,
      onSubmit: (name) async {
        await provider.renamePlaylist(playlist.id, name);
        return true;
      },
    ),
  );
  return result ?? false;
}

Future<bool> showDeletePlaylistDialog(
  BuildContext context,
  Playlist playlist,
  PlaylistProvider provider,
) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.58),
    builder: (_) =>
        _DeletePlaylistDialog(playlist: playlist, provider: provider),
  );
  return result ?? false;
}

class _DialogEntrance extends StatefulWidget {
  final Widget child;

  const _DialogEntrance({required this.child});

  @override
  State<_DialogEntrance> createState() => _DialogEntranceState();
}

class _DialogEntranceState extends State<_DialogEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    if (AppHelpers.reduceMotion) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: widget.child,
        ),
      ),
    );
  }
}

class _DialogSurface extends StatelessWidget {
  final Widget child;

  const _DialogSurface({required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(26);

    return Container(
      constraints: const BoxConstraints(maxWidth: 400),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF15161C) : Colors.white,
        borderRadius: radius,
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.09)
              : Colors.black.withValues(alpha: 0.06),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.16),
            blurRadius: 32,
            offset: const Offset(0, 14),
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
                          Colors.white.withValues(alpha: 0.045),
                          Colors.transparent,
                        ],
                        stops: const [0.0, 0.5],
                      ),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

class _DialogBadge extends StatelessWidget {
  final IconData icon;
  final bool danger;

  const _DialogBadge({required this.icon, this.danger = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = danger
        ? (isDark ? const Color(0xFFFF7A7A) : const Color(0xFFC03434))
        : (isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888));

    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.15 : 0.11),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.26 : 0.2),
          width: 0.7,
        ),
      ),
      child: Icon(icon, size: 22, color: accent),
    );
  }
}

class _DialogButtons extends StatelessWidget {
  final String confirmLabel;
  final VoidCallback? onCancel;
  final VoidCallback? onConfirm;
  final bool danger;
  final bool busy;

  const _DialogButtons({
    required this.confirmLabel,
    this.onCancel,
    this.onConfirm,
    this.danger = false,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final enabled = onConfirm != null && !busy;

    return Row(
      children: [
        Expanded(
          child: PressableScale(
            onTap: busy ? null : onCancel,
            pressedScale: 0.96,
            child: Container(
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.045),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.07)
                      : Colors.black.withValues(alpha: 0.05),
                  width: 0.6,
                ),
              ),
              child: Text(
                'Cancel',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 160),
            opacity: enabled ? 1 : 0.45,
            child: PressableScale(
              onTap: enabled ? onConfirm : null,
              pressedScale: 0.96,
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: danger
                        ? const [_dangerStart, _dangerEnd]
                        : const [_confirmStart, _confirmEnd],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: (danger ? _dangerStart : _confirmStart).withValues(
                        alpha: 0.32,
                      ),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        confirmLabel,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PlaylistNameDialog<T> extends StatefulWidget {
  final String title;
  final String subtitle;
  final String? initialValue;
  final String hintText;
  final String confirmLabel;
  final IconData icon;
  final IconData prefixIcon;
  final int maxLength;
  final Future<T> Function(String name) onSubmit;

  const _PlaylistNameDialog({
    required this.title,
    required this.subtitle,
    this.initialValue,
    required this.hintText,
    required this.confirmLabel,
    required this.icon,
    required this.prefixIcon,
    this.maxLength = 48,
    required this.onSubmit,
  });

  @override
  State<_PlaylistNameDialog<T>> createState() => _PlaylistNameDialogState<T>();
}

class _PlaylistNameDialogState<T> extends State<_PlaylistNameDialog<T>> {
  late final TextEditingController _controller;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue ?? '');
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _canSubmit => _controller.text.trim().isNotEmpty && !_submitting;

  Future<void> _submit() async {
    if (!_canSubmit) {
      if (_controller.text.trim().isEmpty) {
        HapticFeedback.lightImpact();
      }
      return;
    }
    final name = _controller.text.trim();
    setState(() => _submitting = true);
    final result = await widget.onSubmit(name);
    if (!mounted) return;
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: _DialogEntrance(
        child: _DialogSurface(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _DialogBadge(icon: widget.icon),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _controller,
                autofocus: true,
                maxLength: widget.maxLength,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submit(),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: widget.hintText,
                  hintStyle: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.55,
                    ),
                  ),
                  prefixIcon: Icon(
                    widget.prefixIcon,
                    size: 19,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.8,
                    ),
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 46,
                    minHeight: 20,
                  ),
                  filled: true,
                  fillColor: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.black.withValues(alpha: 0.035),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 15,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.09)
                          : Colors.black.withValues(alpha: 0.07),
                      width: 0.8,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: accent.withValues(alpha: 0.75),
                      width: 1.2,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _DialogButtons(
                confirmLabel: widget.confirmLabel,
                busy: _submitting,
                onCancel: () {
                  HapticFeedback.lightImpact();
                  Navigator.of(context).pop();
                },
                onConfirm: _canSubmit ? _submit : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeletePlaylistDialog extends StatefulWidget {
  final Playlist playlist;
  final PlaylistProvider provider;

  const _DeletePlaylistDialog({required this.playlist, required this.provider});

  @override
  State<_DeletePlaylistDialog> createState() => _DeletePlaylistDialogState();
}

class _DeletePlaylistDialogState extends State<_DeletePlaylistDialog> {
  bool _deleting = false;

  Future<void> _delete() async {
    if (_deleting) return;
    setState(() => _deleting = true);
    await widget.provider.deletePlaylist(widget.playlist.id);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final count = widget.playlist.songCount;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: _DialogEntrance(
        child: _DialogSurface(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _DialogBadge(
                    icon: Icons.delete_outline_rounded,
                    danger: true,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Delete playlist?',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'This cannot be undone.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : Colors.black.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.07)
                        : Colors.black.withValues(alpha: 0.05),
                    width: 0.6,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 17,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        '“${widget.playlist.name}” ($count '
                        '${count == 1 ? 'song' : 'songs'}) will be removed. '
                        'Your music files stay on this device.',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _DialogButtons(
                confirmLabel: 'Delete',
                danger: true,
                busy: _deleting,
                onCancel: () {
                  HapticFeedback.lightImpact();
                  Navigator.of(context).pop(false);
                },
                onConfirm: _delete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

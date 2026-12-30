import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/lyrics_model.dart';
import '../models/song_model.dart';
import '../services/lyrics_service.dart';
import 'song_actions_sheet.dart';

Future<LyricsSearchCandidate?> showLyricsSearchSheet(
  BuildContext context, {
  required Song song,
  required LyricsService service,
}) {
  return showGlassBottomSheet<LyricsSearchCandidate>(
    context,
    maxWidth: 460,
    builder: (_) => _LyricsSearchSheet(song: song, service: service),
  );
}

class _LyricsSearchSheet extends StatefulWidget {
  final Song song;
  final LyricsService service;

  const _LyricsSearchSheet({required this.song, required this.service});

  @override
  State<_LyricsSearchSheet> createState() => _LyricsSearchSheetState();
}

class _LyricsSearchSheetState extends State<_LyricsSearchSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  late final FocusNode _artistFocus;

  bool _searching = false;
  LyricsSearchResult? _result;
  String? _validationError;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(
      text: _initialQuery(widget.song.title, 'unknown title'),
    );
    _artistController = TextEditingController(
      text: _initialQuery(widget.song.artist, 'unknown artist'),
    );
    _artistFocus = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _search();
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _artistFocus.dispose();
    super.dispose();
  }

  String _initialQuery(String value, String unknownLabel) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == unknownLabel) return '';
    return trimmed;
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    _search();
  }

  Future<void> _search() async {
    final title = _titleController.text.trim();
    final artist = _artistController.text.trim();
    final requestId = ++_requestId;

    if (title.isEmpty && artist.isEmpty) {
      setState(() {
        _searching = false;
        _result = null;
        _validationError = 'Enter a song title or artist to search.';
      });
      return;
    }

    setState(() {
      _searching = true;
      _result = null;
      _validationError = null;
    });

    final result = await widget.service.searchLyrics(
      title,
      artist,
      durationMs: widget.song.durationMs,
    );
    if (!mounted || requestId != _requestId) return;
    setState(() {
      _searching = false;
      _result = result;
    });
  }

  void _select(LyricsSearchCandidate candidate) {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop(candidate);
  }

  void _clearValidation() {
    if (_validationError == null) return;
    setState(() => _validationError = null);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom;
    final available = media.size.height - bottomInset - media.padding.top - 48;
    final maxHeight = available.clamp(220.0, 640.0).toDouble();

    return AnimatedPadding(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context),
              const SizedBox(height: 16),
              _buildField(
                context,
                key: const ValueKey('lyrics_search_title'),
                controller: _titleController,
                label: 'Song title',
                hint: 'e.g. Yellow',
                icon: Icons.music_note_rounded,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _artistFocus.requestFocus(),
              ),
              const SizedBox(height: 10),
              _buildField(
                context,
                key: const ValueKey('lyrics_search_artist'),
                controller: _artistController,
                label: 'Artist',
                hint: 'e.g. Coldplay',
                icon: Icons.person_rounded,
                focusNode: _artistFocus,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 12),
              _buildSearchButton(context),
              const SizedBox(height: 14),
              _buildResults(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const accent = Color(0xFF5BB8A6);

    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: isDark ? 0.16 : 0.1),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: accent.withValues(alpha: isDark ? 0.26 : 0.18),
              width: 0.6,
            ),
          ),
          child: const Icon(Icons.search_rounded, size: 22, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'MANUAL MATCH',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.8,
                  color: accent,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Find lyrics',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).pop(),
          icon: Icon(
            Icons.close_rounded,
            size: 21,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildField(
    BuildContext context, {
    required Key key,
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    FocusNode? focusNode,
    TextInputAction? textInputAction,
    ValueChanged<String>? onSubmitted,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = scheme.onSurface.withValues(alpha: isDark ? 0.11 : 0.1);

    return TextField(
      key: key,
      controller: controller,
      focusNode: focusNode,
      textInputAction: textInputAction,
      textCapitalization: TextCapitalization.words,
      autocorrect: false,
      onChanged: (_) => _clearValidation(),
      onSubmitted: onSubmitted,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: scheme.onSurface,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 19),
        isDense: true,
        filled: true,
        fillColor: scheme.onSurface.withValues(alpha: isDark ? 0.055 : 0.035),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor, width: 0.8),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor, width: 0.8),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.4),
        ),
      ),
    );
  }

  Widget _buildSearchButton(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FilledButton.icon(
      key: const ValueKey('lyrics_search_submit'),
      onPressed: _searching ? null : _submit,
      icon: _searching
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.onPrimary,
              ),
            )
          : const Icon(Icons.search_rounded, size: 19),
      label: Text(_searching ? 'Searching…' : 'Search online'),
      style: FilledButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        disabledBackgroundColor: scheme.primary.withValues(alpha: 0.55),
        disabledForegroundColor: scheme.onPrimary.withValues(alpha: 0.8),
        padding: const EdgeInsets.symmetric(vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildResults(BuildContext context) {
    if (_searching) {
      return const _SearchMessagePanel(
        icon: Icons.manage_search_rounded,
        title: 'Searching lyrics…',
        message: 'Looking for synced and plain lyrics online.',
        showProgress: true,
      );
    }
    if (_validationError != null) {
      return _SearchMessagePanel(
        icon: Icons.edit_rounded,
        title: 'Enter a search query',
        message: _validationError!,
      );
    }

    final result = _result;
    if (result == null) return const SizedBox.shrink();

    if (result.status == LyricsSearchStatus.failed) {
      return _SearchMessagePanel(
        icon: Icons.cloud_off_rounded,
        title: 'Could not search',
        message: result.message ?? "Couldn't search for lyrics.",
        actionLabel: 'Try again',
        onAction: _search,
      );
    }
    if (result.status == LyricsSearchStatus.empty) {
      return _SearchMessagePanel(
        icon: Icons.search_off_rounded,
        title: 'No matches found',
        message:
            result.message ??
            'Try a shorter title, check the spelling, or search by artist.',
        actionLabel: 'Search again',
        onAction: _search,
      );
    }

    final candidates = result.candidates;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 8),
          child: Text(
            candidates.length == 1
                ? '1 result — tap to save offline'
                : '${candidates.length} results — tap one to save offline',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: Theme.of(
                context,
              ).colorScheme.onSurfaceVariant.withValues(alpha: 0.85),
            ),
          ),
        ),
        for (var i = 0; i < candidates.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _SearchResultTile(
            key: ValueKey('lyrics_candidate_$i'),
            candidate: candidates[i],
            onTap: () => _select(candidates[i]),
          ),
        ],
      ],
    );
  }
}

class _SearchResultTile extends StatelessWidget {
  final LyricsSearchCandidate candidate;
  final VoidCallback onTap;

  const _SearchResultTile({
    super.key,
    required this.candidate,
    required this.onTap,
  });

  String _subtitle() {
    final parts = <String>[
      candidate.artist.isEmpty ? 'Unknown artist' : candidate.artist,
      if (candidate.album.isNotEmpty) candidate.album,
      if (candidate.durationMs > 0) _formatDuration(candidate.durationMs),
    ];
    return parts.join(' • ');
  }

  String _formatDuration(int durationMs) {
    final totalSeconds = (durationMs / 1000).round();
    final minutes = totalSeconds ~/ 60;
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final tint = candidate.hasSyncedLyrics
        ? const Color(0xFF5BB8A6)
        : (isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888));
    final icon = candidate.instrumental
        ? Icons.music_note_rounded
        : candidate.hasSyncedLyrics
        ? Icons.graphic_eq_rounded
        : Icons.notes_rounded;
    final kindLabel = candidate.instrumental
        ? 'Instrumental'
        : candidate.hasSyncedLyrics
        ? 'Synced'
        : 'Plain lyrics';

    return Material(
      color: scheme.onSurface.withValues(alpha: isDark ? 0.045 : 0.03),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(
          color: scheme.onSurface.withValues(alpha: isDark ? 0.08 : 0.07),
          width: 0.7,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: isDark ? 0.14 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: tint.withValues(alpha: isDark ? 0.24 : 0.18),
                    width: 0.6,
                  ),
                ),
                child: Icon(icon, size: 20, color: tint),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      candidate.title.isEmpty ? 'Untitled' : candidate.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _subtitle(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.9),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        _SearchBadge(label: kindLabel, color: tint),
                        _SearchBadge(
                          label: candidate.source.label,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _SearchBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.13 : 0.09),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.22 : 0.16),
          width: 0.6,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
          color: color,
        ),
      ),
    );
  }
}

class _SearchMessagePanel extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final bool showProgress;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _SearchMessagePanel({
    required this.icon,
    required this.title,
    required this.message,
    this.showProgress = false,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: isDark ? 0.035 : 0.025),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: scheme.onSurface.withValues(alpha: isDark ? 0.07 : 0.06),
          width: 0.7,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showProgress)
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.primary,
              ),
            )
          else
            Icon(
              icon,
              size: 28,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
            ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

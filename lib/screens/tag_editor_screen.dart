import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/song_model.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../services/metadata_editor_service.dart';
import '../theme/transitions.dart';
import '../widgets/album_art.dart';
import '../widgets/app_toast.dart';

class TagEditorScreen extends StatefulWidget {
  final List<Song> songs;

  const TagEditorScreen({super.key, required this.songs});

  static Future<bool?> open(BuildContext context, List<Song> songs) {
    return openModalScreen<bool>(context, TagEditorScreen(songs: songs));
  }

  @override
  State<TagEditorScreen> createState() => _TagEditorScreenState();
}

class _TagEditorScreenState extends State<TagEditorScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  late final TextEditingController _albumController;
  late final TextEditingController _genreController;
  bool _saving = false;
  String? _error;

  bool get _batch => widget.songs.length > 1;

  @override
  void initState() {
    super.initState();
    final song = widget.songs.isNotEmpty ? widget.songs.first : null;
    _titleController = TextEditingController(
      text: _batch ? '' : (song?.title ?? ''),
    );
    _artistController = TextEditingController(
      text: _batch ? '' : (song?.artist ?? ''),
    );
    _albumController = TextEditingController(
      text: _batch ? '' : (song?.album ?? ''),
    );
    _genreController = TextEditingController(
      text: _batch ? '' : (song?.genre ?? ''),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _albumController.dispose();
    _genreController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _titleController.text.trim();
    final artist = _artistController.text.trim();
    final album = _albumController.text.trim();
    final genre = _genreController.text.trim();

    if (!_batch && title.isEmpty) {
      setState(() => _error = 'Title cannot be empty.');
      return;
    }
    if (_batch &&
        title.isEmpty &&
        artist.isEmpty &&
        album.isEmpty &&
        genre.isEmpty) {
      setState(() => _error = 'Fill in at least one field to apply.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });

    final updated = <Song>[];
    for (final song in widget.songs) {
      final nextTitle = _batch ? (title.isEmpty ? song.title : title) : title;
      final nextArtist = _batch
          ? (artist.isEmpty ? song.artist : artist)
          : artist;
      final nextAlbum = _batch ? (album.isEmpty ? song.album : album) : album;
      final nextGenre = _batch ? (genre.isEmpty ? song.genre : genre) : genre;
      updated.add(
        song.copyWith(
          title: nextTitle,
          artist: nextArtist,
          album: nextAlbum,
          genre: nextGenre,
        ),
      );
    }

    final library = context.read<LibraryProvider>();
    final player = context.read<PlayerProvider>();
    await library.updateSongsMetadata(updated);
    player.refreshMetadataFromStorage();

    var fileTagsUpdated = 0;
    for (final song in updated) {
      final result = await MetadataEditorService.updateMediaStore(song);
      if (result.fileUpdated) fileTagsUpdated++;
    }

    if (!mounted) return;
    final message = _batch
        ? (fileTagsUpdated > 0
              ? 'Updated ${updated.length} songs'
              : 'Saved ${updated.length} songs to library')
        : (fileTagsUpdated > 0 ? 'Tags updated' : 'Saved to library');
    showAppToast(
      context,
      message,
      icon: Icons.check_rounded,
      severity: ToastSeverity.success,
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 14, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).maybePop(),
                    tooltip: 'Back',
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      color: scheme.onSurface,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _batch
                              ? 'Edit ${widget.songs.length} songs'
                              : 'Edit tags',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          _batch
                              ? 'Leave a field empty to keep existing values'
                              : 'Update how this track appears in Waveform',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!_batch) _TrackPreview(song: widget.songs.first),
                    if (_batch)
                      Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: isDark ? 0.1 : 0.07),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 17,
                              color: accent,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'Only filled-in fields will overwrite the '
                                'selected songs.',
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.35,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    _TagField(
                      label: 'Title',
                      hint: _batch ? 'Keep existing titles' : 'Track title',
                      controller: _titleController,
                      icon: Icons.music_note_rounded,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 12),
                    _TagField(
                      label: 'Artist',
                      hint: _batch ? 'Keep existing artists' : 'Artist name',
                      controller: _artistController,
                      icon: Icons.person_rounded,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 12),
                    _TagField(
                      label: 'Album',
                      hint: _batch ? 'Keep existing albums' : 'Album name',
                      controller: _albumController,
                      icon: Icons.album_rounded,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 12),
                    _TagField(
                      label: 'Genre',
                      hint: _batch ? 'Keep existing genres' : 'Genre',
                      controller: _genreController,
                      icon: Icons.local_offer_rounded,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _save(),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Text(
                      'Waveform stores your edits locally. On Android it also '
                      'asks the system library to update the file tags when '
                      'the OS allows it.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                child: SizedBox(
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: scheme.onPrimary,
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 20),
                    label: Text(_saving ? 'Saving…' : 'Save changes'),
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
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
}

class _TrackPreview extends StatelessWidget {
  final Song song;

  const _TrackPreview({required this.song});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131419) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.06),
          width: 0.7,
        ),
      ),
      child: Row(
        children: [
          AlbumArtWidget(
            albumId: song.albumId,
            title: song.displayTitle,
            artist: song.displayArtist,
            filePath: song.filePath,
            contentUri: song.contentUri,
            size: 52,
            borderRadius: 12,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  song.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  song.filePath,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TagField extends StatelessWidget {
  final String label;
  final String hint;
  final TextEditingController controller;
  final IconData icon;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;

  const _TagField({
    required this.label,
    required this.hint,
    required this.controller,
    required this.icon,
    required this.textInputAction,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 7),
          child: Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
        ),
        TextField(
          controller: controller,
          textInputAction: textInputAction,
          textCapitalization: TextCapitalization.words,
          onSubmitted: onSubmitted,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
            color: scheme.onSurface,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              fontSize: 14,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.55),
            ),
            prefixIcon: Icon(icon, size: 19, color: scheme.onSurfaceVariant),
            filled: true,
            fillColor: isDark ? const Color(0xFF131419) : Colors.white,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.07),
                width: 0.7,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: scheme.primary.withValues(alpha: 0.65),
                width: 1.2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

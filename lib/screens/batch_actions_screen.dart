import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/song_model.dart';
import '../providers/library_provider.dart';
import '../providers/playlist_provider.dart';
import '../widgets/album_art.dart';
import '../widgets/app_toast.dart';
import '../widgets/add_to_playlist_sheet.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/subscreen_header.dart';
import 'tag_editor_screen.dart';

class BatchActionsScreen extends StatefulWidget {
  const BatchActionsScreen({super.key});

  @override
  State<BatchActionsScreen> createState() => _BatchActionsScreenState();
}

class _BatchActionsScreenState extends State<BatchActionsScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<int> _selectedIds = {};
  String _query = '';
  bool _busy = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Song> _sortedLibrary(LibraryProvider library) {
    final songs = List<Song>.from(library.allSongs);
    songs.sort(
      (a, b) =>
          a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase()),
    );
    return songs;
  }

  List<Song> _filterSongs(List<Song> songs) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return songs;
    return songs.where((song) {
      return song.displayTitle.toLowerCase().contains(query) ||
          song.displayArtist.toLowerCase().contains(query) ||
          song.displayAlbum.toLowerCase().contains(query);
    }).toList();
  }

  Future<void> _editTags(List<Song> songs) async {
    if (_busy || songs.isEmpty) return;
    final updated = await TagEditorScreen.open(context, songs);
    if (updated == true && mounted) {
      setState(() => _selectedIds.clear());
    }
  }

  Future<void> _removeSongs(List<Song> songs) async {
    if (_busy || songs.isEmpty) return;
    final count = songs.length;
    final confirmed = await showWaveformConfirmDialog(
      context,
      title: 'Hide $count song${count == 1 ? '' : 's'} from library?',
      message:
          'The selected songs will be removed from Waveform, along with their '
          'playlist and favorite entries. Audio files on your device are not '
          'deleted.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    final library = context.read<LibraryProvider>();
    final playlistProvider = context.read<PlaylistProvider>();
    try {
      await library.removeSongsFromLibrary(songs);
      playlistProvider.loadPlaylists();
      if (!mounted) return;
      setState(() {
        _selectedIds.clear();
        _busy = false;
      });
      showAppToast(
        context,
        'Removed $count song${count == 1 ? '' : 's'} from library',
        icon: Icons.check_rounded,
        severity: ToastSeverity.success,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(
        context,
        'Could not remove songs',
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
    final allSongs = _sortedLibrary(library);
    final visible = _filterSongs(allSongs);
    final selectedSongs = [
      for (final song in allSongs)
        if (_selectedIds.contains(song.id)) song,
    ];
    final allVisibleSelected =
        visible.isNotEmpty &&
        visible.every((song) => _selectedIds.contains(song.id));

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            SubscreenHeader(
              title: 'Batch Actions',
              subtitle: selectedSongs.isEmpty
                  ? 'Select songs to tag, organize, or hide'
                  : '${selectedSongs.length} selected',
              trailing: visible.isEmpty
                  ? null
                  : TextButton(
                      onPressed: _busy
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                final visibleIds = visible
                                    .map((song) => song.id)
                                    .toSet();
                                if (allVisibleSelected) {
                                  _selectedIds.removeAll(visibleIds);
                                } else {
                                  _selectedIds.addAll(visibleIds);
                                }
                              });
                            },
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.primary,
                        visualDensity: VisualDensity.compact,
                      ),
                      child: Text(allVisibleSelected ? 'Clear' : 'Select all'),
                    ),
            ),
            if (_busy)
              LinearProgressIndicator(
                minHeight: 2,
                color: scheme.primary,
                backgroundColor: Colors.transparent,
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF131419) : Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.07)
                        : Colors.black.withValues(alpha: 0.06),
                    width: 0.7,
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  style: TextStyle(fontSize: 14, color: scheme.onSurface),
                  decoration: InputDecoration(
                    hintText: 'Search songs',
                    hintStyle: TextStyle(
                      fontSize: 14,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: scheme.onSurfaceVariant,
                    ),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
            ),
            Expanded(
              child: allSongs.isEmpty
                  ? _buildEmpty(
                      context,
                      title: 'Your library is empty',
                      message:
                          'Rescan your music folder from Settings to start '
                          'selecting songs.',
                    )
                  : visible.isEmpty
                  ? _buildEmpty(
                      context,
                      title: 'No matches',
                      message:
                          'No songs match “${_query.trim()}”. Try a different '
                          'title, artist, or album.',
                    )
                  : ListView.builder(
                      padding: EdgeInsets.fromLTRB(
                        8,
                        4,
                        8,
                        selectedSongs.isEmpty ? 32 : 150,
                      ),
                      physics: const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        final song = visible[index];
                        final selected = _selectedIds.contains(song.id);
                        return _SelectableSongRow(
                          key: ValueKey('batch_song_${song.id}'),
                          song: song,
                          selected: selected,
                          onTap: _busy
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    if (selected) {
                                      _selectedIds.remove(song.id);
                                    } else {
                                      _selectedIds.add(song.id);
                                    }
                                  });
                                },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: selectedSongs.isEmpty
          ? null
          : SafeArea(
              top: false,
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF17181E) : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.09)
                        : Colors.black.withValues(alpha: 0.06),
                    width: 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.42 : 0.1,
                      ),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 2, bottom: 8),
                      child: Text(
                        '${selectedSongs.length} '
                        'song${selectedSongs.length == 1 ? '' : 's'} selected',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _BatchActionButton(
                            icon: Icons.playlist_add_rounded,
                            label: 'Playlist',
                            color: isDark
                                ? const Color(0xFF9FB0E8)
                                : const Color(0xFF314888),
                            onTap: _busy
                                ? null
                                : () => showAddToPlaylistSheetForSongs(
                                    context,
                                    selectedSongs,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _BatchActionButton(
                            icon: Icons.edit_note_rounded,
                            label: 'Edit tags',
                            color: const Color(0xFF5BB8A6),
                            onTap: _busy
                                ? null
                                : () => _editTags(selectedSongs),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _BatchActionButton(
                            icon: Icons.delete_outline_rounded,
                            label: 'Remove',
                            color: isDark
                                ? const Color(0xFFFF7A7A)
                                : const Color(0xFFC03434),
                            onTap: _busy
                                ? null
                                : () => _removeSongs(selectedSongs),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildEmpty(
    BuildContext context, {
    required String title,
    required String message,
  }) {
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
                Icons.checklist_rounded,
                size: 34,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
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

class _SelectableSongRow extends StatelessWidget {
  final Song song;
  final bool selected;
  final VoidCallback? onTap;

  const _SelectableSongRow({
    super.key,
    required this.song,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: selected
                  ? accent.withValues(alpha: isDark ? 0.12 : 0.08)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                AlbumArtWidget(
                  albumId: song.albumId,
                  title: song.displayTitle,
                  artist: song.displayArtist,
                  filePath: song.filePath,
                  contentUri: song.contentUri,
                  size: 46,
                  borderRadius: 11,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.displayTitle,
                        maxLines: 1,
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
                        song.displayArtist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 170),
                  curve: Curves.easeOutCubic,
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? accent : Colors.transparent,
                    border: Border.all(
                      color: selected
                          ? accent
                          : scheme.onSurfaceVariant.withValues(alpha: 0.55),
                      width: 1.5,
                    ),
                  ),
                  child: selected
                      ? Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: isDark
                              ? const Color(0xFF10131C)
                              : Colors.white,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BatchActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  const _BatchActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.14 : 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: color.withValues(alpha: isDark ? 0.24 : 0.18),
                width: 0.6,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 19, color: color),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

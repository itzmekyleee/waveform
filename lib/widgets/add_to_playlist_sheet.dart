import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/playlist_model.dart';
import '../models/song_model.dart';
import '../providers/library_provider.dart';
import '../providers/playlist_provider.dart';
import 'album_art.dart';
import 'app_toast.dart';
import 'playlist_cover.dart';
import 'playlist_dialogs.dart';
import 'song_actions_sheet.dart';

/// Opens a bottom sheet for adding [song] to an existing playlist or a brand
/// new one.
Future<void> showAddToPlaylistSheet(BuildContext context, Song song) {
  return showAddToPlaylistSheetForSongs(context, [song]);
}

/// Opens the playlist picker for a batch of [songs].
Future<void> showAddToPlaylistSheetForSongs(
  BuildContext context,
  List<Song> songs,
) {
  if (songs.isEmpty) return Future.value();
  final hostContext = context;
  final provider = context.read<PlaylistProvider>();
  return showGlassBottomSheet(
    hostContext,
    builder: (_) => _AddToPlaylistContent(
      songs: List<Song>.unmodifiable(songs),
      provider: provider,
      hostContext: hostContext,
    ),
  );
}

class _AddToPlaylistContent extends StatelessWidget {
  final List<Song> songs;
  final PlaylistProvider provider;
  final BuildContext hostContext;

  const _AddToPlaylistContent({
    required this.songs,
    required this.provider,
    required this.hostContext,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final library = context.watch<LibraryProvider>();
    final playlists = provider.playlists;
    final songById = {for (final s in library.allSongs) s.id: s};
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);
    final primary = songs.first;
    final isBatch = songs.length > 1;
    final selectedIds = songs.map((song) => song.id).toSet();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
          child: Row(
            children: [
              AlbumArtWidget(
                albumId: primary.albumId,
                title: primary.displayTitle,
                artist: primary.displayArtist,
                filePath: primary.filePath,
                contentUri: primary.contentUri,
                size: 48,
                borderRadius: 13,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ADD TO PLAYLIST',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.8,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isBatch
                          ? '${songs.length} songs'
                          : primary.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isBatch
                          ? 'Choose a playlist for these tracks'
                          : primary.displayArtist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
          child: Divider(
            height: 1,
            thickness: 0.6,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.07),
          ),
        ),
        SheetActionTile(
          icon: Icons.playlist_add_rounded,
          label: 'New playlist',
          subtitle: isBatch
              ? 'Create one and add these songs'
              : 'Create one and add this song',
          onTap: () async {
            final created = await showCreatePlaylistDialog(
              hostContext,
              provider,
              addSong: isBatch ? null : primary,
              addSongs: isBatch ? songs : null,
            );
            if (created != null && hostContext.mounted) {
              showAppToast(
                hostContext,
                isBatch
                    ? 'Added ${songs.length} songs to “${created.name}”'
                    : 'Added to “${created.name}”',
                icon: Icons.playlist_add_check_rounded,
                severity: ToastSeverity.success,
              );
            }
          },
        ),
        if (playlists.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
            child: Text(
              'You don’t have any playlists yet. Create one above to start '
              'collecting songs.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.85,
                ),
              ),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
            child: Text(
              'YOUR PLAYLISTS',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.8,
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.75,
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.36,
            ),
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 4),
              itemCount: playlists.length,
              itemBuilder: (context, index) {
                final playlist = playlists[index];
                final songs = [
                  for (final id in playlist.songIds)
                    if (songById[id] != null) songById[id]!,
                ];
                return _PlaylistPickerTile(
                  playlist: playlist,
                  songs: songs,
                  alreadyAdded: playlist.songIds.isNotEmpty &&
                      selectedIds.every(playlist.songIds.contains),
                  onTap: () => _addToPlaylist(context, playlist),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _addToPlaylist(
    BuildContext sheetContext,
    Playlist playlist,
  ) async {
    final missingIds = [
      for (final song in songs)
        if (!playlist.songIds.contains(song.id)) song.id,
    ];
    final sheetNavigator = Navigator.of(sheetContext);
    if (missingIds.isEmpty) {
      HapticFeedback.lightImpact();
      sheetNavigator.pop();
      if (hostContext.mounted) {
        showAppToast(
          hostContext,
          songs.length == 1
              ? 'Already in “${playlist.name}”'
              : 'All ${songs.length} songs are already in “${playlist.name}”',
          icon: Icons.info_rounded,
          severity: ToastSeverity.info,
        );
      }
      return;
    }

    HapticFeedback.lightImpact();
    await provider.addSongsToPlaylist(playlist.id, missingIds);
    if (sheetNavigator.mounted) sheetNavigator.pop();
    if (hostContext.mounted) {
      final message = songs.length == 1
          ? 'Added to “${playlist.name}”'
          : missingIds.length == songs.length
          ? 'Added ${songs.length} songs to “${playlist.name}”'
          : 'Added ${missingIds.length} of ${songs.length} songs to '
                '“${playlist.name}”';
      showAppToast(
        hostContext,
        message,
        icon: Icons.playlist_add_check_rounded,
        severity: ToastSeverity.success,
      );
    }
  }
}

class _PlaylistPickerTile extends StatelessWidget {
  final Playlist playlist;
  final List<Song> songs;
  final bool alreadyAdded;
  final VoidCallback onTap;

  const _PlaylistPickerTile({
    required this.playlist,
    required this.songs,
    required this.alreadyAdded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);
    final count = playlist.songCount;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              PlaylistCover(
                songs: songs,
                size: 42,
                borderRadius: 12,
                fallbackGradient: const [Color(0xFF4F63AE), Color(0xFF2B3A67)],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$count ${count == 1 ? 'song' : 'songs'}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: alreadyAdded ? 0.16 : 0.08),
                  border: Border.all(
                    color: accent.withValues(alpha: alreadyAdded ? 0.4 : 0.16),
                    width: 0.7,
                  ),
                ),
                child: Icon(
                  alreadyAdded ? Icons.check_rounded : Icons.add_rounded,
                  size: 18,
                  color: accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

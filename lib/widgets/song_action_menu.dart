import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/song_model.dart';
import '../providers/player_provider.dart';
import '../providers/playlist_provider.dart';
import '../screens/lyrics_screen.dart';
import '../screens/tag_editor_screen.dart';
import 'add_to_playlist_sheet.dart';
import 'app_toast.dart';
import 'song_actions_sheet.dart';
import 'song_sheet_header.dart';

/// Opens the standard song action sheet with playback, playlist, and favorite
/// actions. Pass [removeFromPlaylistId] when opened from inside a playlist.
void showSongMenu(
  BuildContext context,
  Song song, {
  String? removeFromPlaylistId,
}) {
  final playlistProvider = context.read<PlaylistProvider>();
  final player = context.read<PlayerProvider>();
  final isFavorite = playlistProvider.isFavorite(song.id);

  showSongActionsSheet(
    context,
    header: SongSheetHeader(song: song),
    actions: [
      (
        icon: Icons.skip_next_rounded,
        label: 'Play next',
        onTap: () => player.playNext(song),
      ),
      (
        icon: Icons.queue_music_rounded,
        label: 'Add to queue',
        onTap: () async {
          await player.addToQueue(song);
          if (context.mounted) {
            showAppToast(
              context,
              'Added to queue',
              icon: Icons.queue_music_rounded,
              severity: ToastSeverity.success,
            );
          }
        },
      ),
      (
        icon: Icons.playlist_add_rounded,
        label: 'Add to Playlist',
        onTap: () => showAddToPlaylistSheet(context, song),
      ),
      (
        icon: Icons.lyrics_rounded,
        label: 'Lyrics',
        onTap: () => LyricsScreen.open(context, song),
      ),
      (
        icon: Icons.edit_note_rounded,
        label: 'Edit tags',
        onTap: () => TagEditorScreen.open(context, [song]),
      ),
      (
        icon: isFavorite
            ? Icons.favorite_rounded
            : Icons.favorite_border_rounded,
        label: isFavorite ? 'Remove from Favorites' : 'Add to Favorites',
        onTap: () async {
          await playlistProvider.toggleFavorite(song.id);
          if (context.mounted) {
            showAppToast(
              context,
              isFavorite ? 'Removed from favorites' : 'Added to favorites',
              icon: Icons.favorite_rounded,
              severity: ToastSeverity.success,
            );
          }
        },
      ),
      if (removeFromPlaylistId != null)
        (
          icon: Icons.playlist_remove_rounded,
          label: 'Remove from Playlist',
          onTap: () async {
            await playlistProvider.removeSongFromPlaylist(
              removeFromPlaylistId,
              song.id,
            );
            if (context.mounted) {
              showAppToast(
                context,
                'Removed from playlist',
                icon: Icons.playlist_remove_rounded,
                severity: ToastSeverity.info,
              );
            }
          },
        ),
    ],
  );
}

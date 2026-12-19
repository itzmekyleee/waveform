import 'package:flutter/material.dart';

import '../models/smart_playlist.dart';
import '../models/song_model.dart';
import 'album_art.dart';

const kPlaylistIndigoStart = Color(0xFF4F63AE);
const kPlaylistIndigoEnd = Color(0xFF2B3A67);

List<Color> smartPlaylistGradient(SmartPlaylistType type) {
  return switch (type) {
    SmartPlaylistType.recentlyAdded => const [
      Color(0xFF4A65C8),
      Color(0xFF273A86),
    ],
    SmartPlaylistType.mostPlayed => const [
      Color(0xFFC94A5A),
      Color(0xFF82222F),
    ],
    SmartPlaylistType.recentlyPlayed => const [
      Color(0xFF2B8F7E),
      Color(0xFF115348),
    ],
    SmartPlaylistType.recentAlbums => const [
      Color(0xFF8860D4),
      Color(0xFF4C3186),
    ],
    SmartPlaylistType.recentArtists => const [
      Color(0xFFDD7A38),
      Color(0xFF93451A),
    ],
  };
}

/// Cover art for a playlist: a single album cover when there is one song,
/// a 2x2 mosaic for a few songs, or a tinted gradient icon when empty.
class PlaylistCover extends StatelessWidget {
  final List<Song> songs;
  final double size;
  final double borderRadius;
  final IconData fallbackIcon;
  final List<Color> fallbackGradient;
  final bool elevated;

  const PlaylistCover({
    super.key,
    required this.songs,
    this.size = 54,
    this.borderRadius = 14,
    this.fallbackIcon = Icons.queue_music_rounded,
    this.fallbackGradient = const [Color(0xFF4F63AE), Color(0xFF2B3A67)],
    this.elevated = false,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);

    Widget content;
    if (songs.isEmpty) {
      content = _gradientFallback();
    } else if (songs.length == 1) {
      final song = songs.first;
      content = AlbumArtWidget(
        albumId: song.albumId,
        title: song.displayTitle,
        artist: song.displayArtist,
        filePath: song.filePath,
        contentUri: song.contentUri,
        size: size,
        borderRadius: 0,
        querySize: 160,
      );
    } else {
      final cells = List<Song?>.generate(
        4,
        (i) => i < songs.length ? songs[i] : null,
      );
      content = Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: _mosaicCell(cells[0])),
                const SizedBox(width: 1),
                Expanded(child: _mosaicCell(cells[1])),
              ],
            ),
          ),
          const SizedBox(height: 1),
          Expanded(
            child: Row(
              children: [
                Expanded(child: _mosaicCell(cells[2])),
                const SizedBox(width: 1),
                Expanded(child: _mosaicCell(cells[3])),
              ],
            ),
          ),
        ],
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
          width: 0.8,
        ),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius - 0.8),
        child: content,
      ),
    );
  }

  Widget _gradientFallback() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: fallbackGradient,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: -size * 0.22,
            top: -size * 0.24,
            child: Icon(
              fallbackIcon,
              size: size * 0.72,
              color: Colors.white.withValues(alpha: 0.08),
            ),
          ),
          Center(
            child: Icon(
              fallbackIcon,
              size: size * 0.42,
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mosaicCell(Song? song) {
    if (song == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: fallbackGradient,
          ),
        ),
        child: Center(
          child: Icon(
            Icons.music_note_rounded,
            size: size * 0.18,
            color: Colors.white.withValues(alpha: 0.55),
          ),
        ),
      );
    }
    return AlbumArtWidget(
      albumId: song.albumId,
      title: song.displayTitle,
      artist: song.displayArtist,
      filePath: song.filePath,
      contentUri: song.contentUri,
      size: size / 2,
      borderRadius: 0,
      querySize: 128,
    );
  }
}

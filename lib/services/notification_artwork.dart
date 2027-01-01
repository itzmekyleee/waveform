import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../models/song_model.dart';
import 'metadata_extractor.dart';
import 'scanner_service.dart';

/// Resolves artworks for the Android media notification and stores them as
/// local files.
///
/// Android's legacy `content://media/external/audio/albumart/<id>` provider is
/// unreliable on modern Android releases, and audio_service needs a readable
/// file/content URI when it builds the notification's large icon. Without one
/// the system media card can fall back to a blank white surface. This store
/// uses the same artwork sources as the in-app UI, writes them to the app cache
/// and supplies a bundled fallback image when a song has no embedded artwork.
class NotificationArtworkStore {
  NotificationArtworkStore({this.scanner, this.cacheDirProvider});

  final ScannerService? scanner;
  final Future<Directory> Function()? cacheDirProvider;

  final Map<int, String> _songArtworkPaths = {};
  final Map<int, Future<String?>> _songArtworkFutures = {};
  final Set<int> _failedSongs = {};

  String? _fallbackArtworkPath;
  Future<String?>? _fallbackArtworkFuture;

  /// Artwork path to put on a [MediaItem], preferring resolved song art and
  /// falling back to the bundled image so the notification always has a large
  /// icon.
  String? artworkPathFor(int songId) =>
      _songArtworkPaths[songId] ?? _fallbackArtworkPath;

  String? songArtworkPathFor(int songId) => _songArtworkPaths[songId];

  Future<String?> ensureFallbackArtwork() {
    final cached = _fallbackArtworkPath;
    if (cached != null && File(cached).existsSync()) {
      return Future.value(cached);
    }
    return _fallbackArtworkFuture ??= _prepareFallbackArtwork();
  }

  Future<String?> resolveSongArtwork(Song song) async {
    final cached = _songArtworkPaths[song.id];
    if (cached != null && File(cached).existsSync()) return cached;
    if (_failedSongs.contains(song.id)) return null;

    final future = _songArtworkFutures[song.id] ??= _prepareSongArtwork(song);
    String? path;
    try {
      path = await future;
    } catch (e) {
      debugPrint('Notification artwork error: $e');
      path = null;
    } finally {
      _songArtworkFutures.remove(song.id);
    }

    if (path != null && path.isNotEmpty) {
      _songArtworkPaths[song.id] = path;
      return path;
    }
    _failedSongs.add(song.id);
    return null;
  }

  Future<String?> _prepareFallbackArtwork() async {
    try {
      final data = await rootBundle.load(
        'assets/icons/notification_fallback.png',
      );
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final path = await _writeArtworkFile(
        'fallback_${_artworkSignature(bytes)}.png',
        bytes,
      );
      _fallbackArtworkPath = path;
      return path;
    } catch (e) {
      debugPrint('Notification fallback artwork error: $e');
      return null;
    }
  }

  Future<String?> _prepareSongArtwork(Song song) async {
    final bytes = await _loadArtworkBytes(song);
    if (bytes == null || bytes.isEmpty) return null;
    return _writeArtworkFile(
      'song_${song.id}_${_artworkSignature(bytes)}.img',
      bytes,
    );
  }

  Future<Uint8List?> _loadArtworkBytes(Song song) async {
    final scanner = this.scanner;
    final albumId = song.albumId;
    try {
      if (scanner != null && albumId != null && albumId > 0) {
        final albumArt = await scanner.getAlbumArt(albumId, size: 512);
        if (albumArt != null && albumArt.isNotEmpty) return albumArt;
      }
      if (scanner != null && song.filePath.isNotEmpty) {
        final songArt = await scanner.getSongArtwork(
          song.filePath,
          contentUri: song.contentUri,
        );
        if (songArt != null && songArt.isNotEmpty) return songArt;
        return null;
      }
      final meta = await MetadataExtractor.getMediaMetadata(
        filePath: song.filePath,
        contentUri: song.contentUri,
      );
      final art = meta?.artwork;
      if (art != null && art.isNotEmpty) return art;
    } catch (e) {
      debugPrint('Notification artwork load error: $e');
    }
    return null;
  }

  Future<String> _writeArtworkFile(String name, Uint8List bytes) async {
    final directory = await _artworkDirectory();
    final file = File('${directory.path}${Platform.pathSeparator}$name');
    if (!await file.exists() || await file.length() != bytes.length) {
      await file.writeAsBytes(bytes, flush: true);
    }
    return file.path;
  }

  Future<Directory> _artworkDirectory() async {
    final provider = cacheDirProvider;
    final base = provider != null
        ? await provider()
        : await getTemporaryDirectory();
    final directory = Directory(
      '${base.path}${Platform.pathSeparator}waveform_notification_art',
    );
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  String _artworkSignature(Uint8List bytes) {
    var hash = 2166136261;
    for (final byte in bytes) {
      hash ^= byte;
      hash = (hash * 16777619) & 0xFFFFFFFF;
    }
    return '${bytes.length}_${hash.toRadixString(16)}';
  }
}

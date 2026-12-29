import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/song_model.dart';

/// Reads embedded ReplayGain track gain tags from local audio files and caches
/// the result per song so repeat plays do not re-read the file.
class ReplayGainService {
  static const int _headBytes = 512 * 1024;
  static const int _tailBytes = 256 * 1024;

  static final RegExp _trackGainPattern = RegExp(
    r'replaygain_track_gain[\s\S]{0,48}?([+-]?\d+(?:[.,]\d+)?)\s*db',
    caseSensitive: false,
  );
  static final RegExp _albumGainPattern = RegExp(
    r'replaygain_album_gain[\s\S]{0,48}?([+-]?\d+(?:[.,]\d+)?)\s*db',
    caseSensitive: false,
  );

  final Map<int, double?> _cache = {};
  final Map<int, Future<double?>> _inFlight = {};

  /// Returns the track's ReplayGain in dB, or null when the file has no tag or
  /// cannot be read.
  Future<double?> trackGainDb(Song song) {
    if (_cache.containsKey(song.id)) {
      return Future.value(_cache[song.id]);
    }
    final pending = _inFlight[song.id];
    if (pending != null) return pending;
    final future = _readSong(song)
        .then((gain) {
          _cache[song.id] = gain;
          return gain;
        })
        .whenComplete(() => _inFlight.remove(song.id));
    _inFlight[song.id] = future;
    return future;
  }

  void clearCache() {
    _cache.clear();
  }

  Future<double?> _readSong(Song song) async {
    final path = song.filePath.trim();
    if (path.isEmpty ||
        path.startsWith('http://') ||
        path.startsWith('https://') ||
        path.startsWith('content://') ||
        path.startsWith('asset://')) {
      return null;
    }

    RandomAccessFile? file;
    try {
      final local = File(path);
      if (!await local.exists()) return null;
      final length = await local.length();
      if (length <= 0) return null;
      file = await local.open();

      final headLength = length < _headBytes ? length : _headBytes;
      await file.setPosition(0);
      final head = await file.read(headLength);
      final fromHead = parseGainBytes(head);
      if (fromHead != null) return fromHead;

      if (length > headLength) {
        final tailLength = (length - headLength) < _tailBytes
            ? length - headLength
            : _tailBytes;
        await file.setPosition(length - tailLength);
        final tail = await file.read(tailLength);
        return parseGainBytes(tail);
      }
    } catch (_) {
      return null;
    } finally {
      try {
        await file?.close();
      } catch (_) {
        // Ignore close failures.
      }
    }
    return null;
  }

  /// Scans raw tag bytes for a ReplayGain track gain, falling back to album
  /// gain when no track gain tag is present.
  static double? parseGainBytes(List<int> bytes) {
    final text = latin1.decode(bytes, allowInvalid: true);
    final match =
        _trackGainPattern.firstMatch(text) ??
        _albumGainPattern.firstMatch(text);
    if (match == null) return null;
    final raw = match.group(1);
    if (raw == null) return null;
    return double.tryParse(raw.replaceAll(',', '.'));
  }

  /// Exposed for tests that want to parse a raw tag string.
  static double? parseGainText(String text) {
    final match =
        _trackGainPattern.firstMatch(text) ??
        _albumGainPattern.firstMatch(text);
    if (match == null) return null;
    final raw = match.group(1);
    if (raw == null) return null;
    return double.tryParse(raw.replaceAll(',', '.'));
  }
}

import 'dart:convert';
import 'dart:math' as math;

import '../models/song_model.dart';
import 'library_tools.dart';

/// One entry read from an M3U/M3U8 playlist.
class M3uEntry {
  final String path;
  final String? title;
  final String? artist;
  final int? durationSeconds;

  const M3uEntry({
    required this.path,
    this.title,
    this.artist,
    this.durationSeconds,
  });
}

/// Result of matching M3U entries against the local library.
class M3uResolution {
  final List<Song> matchedSongs;
  final int totalEntries;
  final int unmatchedEntries;

  const M3uResolution({
    required this.matchedSongs,
    required this.totalEntries,
    required this.unmatchedEntries,
  });

  int get matchedEntries => totalEntries - unmatchedEntries;
  bool get hasMatches => matchedSongs.isNotEmpty;
}

String _oneLine(String value) =>
    value.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();

String sanitizeM3uFileName(String name) {
  final cleaned = name
      .trim()
      .replaceAll(RegExp(r'[\\/:*?"<>|]+'), '_')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return cleaned.isEmpty ? 'playlist' : cleaned;
}

/// Builds an extended M3U playlist. Paths are emitted as local file paths
/// (falling back to content URIs) so the file remains useful offline.
String buildM3u(List<Song> songs) {
  final buffer = StringBuffer('#EXTM3U\n');
  for (final song in songs) {
    final path = song.filePath.trim().isNotEmpty
        ? song.filePath.trim()
        : (song.contentUri?.trim() ?? '');
    if (path.isEmpty) continue;
    final durationSeconds = (song.durationMs / 1000).round().clamp(
      0,
      24 * 60 * 60,
    );
    final artist = _oneLine(song.displayArtist);
    final title = _oneLine(song.displayTitle);
    buffer.writeln('#EXTINF:$durationSeconds,$artist - $title');
    buffer.writeln(_oneLine(path));
  }
  return buffer.toString();
}

String decodeM3uBytes(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } catch (_) {
    return latin1.decode(bytes, allowInvalid: true);
  }
}

String? _decodedUriPath(String path) {
  if (!path.startsWith('file://')) return null;
  try {
    return Uri.parse(path).toFilePath();
  } catch (_) {
    return null;
  }
}

String _basename(String path) {
  final normalized = normalizeLibraryPath(path);
  final index = normalized.lastIndexOf('/');
  if (index < 0) return normalized.toLowerCase();
  return normalized.substring(index + 1).toLowerCase();
}

/// Parses an M3U/M3U8 document, preserving order and using #EXTINF metadata
/// when present.
List<M3uEntry> parseM3u(String source) {
  var text = source;
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  final lines = const LineSplitter().convert(text);
  final entries = <M3uEntry>[];
  String? pendingTitle;
  String? pendingArtist;
  int? pendingDuration;

  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTM3U')) continue;
    if (line.startsWith('#EXTINF:')) {
      final body = line.substring('#EXTINF:'.length);
      final comma = body.indexOf(',');
      final durationPart = comma >= 0 ? body.substring(0, comma) : body;
      final displayPart = comma >= 0 ? body.substring(comma + 1).trim() : '';
      pendingDuration = int.tryParse(durationPart.trim().replaceAll('.', ''));
      if (displayPart.isNotEmpty) {
        final separator = displayPart.indexOf(' - ');
        if (separator > 0) {
          pendingArtist = displayPart.substring(0, separator).trim();
          pendingTitle = displayPart.substring(separator + 3).trim();
        } else {
          pendingArtist = null;
          pendingTitle = displayPart;
        }
      } else {
        pendingArtist = null;
        pendingTitle = null;
      }
      continue;
    }
    if (line.startsWith('#')) continue;

    final decoded = _decodedUriPath(line) ?? line;
    entries.add(
      M3uEntry(
        path: decoded,
        title: pendingTitle,
        artist: pendingArtist,
        durationSeconds: pendingDuration,
      ),
    );
    pendingTitle = null;
    pendingArtist = null;
    pendingDuration = null;
  }
  return entries;
}

String _normalizeCompare(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Resolves parsed [entries] to songs in [library] using exact paths, unique
/// file names, content URIs, and finally embedded #EXTINF title/artist pairs.
M3uResolution resolveM3uEntries(List<M3uEntry> entries, List<Song> library) {
  final byPath = <String, Song>{};
  final byUri = <String, Song>{};
  final byBasename = <String, List<Song>>{};
  final byTitleArtist = <String, List<Song>>{};
  final byTitle = <String, List<Song>>{};

  String titleKey(String title) => _normalizeCompare(title);
  String artistKey(String artist) => _normalizeCompare(artist);

  for (final song in library) {
    final path = normalizeLibraryPath(song.filePath);
    if (path.isNotEmpty) {
      byPath.putIfAbsent(path, () => song);
      byBasename.putIfAbsent(_basename(path), () => []).add(song);
    }
    final uri = song.contentUri?.trim() ?? '';
    if (uri.isNotEmpty) byUri.putIfAbsent(uri, () => song);
    final title = titleKey(song.displayTitle);
    final artist = artistKey(song.displayArtist);
    if (title.isNotEmpty) {
      byTitleArtist.putIfAbsent('$title|$artist', () => []).add(song);
      byTitle.putIfAbsent(title, () => []).add(song);
    }
  }

  final matched = <Song>[];
  final usedIds = <int>{};
  var unmatched = 0;

  void addSong(Song song) {
    if (usedIds.add(song.id)) matched.add(song);
  }

  for (final entry in entries) {
    Song? match;
    final normalizedPath = normalizeLibraryPath(entry.path);
    match = byPath[normalizedPath] ?? byUri[entry.path.trim()];
    match ??= byUri[normalizedPath];
    if (match == null) {
      final sameName = byBasename[_basename(normalizedPath)];
      if (sameName != null && sameName.length == 1) match = sameName.first;
    }
    if (match == null && entry.title != null) {
      final title = titleKey(entry.title!);
      final artist = entry.artist == null ? '' : artistKey(entry.artist!);
      if (artist.isNotEmpty) {
        final candidates = byTitleArtist['$title|$artist'];
        if (candidates != null && candidates.isNotEmpty) {
          match = candidates.firstWhere(
            (song) => !usedIds.contains(song.id),
            orElse: () => candidates.first,
          );
        }
      }
      if (match == null) {
        final candidates = byTitle[title];
        if (candidates != null && candidates.length == 1) {
          match = candidates.first;
        }
      }
    }
    if (match == null) {
      unmatched++;
    } else {
      addSong(match);
    }
  }

  return M3uResolution(
    matchedSongs: matched,
    totalEntries: entries.length,
    unmatchedEntries: unmatched,
  );
}

/// Convenience helper for display in summaries.
int matchedPercent(int matched, int total) {
  if (total <= 0) return 0;
  return math.min(100, ((matched / total) * 100).round());
}

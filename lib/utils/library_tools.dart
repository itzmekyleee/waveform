import '../models/song_model.dart';

/// Normalizes a file/folder path for reliable comparisons across platforms.
String normalizeLibraryPath(String path) {
  var normalized = path.trim().replaceAll('\\', '/');
  while (normalized.contains('//') && !normalized.startsWith('content://')) {
    normalized = normalized.replaceAll('//', '/');
  }
  if (normalized.length > 1 && normalized.endsWith('/')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  return normalized;
}

/// Returns the parent folder of [filePath], or an empty string when the path
/// has no folder component.
String libraryFolderOf(String filePath) {
  final normalized = normalizeLibraryPath(filePath);
  if (normalized.isEmpty) return '';
  if (normalized.startsWith('content://')) return '';
  final index = normalized.lastIndexOf('/');
  if (index <= 0) return '';
  return normalized.substring(0, index);
}

/// True when [filePath] lives inside one of [folders] (or equals a folder).
bool isPathInFolders(String filePath, Iterable<String> folders) {
  final normalizedFile = normalizeLibraryPath(filePath);
  if (normalizedFile.isEmpty) return false;
  for (final folder in folders) {
    final normalizedFolder = normalizeLibraryPath(folder);
    if (normalizedFolder.isEmpty) continue;
    if (normalizedFile == normalizedFolder ||
        normalizedFile.startsWith('$normalizedFolder/')) {
      return true;
    }
  }
  return false;
}

/// True when [filePath] matches one of the explicitly ignored file paths.
bool isPathIgnored(String filePath, Iterable<String> ignoredPaths) {
  final normalizedFile = normalizeLibraryPath(filePath);
  if (normalizedFile.isEmpty) return false;
  for (final ignored in ignoredPaths) {
    if (normalizeLibraryPath(ignored) == normalizedFile) return true;
  }
  return false;
}

/// Stable key used to store app-level metadata overrides for a song.
String songOverrideKey(Song song) {
  final path = normalizeLibraryPath(song.filePath);
  if (path.isNotEmpty) return 'path:$path';
  final uri = song.contentUri?.trim() ?? '';
  if (uri.isNotEmpty) return 'uri:$uri';
  return 'id:${song.id}';
}

String _duplicateTitleKey(Song song) =>
    song.title.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

String _duplicateArtistKey(Song song) =>
    song.artist.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

List<Song> _distinctFiles(List<Song> songs) {
  final seen = <String>{};
  final result = <Song>[];
  for (final song in songs) {
    final key = normalizeLibraryPath(song.filePath).isNotEmpty
        ? normalizeLibraryPath(song.filePath)
        : 'id:${song.id}';
    if (seen.add(key)) result.add(song);
  }
  return result;
}

/// A set of tracks that appear to be duplicates of one another.
class DuplicateGroup {
  final String key;
  final List<Song> songs;
  final Song keep;

  const DuplicateGroup({
    required this.key,
    required this.songs,
    required this.keep,
  });

  int get removableCount => songs.length - 1;
}

int _compareKeepPreference(Song a, Song b) {
  // Prefer the larger file (usually the higher quality copy), then the older
  // library entry so the recommendation stays stable.
  final sizeCompare = b.fileSize.compareTo(a.fileSize);
  if (sizeCompare != 0) return sizeCompare;
  return a.dateAdded.compareTo(b.dateAdded);
}

/// Groups songs that share a normalized title + artist, falling back to exact
/// size + duration matches for tracks with missing metadata.
List<DuplicateGroup> findDuplicateSongs(List<Song> songs) {
  final groups = <String, List<Song>>{};

  for (final song in songs) {
    final title = _duplicateTitleKey(song);
    final artist = _duplicateArtistKey(song);
    final hasUsefulMetadata =
        title.isNotEmpty &&
        title != 'unknown title' &&
        artist.isNotEmpty &&
        artist != 'unknown artist';
    final key = hasUsefulMetadata
        ? 'meta:$title|$artist'
        : (song.fileSize > 0 && song.durationMs > 0
              ? 'file:${song.fileSize}|${song.durationMs}'
              : '');
    if (key.isEmpty) continue;
    groups.putIfAbsent(key, () => []).add(song);
  }

  final result = <DuplicateGroup>[];
  for (final entry in groups.entries) {
    final distinct = _distinctFiles(entry.value);
    if (distinct.length < 2) continue;
    final sorted = List<Song>.from(distinct)..sort(_compareKeepPreference);
    result.add(
      DuplicateGroup(key: entry.key, songs: sorted, keep: sorted.first),
    );
  }
  result.sort((a, b) {
    final titleCompare = a.keep.displayTitle.toLowerCase().compareTo(
      b.keep.displayTitle.toLowerCase(),
    );
    if (titleCompare != 0) return titleCompare;
    return a.keep.displayArtist.toLowerCase().compareTo(
      b.keep.displayArtist.toLowerCase(),
    );
  });
  return result;
}

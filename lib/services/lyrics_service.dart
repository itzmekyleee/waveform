import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/lyrics_model.dart';
import '../models/song_model.dart';
import '../utils/library_tools.dart';
import '../utils/lrc_parser.dart';
import 'storage_service.dart';

class LyricsFormatException implements Exception {
  final String message;

  const LyricsFormatException(this.message);

  @override
  String toString() => message;
}

enum LyricsFetchStatus { found, notFound, failed }

class LyricsFetchResult {
  final LyricsFetchStatus status;
  final String? raw;
  final bool instrumental;
  final String? message;
  final bool retryable;

  const LyricsFetchResult._({
    required this.status,
    this.raw,
    this.instrumental = false,
    this.message,
    this.retryable = true,
  });

  factory LyricsFetchResult.found({
    required String raw,
    bool instrumental = false,
  }) {
    return LyricsFetchResult._(
      status: LyricsFetchStatus.found,
      raw: raw,
      instrumental: instrumental,
    );
  }

  factory LyricsFetchResult.notFound([String? message]) {
    return LyricsFetchResult._(
      status: LyricsFetchStatus.notFound,
      message: message,
      retryable: false,
    );
  }

  factory LyricsFetchResult.failed({String? message, bool retryable = true}) {
    return LyricsFetchResult._(
      status: LyricsFetchStatus.failed,
      message: message,
      retryable: retryable,
    );
  }
}

typedef LyricsRemoteFetcher = Future<LyricsFetchResult> Function(Song song);

enum LyricsLoadStatus { loaded, notFound, failed }

class LyricsLoadResult {
  final LyricsLoadStatus status;
  final LyricsDocument? document;
  final LyricsCacheEntry? entry;
  final bool fromCache;
  final int attempts;
  final String? message;

  const LyricsLoadResult._({
    required this.status,
    this.document,
    this.entry,
    this.fromCache = false,
    this.attempts = 0,
    this.message,
  });

  bool get hasLyrics => status == LyricsLoadStatus.loaded && document != null;

  factory LyricsLoadResult.loaded({
    required LyricsDocument document,
    required LyricsCacheEntry entry,
    required bool fromCache,
    int attempts = 0,
  }) {
    return LyricsLoadResult._(
      status: LyricsLoadStatus.loaded,
      document: document,
      entry: entry,
      fromCache: fromCache,
      attempts: attempts,
    );
  }

  factory LyricsLoadResult.notFound({String? message, int attempts = 0}) {
    return LyricsLoadResult._(
      status: LyricsLoadStatus.notFound,
      attempts: attempts,
      message: message ?? 'No lyrics found for this track.',
    );
  }

  factory LyricsLoadResult.failed({String? message, int attempts = 0}) {
    return LyricsLoadResult._(
      status: LyricsLoadStatus.failed,
      attempts: attempts,
      message: message ?? "Couldn't load lyrics.",
    );
  }
}

/// Loads lyrics offline-first: sidecar `.lrc` files and saved cache entries
/// always win over the network. Online fetches retry transient failures and
/// successful results are cached for offline use.
class LyricsService {
  final StorageService _storage;
  final LyricsRemoteFetcher _fetcher;
  final int maxAttempts;
  final Duration retryDelay;

  LyricsService(
    this._storage, {
    LyricsRemoteFetcher? fetcher,
    this.maxAttempts = 3,
    this.retryDelay = const Duration(milliseconds: 450),
  }) : _fetcher = fetcher ?? LrclibFetcher().fetch;

  String keyFor(Song song) => songOverrideKey(song);

  LyricsCacheEntry? getCachedEntry(Song song) {
    return _storage.getLyricsEntry(keyFor(song));
  }

  Future<LyricsLoadResult> load(Song song, {bool forceOnline = false}) async {
    final key = keyFor(song);
    final existing = _storage.getLyricsEntry(key);

    if (!forceOnline) {
      if (existing?.source != LyricsSource.imported) {
        final sidecarRaw = await _readSidecar(song);
        if (sidecarRaw != null) {
          final sidecarDoc = parseLyricsText(sidecarRaw);
          if (!sidecarDoc.isEmpty) {
            final entry = LyricsCacheEntry(
              raw: sidecarRaw,
              source: LyricsSource.sidecar,
              offsetMs: existing?.offsetMs ?? 0,
              instrumental: sidecarDoc.instrumental,
              updatedAt: DateTime.now(),
            );
            await _storage.saveLyricsEntry(key, entry);
            return LyricsLoadResult.loaded(
              document: sidecarDoc,
              entry: entry,
              fromCache: false,
            );
          }
        }
      }

      if (existing != null) {
        final cachedDoc = parseLyricsText(
          existing.raw,
          instrumental: existing.instrumental,
        );
        if (!cachedDoc.isEmpty) {
          return LyricsLoadResult.loaded(
            document: cachedDoc,
            entry: existing,
            fromCache: true,
          );
        }
        await _storage.removeLyricsEntry(key);
      }
    }

    final fetch = await _fetchWithRetries(song);
    final result = fetch.result;
    final attempts = fetch.attempts;

    if (result.status == LyricsFetchStatus.found) {
      final raw = result.raw ?? '';
      final instrumental = result.instrumental;
      final doc = parseLyricsText(raw, instrumental: instrumental);
      if (doc.isEmpty && !instrumental) {
        return LyricsLoadResult.notFound(attempts: attempts);
      }
      final entry = LyricsCacheEntry(
        raw: raw,
        source: LyricsSource.network,
        offsetMs: existing?.offsetMs ?? 0,
        instrumental: instrumental,
        updatedAt: DateTime.now(),
      );
      await _storage.saveLyricsEntry(key, entry);
      return LyricsLoadResult.loaded(
        document: doc,
        entry: entry,
        fromCache: false,
        attempts: attempts,
      );
    }

    if (result.status == LyricsFetchStatus.notFound) {
      return LyricsLoadResult.notFound(
        message: result.message,
        attempts: attempts,
      );
    }

    return LyricsLoadResult.failed(message: result.message, attempts: attempts);
  }

  Future<LyricsLoadResult> importLrcText(Song song, String raw) async {
    final document = parseLyricsText(raw);
    if (document.isEmpty) {
      throw const LyricsFormatException('No lyrics found in that file.');
    }
    final entry = LyricsCacheEntry(
      raw: raw,
      source: LyricsSource.imported,
      offsetMs: 0,
      instrumental: document.instrumental,
      updatedAt: DateTime.now(),
    );
    await _storage.saveLyricsEntry(keyFor(song), entry);
    return LyricsLoadResult.loaded(
      document: document,
      entry: entry,
      fromCache: false,
    );
  }

  Future<LyricsLoadResult> importLrcBytes(Song song, List<int> bytes) {
    return importLrcText(song, decodeLyricsBytes(bytes));
  }

  Future<void> setOffset(Song song, int offsetMs) {
    return _storage.setLyricsOffset(keyFor(song), offsetMs);
  }

  Future<void> setFontSize(double size) => _storage.setLyricsFontSize(size);

  Future<String?> _readSidecar(Song song) async {
    final path = song.filePath.trim();
    if (path.isEmpty || path.startsWith('content://')) return null;
    final slash = path.lastIndexOf('/');
    final dot = path.lastIndexOf('.');
    final base = dot > slash ? path.substring(0, dot) : path;
    for (final candidate in ['$base.lrc', '$base.LRC']) {
      try {
        final file = File(candidate);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          return decodeLyricsBytes(bytes);
        }
      } catch (_) {
        // Sidecar lookup is best effort; move on to cache/network.
      }
    }
    return null;
  }

  Future<({LyricsFetchResult result, int attempts})> _fetchWithRetries(
    Song song,
  ) async {
    final attemptsAllowed = maxAttempts < 1 ? 1 : maxAttempts;
    var attempts = 0;
    LyricsFetchResult? last;

    while (attempts < attemptsAllowed) {
      attempts++;
      try {
        last = await _fetcher(song);
      } catch (_) {
        last = LyricsFetchResult.failed(
          message: "Couldn't reach the lyrics service.",
        );
      }
      if (last.status != LyricsFetchStatus.failed) {
        return (result: last, attempts: attempts);
      }
      if (!last.retryable || attempts >= attemptsAllowed) break;
      if (retryDelay > Duration.zero) {
        final multiplier = 1 << (attempts - 1);
        await Future<void>.delayed(retryDelay * multiplier);
      }
    }

    return (
      result:
          last ??
          LyricsFetchResult.failed(
            message: "Couldn't reach the lyrics service.",
          ),
      attempts: attempts,
    );
  }
}

class _HttpPayload {
  final int statusCode;
  final String body;

  const _HttpPayload({required this.statusCode, required this.body});
}

/// Talks to lrclib.net. A failed exact lookup falls back to search so slightly
/// different tags or durations still find a match.
class LrclibFetcher {
  static const Duration _timeout = Duration(seconds: 12);

  Future<LyricsFetchResult> fetch(Song song) async {
    final title = song.title.trim().isEmpty
        ? song.displayTitle
        : song.title.trim();
    final artist = song.artist.trim().isEmpty
        ? song.displayArtist
        : song.artist.trim();
    final album = song.album.trim();

    final getParams = <String, String>{
      'artist_name': artist,
      'track_name': title,
      if (album.isNotEmpty && album != 'Unknown Album') 'album_name': album,
      if (song.durationMs > 0)
        'duration': (song.durationMs / 1000).round().toString(),
    };

    try {
      final getPayload = await _get(
        Uri.https('lrclib.net', '/api/get', getParams),
      );
      if (getPayload.statusCode == 200) {
        final decoded = jsonDecode(getPayload.body);
        if (decoded is Map<String, dynamic>) {
          return _resultFromTrack(decoded);
        }
        return LyricsFetchResult.failed(
          message: 'Lyrics service returned an unexpected response.',
        );
      }
      if (getPayload.statusCode != 404) {
        return _failureForStatus(getPayload.statusCode);
      }

      final searchParams = <String, String>{
        'track_name': title,
        'artist_name': artist,
      };
      final searchPayload = await _get(
        Uri.https('lrclib.net', '/api/search', searchParams),
      );
      if (searchPayload.statusCode == 404) {
        return LyricsFetchResult.notFound();
      }
      if (searchPayload.statusCode != 200) {
        return _failureForStatus(searchPayload.statusCode);
      }
      final decoded = jsonDecode(searchPayload.body);
      if (decoded is! List) {
        return LyricsFetchResult.failed(
          message: 'Lyrics service returned an unexpected response.',
        );
      }

      final best = _pickBestSearchResult(decoded, song, title, artist);
      if (best == null) return LyricsFetchResult.notFound();
      return _resultFromTrack(best);
    } on TimeoutException {
      return LyricsFetchResult.failed(
        message: "The lyrics service timed out. Please try again.",
      );
    } on SocketException {
      return LyricsFetchResult.failed(
        message: "Couldn't reach the lyrics service. Check your connection.",
      );
    } on HandshakeException {
      return LyricsFetchResult.failed(
        message: "Couldn't connect securely to the lyrics service.",
      );
    } on HttpException {
      return LyricsFetchResult.failed(
        message: "Couldn't reach the lyrics service. Please try again.",
      );
    } on FormatException {
      return LyricsFetchResult.failed(
        message: 'Lyrics service returned unreadable data.',
      );
    } catch (_) {
      return LyricsFetchResult.failed(
        message: "Couldn't reach the lyrics service. Please try again.",
      );
    }
  }

  Future<_HttpPayload> _get(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      return await _getWithClient(client, uri).timeout(_timeout);
    } finally {
      client.close(force: true);
    }
  }

  Future<_HttpPayload> _getWithClient(HttpClient client, Uri uri) async {
    final request = await client.getUrl(uri);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    request.headers.set(
      HttpHeaders.userAgentHeader,
      'Waveform/1.0 (offline music player)',
    );
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    return _HttpPayload(statusCode: response.statusCode, body: body);
  }

  LyricsFetchResult _failureForStatus(int statusCode) {
    if (statusCode == 429 || statusCode >= 500) {
      return LyricsFetchResult.failed(
        message: 'The lyrics service is busy. Please try again shortly.',
      );
    }
    return LyricsFetchResult.failed(
      message: "Couldn't reach the lyrics service. Please try again.",
      retryable: false,
    );
  }

  LyricsFetchResult _resultFromTrack(Map<String, dynamic> json) {
    final synced = (json['syncedLyrics'] as String?)?.trim();
    if (synced != null && synced.isNotEmpty) {
      return LyricsFetchResult.found(raw: synced);
    }
    final plain = (json['plainLyrics'] as String?)?.trim();
    if (plain != null && plain.isNotEmpty) {
      return LyricsFetchResult.found(raw: plain);
    }
    if (json['instrumental'] == true) {
      return LyricsFetchResult.found(raw: '', instrumental: true);
    }
    return LyricsFetchResult.notFound();
  }

  Map<String, dynamic>? _pickBestSearchResult(
    List<dynamic> results,
    Song song,
    String title,
    String artist,
  ) {
    final wantedTitle = _normalize(title);
    final wantedArtist = _normalize(artist);
    Map<String, dynamic>? best;
    var bestScore = 1 << 30;

    for (final raw in results) {
      if (raw is! Map) continue;
      final json = Map<String, dynamic>.from(raw);
      final candidate = _resultFromTrack(json);
      if (candidate.status != LyricsFetchStatus.found) continue;

      var score = 0;
      if (!candidate.instrumental) {
        final candidateTitle = _normalize(json['trackName']?.toString() ?? '');
        final candidateArtist = _normalize(
          json['artistName']?.toString() ?? '',
        );
        if (candidateTitle.isNotEmpty && candidateTitle != wantedTitle) {
          score += 4;
        }
        if (candidateArtist.isNotEmpty &&
            wantedArtist.isNotEmpty &&
            !candidateArtist.contains(wantedArtist) &&
            !wantedArtist.contains(candidateArtist)) {
          score += 3;
        }
        final synced = json['syncedLyrics'];
        if (synced is! String || synced.trim().isEmpty) score += 1;
      }

      final duration = json['duration'];
      if (song.durationMs > 0 && duration is num && duration > 0) {
        final seconds = song.durationMs / 1000;
        score += (seconds - duration.toDouble())
            .abs()
            .ceil()
            .clamp(0, 20)
            .toInt();
      }

      if (score < bestScore) {
        bestScore = score;
        best = json;
      }
    }
    return best;
  }

  String _normalize(String value) {
    return value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}

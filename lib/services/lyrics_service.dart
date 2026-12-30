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
  final LyricsSource source;
  final String? message;
  final bool retryable;

  const LyricsFetchResult._({
    required this.status,
    this.raw,
    this.instrumental = false,
    this.source = LyricsSource.network,
    this.message,
    this.retryable = true,
  });

  factory LyricsFetchResult.found({
    required String raw,
    bool instrumental = false,
    LyricsSource source = LyricsSource.network,
  }) {
    return LyricsFetchResult._(
      status: LyricsFetchStatus.found,
      raw: raw,
      instrumental: instrumental,
      source: source,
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

class LyricsSearchQuery {
  final String title;
  final String artist;
  final int durationMs;

  const LyricsSearchQuery({
    required this.title,
    required this.artist,
    this.durationMs = 0,
  });
}

class LyricsSearchCandidate {
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String raw;
  final bool instrumental;
  final bool hasSyncedLyrics;
  final LyricsSource source;

  const LyricsSearchCandidate({
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.raw,
    required this.instrumental,
    required this.hasSyncedLyrics,
    required this.source,
  });
}

enum LyricsSearchStatus { results, empty, failed }

class LyricsSearchResult {
  final LyricsSearchStatus status;
  final List<LyricsSearchCandidate> candidates;
  final String? message;

  const LyricsSearchResult._({
    required this.status,
    this.candidates = const [],
    this.message,
  });

  factory LyricsSearchResult.results(List<LyricsSearchCandidate> candidates) {
    return LyricsSearchResult._(
      status: LyricsSearchStatus.results,
      candidates: List.unmodifiable(candidates),
    );
  }

  factory LyricsSearchResult.empty({String? message}) {
    return LyricsSearchResult._(
      status: LyricsSearchStatus.empty,
      message: message,
    );
  }

  factory LyricsSearchResult.failed({String? message}) {
    return LyricsSearchResult._(
      status: LyricsSearchStatus.failed,
      message: message ?? "Couldn't search for lyrics.",
    );
  }
}

typedef LyricsSearchFetcher =
    Future<LyricsSearchResult> Function(LyricsSearchQuery query);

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
  final LyricsSearchFetcher _searchFetcher;
  final int maxAttempts;
  final Duration retryDelay;

  factory LyricsService(
    StorageService storage, {
    LyricsRemoteFetcher? fetcher,
    LyricsSearchFetcher? searchFetcher,
    int maxAttempts = 3,
    Duration retryDelay = const Duration(milliseconds: 450),
  }) {
    final online = fetcher == null || searchFetcher == null
        ? OnlineLyricsFetcher()
        : null;
    return LyricsService._(
      storage,
      fetcher ?? online!.fetch,
      searchFetcher ?? online!.search,
      maxAttempts,
      retryDelay,
    );
  }

  LyricsService._(
    this._storage,
    this._fetcher,
    this._searchFetcher,
    this.maxAttempts,
    this.retryDelay,
  );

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
        source: result.source,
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

  Future<LyricsSearchResult> searchLyrics(
    String title,
    String artist, {
    int durationMs = 0,
  }) async {
    final query = LyricsSearchQuery(
      title: title.trim(),
      artist: artist.trim(),
      durationMs: durationMs,
    );
    if (query.title.isEmpty && query.artist.isEmpty) {
      return LyricsSearchResult.empty(
        message: 'Enter a song title or artist to search.',
      );
    }
    try {
      return await _searchFetcher(query);
    } catch (_) {
      return LyricsSearchResult.failed(
        message: "Couldn't search for lyrics. Check your connection.",
      );
    }
  }

  Future<LyricsLoadResult> saveCandidate(
    Song song,
    LyricsSearchCandidate candidate,
  ) async {
    final raw = candidate.raw.trim();
    final document = parseLyricsText(
      raw,
      instrumental: candidate.instrumental,
    );
    if (document.isEmpty && !candidate.instrumental) {
      return LyricsLoadResult.notFound();
    }
    final key = keyFor(song);
    final existing = _storage.getLyricsEntry(key);
    final entry = LyricsCacheEntry(
      raw: raw,
      source: candidate.source,
      offsetMs: existing?.offsetMs ?? 0,
      instrumental: candidate.instrumental,
      updatedAt: DateTime.now(),
    );
    await _storage.saveLyricsEntry(key, entry);
    return LyricsLoadResult.loaded(
      document: document,
      entry: entry,
      fromCache: false,
    );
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

  Future<LyricsSearchResult> search(LyricsSearchQuery query) async {
    final title = query.title.trim();
    final artist = query.artist.trim();
    if (title.isEmpty && artist.isEmpty) {
      return LyricsSearchResult.empty(
        message: 'Enter a song title or artist to search.',
      );
    }

    final params = <String, String>{
      if (title.isNotEmpty) 'track_name': title,
      if (artist.isNotEmpty) 'artist_name': artist,
    };

    try {
      final payload = await _get(
        Uri.https('lrclib.net', '/api/search', params),
      );
      if (payload.statusCode == 404) {
        return LyricsSearchResult.empty();
      }
      if (payload.statusCode != 200) {
        final failure = _failureForStatus(payload.statusCode);
        return LyricsSearchResult.failed(message: failure.message);
      }
      final decoded = jsonDecode(payload.body);
      if (decoded is! List) {
        return LyricsSearchResult.failed(
          message: 'Lyrics service returned unreadable data.',
        );
      }

      final candidates = <LyricsSearchCandidate>[];
      final seen = <String>{};
      for (final raw in decoded) {
        if (raw is! Map) continue;
        final candidate = _searchCandidateFromTrack(
          Map<String, dynamic>.from(raw),
        );
        if (candidate == null) continue;
        final key = [
          candidate.title,
          candidate.artist,
          candidate.album,
          candidate.durationMs,
          candidate.hasSyncedLyrics,
          candidate.raw,
        ].join('|');
        if (!seen.add(key)) continue;
        candidates.add(candidate);
        if (candidates.length >= 40) break;
      }
      if (candidates.isEmpty) return LyricsSearchResult.empty();
      return LyricsSearchResult.results(candidates);
    } on TimeoutException {
      return LyricsSearchResult.failed(
        message: 'The lyrics search timed out. Please try again.',
      );
    } on SocketException {
      return LyricsSearchResult.failed(
        message: "Couldn't reach the lyrics service. Check your connection.",
      );
    } on HandshakeException {
      return LyricsSearchResult.failed(
        message: "Couldn't connect securely to the lyrics service.",
      );
    } on HttpException {
      return LyricsSearchResult.failed(
        message: "Couldn't reach the lyrics service. Please try again.",
      );
    } on FormatException {
      return LyricsSearchResult.failed(
        message: 'Lyrics service returned unreadable data.',
      );
    } catch (_) {
      return LyricsSearchResult.failed(
        message: "Couldn't search for lyrics. Please try again.",
      );
    }
  }

  LyricsSearchCandidate? _searchCandidateFromTrack(Map<String, dynamic> json) {
    final syncedRaw = (json['syncedLyrics'] as String?)?.trim() ?? '';
    final plainRaw = (json['plainLyrics'] as String?)?.trim() ?? '';
    final instrumental = json['instrumental'] == true;
    final raw = syncedRaw.isNotEmpty ? syncedRaw : plainRaw;
    if (raw.isEmpty && !instrumental) return null;

    final title = (json['trackName'] ?? json['name'] ?? '').toString().trim();
    final artist = (json['artistName'] ?? '').toString().trim();
    final album = (json['albumName'] ?? '').toString().trim();
    final duration = json['duration'];
    final durationMs = duration is num && duration > 0
        ? (duration * 1000).round()
        : 0;

    return LyricsSearchCandidate(
      title: title,
      artist: artist,
      album: album,
      durationMs: durationMs,
      raw: raw,
      instrumental: instrumental,
      hasSyncedLyrics: syncedRaw.isNotEmpty,
      source: LyricsSource.network,
    );
  }

  Future<_HttpPayload> _get(Uri uri) async {
    return _httpGet(uri, timeout: _timeout);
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

/// Plain-lyrics fallback backed by api.lyrics.ovh.
class LyricsOvhFetcher {
  static const Duration _timeout = Duration(seconds: 12);

  Future<LyricsFetchResult> fetch(Song song) {
    final title = song.title.trim().isEmpty
        ? song.displayTitle
        : song.title.trim();
    final artist = song.artist.trim().isEmpty
        ? song.displayArtist
        : song.artist.trim();
    return fetchText(title: title, artist: artist);
  }

  Future<LyricsFetchResult> fetchText({
    required String title,
    required String artist,
  }) async {
    if (title.trim().isEmpty || artist.trim().isEmpty) {
      return LyricsFetchResult.notFound();
    }

    final uri = Uri(
      scheme: 'https',
      host: 'api.lyrics.ovh',
      pathSegments: ['v1', artist.trim(), title.trim()],
    );

    try {
      final payload = await _httpGet(uri, timeout: _timeout);
      if (payload.statusCode == 404) return LyricsFetchResult.notFound();
      if (payload.statusCode != 200) {
        return _failureForStatus(payload.statusCode);
      }
      final decoded = jsonDecode(payload.body);
      if (decoded is! Map) {
        return LyricsFetchResult.failed(
          message: 'Lyrics service returned an unexpected response.',
        );
      }
      final lyrics = decoded['lyrics'];
      if (lyrics is! String || lyrics.trim().isEmpty) {
        return LyricsFetchResult.notFound();
      }
      return LyricsFetchResult.found(
        raw: lyrics.trim(),
        source: LyricsSource.lyricsOvh,
      );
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

  Future<LyricsSearchResult> search(LyricsSearchQuery query) async {
    final title = query.title.trim();
    final artist = query.artist.trim();
    if (title.isEmpty || artist.isEmpty) return LyricsSearchResult.empty();

    final result = await fetchText(title: title, artist: artist);
    if (result.status == LyricsFetchStatus.found) {
      return LyricsSearchResult.results([
        LyricsSearchCandidate(
          title: title,
          artist: artist,
          album: '',
          durationMs: query.durationMs,
          raw: result.raw ?? '',
          instrumental: result.instrumental,
          hasSyncedLyrics: false,
          source: LyricsSource.lyricsOvh,
        ),
      ]);
    }
    if (result.status == LyricsFetchStatus.failed) {
      return LyricsSearchResult.failed(message: result.message);
    }
    return LyricsSearchResult.empty();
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
}

/// Fetches synced/plain lyrics from LRCLIB and falls back to lyrics.ovh for
/// plain lyrics when LRCLIB has no match (or cannot be reached).
class OnlineLyricsFetcher {
  final LyricsRemoteFetcher _lrclibFetch;
  final LyricsRemoteFetcher _ovhFetch;
  final LyricsSearchFetcher _lrclibSearch;
  final LyricsSearchFetcher _ovhSearch;

  factory OnlineLyricsFetcher({
    LyricsRemoteFetcher? lrclibFetch,
    LyricsRemoteFetcher? ovhFetch,
    LyricsSearchFetcher? lrclibSearch,
    LyricsSearchFetcher? ovhSearch,
  }) {
    final lrclib = LrclibFetcher();
    final ovh = LyricsOvhFetcher();
    return OnlineLyricsFetcher._(
      lrclibFetch ?? lrclib.fetch,
      ovhFetch ?? ovh.fetch,
      lrclibSearch ?? lrclib.search,
      ovhSearch ?? ovh.search,
    );
  }

  OnlineLyricsFetcher._(
    this._lrclibFetch,
    this._ovhFetch,
    this._lrclibSearch,
    this._ovhSearch,
  );

  Future<LyricsFetchResult> fetch(Song song) async {
    final primary = await _lrclibFetch(song);
    if (primary.status == LyricsFetchStatus.found) return primary;

    final fallback = await _ovhFetch(song);
    if (fallback.status == LyricsFetchStatus.found) return fallback;
    if (primary.status == LyricsFetchStatus.failed) return primary;
    if (fallback.status == LyricsFetchStatus.failed) return fallback;
    return primary;
  }

  Future<LyricsSearchResult> search(LyricsSearchQuery query) async {
    final primary = await _lrclibSearch(query);
    if (primary.status == LyricsSearchStatus.results &&
        primary.candidates.isNotEmpty) {
      return primary;
    }

    final fallback = await _ovhSearch(query);
    if (fallback.status == LyricsSearchStatus.results &&
        fallback.candidates.isNotEmpty) {
      return fallback;
    }
    if (primary.status == LyricsSearchStatus.failed) return primary;
    if (fallback.status == LyricsSearchStatus.failed) return fallback;
    return primary;
  }
}

Future<_HttpPayload> _httpGet(
  Uri uri, {
  required Duration timeout,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    return await _getWithClient(client, uri).timeout(timeout);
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

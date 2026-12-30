enum LyricsSource { network, lyricsOvh, sidecar, imported }

extension LyricsSourceLabel on LyricsSource {
  String get label => switch (this) {
    LyricsSource.network => 'LRCLIB',
    LyricsSource.lyricsOvh => 'lyrics.ovh',
    LyricsSource.sidecar => 'Local .lrc',
    LyricsSource.imported => 'Imported .lrc',
  };

  bool get isOnline =>
      this == LyricsSource.network || this == LyricsSource.lyricsOvh;

  static LyricsSource fromName(String? value) {
    return LyricsSource.values.firstWhere(
      (source) => source.name == value,
      orElse: () => LyricsSource.network,
    );
  }
}

class LyricsLine {
  final Duration time;
  final String text;

  const LyricsLine({required this.time, required this.text});

  @override
  String toString() => 'LyricsLine(${time.inMilliseconds}ms: $text)';
}

/// A parsed lyrics document. [lines] holds raw LRC timestamps; [embeddedOffsetMs]
/// comes from an `[offset:...]` tag (positive shifts lyrics earlier per the LRC
/// spec) and the user's timing adjustment is applied separately.
class LyricsDocument {
  final List<LyricsLine> lines;
  final String? plainText;
  final int embeddedOffsetMs;
  final bool instrumental;

  const LyricsDocument({
    this.lines = const [],
    this.plainText,
    this.embeddedOffsetMs = 0,
    this.instrumental = false,
  });

  static const LyricsDocument empty = LyricsDocument();

  bool get hasSyncedLines => lines.isNotEmpty;

  bool get hasPlainLyrics {
    final text = plainText;
    return text != null && text.trim().isNotEmpty;
  }

  bool get isEmpty => !hasSyncedLines && !hasPlainLyrics && !instrumental;

  /// Converts a raw line timestamp to the audio position it should match.
  /// Positive [userOffsetMs] delays lyrics (they appear later).
  Duration effectiveTime(LyricsLine line, {int userOffsetMs = 0}) {
    final ms = line.time.inMilliseconds - embeddedOffsetMs + userOffsetMs;
    return Duration(milliseconds: ms < 0 ? 0 : ms);
  }

  int activeLineIndex(Duration position, {int userOffsetMs = 0}) {
    if (lines.isEmpty) return -1;
    var active = -1;
    final positionMs = position.inMilliseconds;
    for (var i = 0; i < lines.length; i++) {
      final lineMs =
          lines[i].time.inMilliseconds - embeddedOffsetMs + userOffsetMs;
      if (positionMs >= (lineMs < 0 ? 0 : lineMs)) {
        active = i;
      } else {
        break;
      }
    }
    return active;
  }
}

class LyricsCacheEntry {
  final String raw;
  final LyricsSource source;
  final int offsetMs;
  final bool instrumental;
  final DateTime updatedAt;

  const LyricsCacheEntry({
    required this.raw,
    required this.source,
    required this.offsetMs,
    required this.instrumental,
    required this.updatedAt,
  });

  LyricsCacheEntry copyWith({
    String? raw,
    LyricsSource? source,
    int? offsetMs,
    bool? instrumental,
    DateTime? updatedAt,
  }) {
    return LyricsCacheEntry(
      raw: raw ?? this.raw,
      source: source ?? this.source,
      offsetMs: offsetMs ?? this.offsetMs,
      instrumental: instrumental ?? this.instrumental,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'raw': raw,
    'source': source.name,
    'offsetMs': offsetMs,
    'instrumental': instrumental,
    'updatedAt': updatedAt.toIso8601String(),
  };

  static LyricsCacheEntry? fromMap(dynamic value) {
    if (value is! Map) return null;
    final raw = value['raw'];
    final instrumental = value['instrumental'] == true;
    if (raw is! String) return null;
    if (raw.trim().isEmpty && !instrumental) return null;
    final offsetValue = value['offsetMs'];
    final offsetMs = offsetValue is num ? offsetValue.round() : 0;
    final updatedRaw = value['updatedAt'];
    final updatedAt = updatedRaw is String
        ? DateTime.tryParse(updatedRaw) ??
              DateTime.fromMillisecondsSinceEpoch(0)
        : DateTime.fromMillisecondsSinceEpoch(0);
    return LyricsCacheEntry(
      raw: raw,
      source: LyricsSourceLabel.fromName(value['source']?.toString()),
      offsetMs: offsetMs,
      instrumental: instrumental,
      updatedAt: updatedAt,
    );
  }
}

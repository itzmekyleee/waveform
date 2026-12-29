import 'dart:convert';

import '../models/lyrics_model.dart';

final RegExp _metadataPattern = RegExp(
  r'^\[(ti|ar|al|au|by|length|re|ve|offset):([^\]]*)\]\s*$',
  caseSensitive: false,
);
final RegExp _timestampPrefixPattern = RegExp(
  r'^((?:\[\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?\])+)\s*(.*)$',
  dotAll: true,
);
final RegExp _timestampPattern = RegExp(
  r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]',
);
final RegExp _enhancedWordPattern = RegExp(
  r'<\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?>',
);

/// Decodes lyric file bytes, honoring UTF-8/UTF-16 byte-order marks and falling
/// back to Latin-1 for legacy `.lrc` files.
String decodeLyricsBytes(List<int> bytes) {
  if (bytes.isEmpty) return '';
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return _decodeUtf16(bytes.sublist(2), littleEndian: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return _decodeUtf16(bytes.sublist(2), littleEndian: false);
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

String _decodeUtf16(List<int> bytes, {required bool littleEndian}) {
  final units = <int>[];
  for (var i = 0; i + 1 < bytes.length; i += 2) {
    final first = bytes[i];
    final second = bytes[i + 1];
    units.add(littleEndian ? first | (second << 8) : (first << 8) | second);
  }
  return String.fromCharCodes(units);
}

/// Parses an LRC file, or plain lyrics when no timestamps are present.
LyricsDocument parseLyricsText(String source, {bool instrumental = false}) {
  var normalized = source;
  if (normalized.startsWith('\uFEFF')) {
    normalized = normalized.substring(1);
  }
  normalized = normalized.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  var embeddedOffsetMs = 0;
  final synced = <LyricsLine>[];
  final plainLines = <String>[];

  for (final rawLine in normalized.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) {
      if (plainLines.isNotEmpty && plainLines.last.isNotEmpty) {
        plainLines.add('');
      }
      continue;
    }

    final metadata = _metadataPattern.firstMatch(line);
    if (metadata != null) {
      if (metadata.group(1)!.toLowerCase() == 'offset') {
        final parsed = int.tryParse(metadata.group(2)!.trim());
        if (parsed != null) embeddedOffsetMs = parsed;
      }
      continue;
    }

    final timestampMatch = _timestampPrefixPattern.firstMatch(line);
    if (timestampMatch != null) {
      final text = timestampMatch
          .group(2)!
          .replaceAll(_enhancedWordPattern, '')
          .trim();
      if (text.isEmpty) continue;
      for (final stamp in _timestampPattern.allMatches(
        timestampMatch.group(1)!,
      )) {
        final minutes = int.parse(stamp.group(1)!);
        final seconds = int.parse(stamp.group(2)!);
        final fraction = stamp.group(3);
        var milliseconds = 0;
        if (fraction != null && fraction.isNotEmpty) {
          final padded = fraction.length >= 3
              ? fraction.substring(0, 3)
              : fraction.padRight(3, '0');
          milliseconds = int.parse(padded);
        }
        synced.add(
          LyricsLine(
            time: Duration(
              minutes: minutes,
              seconds: seconds,
              milliseconds: milliseconds,
            ),
            text: text,
          ),
        );
      }
      continue;
    }

    plainLines.add(line);
  }

  if (synced.isNotEmpty) {
    synced.sort((a, b) {
      final byTime = a.time.compareTo(b.time);
      if (byTime != 0) return byTime;
      return a.text.compareTo(b.text);
    });
    final deduped = <LyricsLine>[];
    for (final line in synced) {
      if (deduped.isNotEmpty &&
          deduped.last.time == line.time &&
          deduped.last.text == line.text) {
        continue;
      }
      deduped.add(line);
    }
    return LyricsDocument(
      lines: List<LyricsLine>.unmodifiable(deduped),
      embeddedOffsetMs: embeddedOffsetMs,
      instrumental: instrumental,
    );
  }

  var plainText = plainLines
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  if (plainText.isEmpty) plainText = '';
  return LyricsDocument(
    plainText: plainText.isEmpty ? null : plainText,
    embeddedOffsetMs: embeddedOffsetMs,
    instrumental: instrumental,
  );
}

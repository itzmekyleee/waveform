import 'dart:convert';
import 'dart:io';

class LyricsLine {
  final Duration time;
  final String text;
  const LyricsLine({required this.time, required this.text});
}

class LyricsService {
  static Future<List<LyricsLine>> fetch(String title, String artist) async {
    // Try lrclib.net (free, no key).
    final uri = Uri.parse(
      'https://lrclib.net/api/get?artist_name=${Uri.encodeComponent(artist)}&track_name=${Uri.encodeComponent(title)}',
    );
    try {
      final client = HttpClient();
      final req = await client.getUrl(uri);
      final res = await req.close();
      if (res.statusCode != 200) return const [];
      final body = await res.transform(utf8.decoder).join();
      client.close();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final synced = json['syncedLyrics'] as String?;
      if (synced == null || synced.isEmpty) return const [];
      return _parse(synced);
    } catch (_) {
      return const [];
    }
  }

  static List<LyricsLine> _parse(String lrc) {
    final lines = <LyricsLine>[];
    final regex = RegExp(r'\[(\d{2}):(\d{2})\.(\d{2,3})\](.*)');
    for (final raw in lrc.split('\n')) {
      final m = regex.firstMatch(raw.trim());
      if (m == null) continue;
      final min = int.parse(m.group(1)!);
      final sec = int.parse(m.group(2)!);
      final frac = m.group(3)!;
      final ms = frac.length == 2
          ? int.parse(frac) * 10
          : int.parse(frac);
      final time = Duration(minutes: min, seconds: sec, milliseconds: ms);
      final text = m.group(4)!.trim();
      if (text.isEmpty) continue;
      lines.add(LyricsLine(time: time, text: text));
    }
    return lines;
  }
}

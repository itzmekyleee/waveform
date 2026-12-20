import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:waveform/models/song_model.dart';
import 'package:waveform/services/audio_handler.dart';

Song _song(int id) => Song(
  id: id,
  title: 'Song $id',
  artist: 'Artist',
  album: 'Album',
  genre: 'Indie',
  durationMs: 180000,
  filePath: '/tmp/$id.mp3',
  dateAdded: DateTime(2024, 1, id + 1),
  fileSize: 1,
);

void main() {
  final songs = List.generate(12, _song);

  test('preparePlaybackQueue preserves order when shuffle is off', () {
    final result = preparePlaybackQueue(songs, startIndex: 4);
    expect(result.queue.map((s) => s.id), songs.map((s) => s.id));
    expect(result.index, 4);
  });

  test('preparePlaybackQueue clamps out-of-range start indexes', () {
    expect(preparePlaybackQueue(songs, startIndex: -1).index, 0);
    expect(preparePlaybackQueue(songs, startIndex: 99).index, 0);
    expect(preparePlaybackQueue(const []).queue, isEmpty);
    expect(preparePlaybackQueue(const []).index, 0);
  });

  test(
    'preparePlaybackQueue keeps selected song first and shuffles the rest',
    () {
      final result = preparePlaybackQueue(
        songs,
        startIndex: 5,
        shuffle: true,
        random: math.Random(7),
      );

      expect(result.index, 0);
      expect(result.queue.first.id, songs[5].id);
      expect(
        result.queue.map((s) => s.id).toSet(),
        songs.map((s) => s.id).toSet(),
      );
      expect(
        result.queue.map((s) => s.id).toList(),
        isNot(songs.map((s) => s.id).toList()),
      );
    },
  );

  test('preparePlaybackQueue leaves a one-song search queue intact', () {
    final result = preparePlaybackQueue(
      [songs.first],
      startIndex: 0,
      shuffle: true,
    );
    expect(result.queue.single.id, songs.first.id);
    expect(result.index, 0);
  });
}

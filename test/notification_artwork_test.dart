import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waveform/models/song_model.dart';
import 'package:waveform/services/notification_artwork.dart';
import 'package:waveform/services/scanner_service.dart';

class _FakeScannerService extends ScannerService {
  _FakeScannerService(this.artwork);

  final Uint8List? artwork;

  @override
  Future<Uint8List?> getAlbumArt(
    int albumId, {
    int size = 512,
    bool forceRetry = false,
  }) async {
    return artwork;
  }

  @override
  Future<Uint8List?> getSongArtwork(
    String filePath, {
    String? contentUri,
    bool forceRetry = false,
  }) async {
    return artwork;
  }
}

Song _song(int id) => Song(
  id: id,
  title: 'Track $id',
  artist: 'Artist $id',
  album: 'Album $id',
  genre: 'Test',
  durationMs: 240000,
  filePath: '/tmp/track$id.mp3',
  contentUri: 'content://media/external/audio/media/$id',
  albumId: id,
  dateAdded: DateTime(2024),
  fileSize: 1024,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory cacheDir;

  setUp(() async {
    cacheDir = await Directory.systemTemp.createTemp(
      'waveform_notification_cache',
    );
  });

  tearDown(() async {
    if (await cacheDir.exists()) {
      await cacheDir.delete(recursive: true);
    }
  });

  test('song artwork is cached to a stable local file', () async {
    final artwork = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);
    final store = NotificationArtworkStore(
      scanner: _FakeScannerService(artwork),
      cacheDirProvider: () async => cacheDir,
    );

    final path = await store.resolveSongArtwork(_song(1));
    expect(path, isNotNull);
    expect(store.artworkPathFor(1), path);

    final file = File(path!);
    expect(await file.exists(), isTrue);
    expect(await file.readAsBytes(), artwork);

    final cached = await store.resolveSongArtwork(_song(1));
    expect(cached, path);
  });

  test('fallback artwork is cached when a song has no embedded art', () async {
    final store = NotificationArtworkStore(
      scanner: _FakeScannerService(null),
      cacheDirProvider: () async => cacheDir,
    );

    expect(await store.resolveSongArtwork(_song(2)), isNull);
    final fallback = await store.ensureFallbackArtwork();
    expect(fallback, isNotNull);
    expect(store.artworkPathFor(2), fallback);

    final file = File(fallback!);
    expect(await file.exists(), isTrue);
    expect(await file.length(), greaterThan(0));
  });
}

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/song_model.dart';

class MetadataEditResult {
  final bool fileUpdated;
  final String? message;

  const MetadataEditResult({required this.fileUpdated, this.message});

  static const localOnly = MetadataEditResult(fileUpdated: false);
}

/// Best-effort writer for embedded file tags. Waveform always saves metadata
/// to its local library; on Android it also asks MediaStore to update the file
/// record so other apps can see the new tags when the OS permits it.
class MetadataEditorService {
  static const MethodChannel _channel = MethodChannel(
    'com.example.waveform/metadata',
  );

  static Future<MetadataEditResult> updateMediaStore(Song song) async {
    if (kIsWeb || !Platform.isAndroid) return MetadataEditResult.localOnly;
    try {
      final result = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('updateMediaMetadata', {
            'id': song.id,
            'contentUri': song.contentUri,
            'filePath': song.filePath,
            'title': song.title,
            'artist': song.artist,
            'album': song.album,
            'genre': song.genre,
          });
      if (result == null) return MetadataEditResult.localOnly;
      final updated = result['updated'] == true;
      final message = result['message']?.toString();
      return MetadataEditResult(fileUpdated: updated, message: message);
    } on PlatformException catch (e) {
      return MetadataEditResult(fileUpdated: false, message: e.message);
    } catch (_) {
      return MetadataEditResult.localOnly;
    }
  }
}

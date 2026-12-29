import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class PickedTextFile {
  final String name;
  final Uint8List bytes;

  const PickedTextFile({required this.name, required this.bytes});

  String get text => utf8.decode(bytes, allowMalformed: true);
}

/// Thin wrapper around the platform file picker for importing and exporting
/// text-based files such as M3U playlists and JSON backups.
class FileTransferService {
  FileTransferService._();

  static Future<Uri?> saveTextFile({
    required String fileName,
    required String content,
    required String mimeType,
  }) {
    final bytes = Uint8List.fromList(utf8.encode(content));
    return FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      dialogTitle: 'Save $fileName',
    );
  }

  static Future<PickedTextFile?> pickTextFile({
    String dialogTitle = 'Choose a file',
  }) async {
    final file = await FilePicker.pickFile(dialogTitle: dialogTitle);
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return PickedTextFile(name: file.name, bytes: bytes);
  }
}

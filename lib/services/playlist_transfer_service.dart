import '../models/song_model.dart';
import '../utils/m3u.dart';
import 'file_transfer_service.dart';

class M3uImportPreview {
  final String suggestedName;
  final M3uResolution resolution;

  const M3uImportPreview({
    required this.suggestedName,
    required this.resolution,
  });

  bool get hasMatches => resolution.hasMatches;
}

/// Handles saving playlists as M3U files and turning picked M3U files into
/// library matches ready to become new playlists.
class PlaylistTransferService {
  PlaylistTransferService._();

  static Future<bool> exportM3u({
    required String name,
    required List<Song> songs,
  }) async {
    final fileName = '${sanitizeM3uFileName(name)}.m3u';
    final uri = await FileTransferService.saveTextFile(
      fileName: fileName,
      content: buildM3u(songs),
      mimeType: 'audio/x-mpegurl',
    );
    return uri != null;
  }

  static Future<M3uImportPreview?> pickM3u(List<Song> library) async {
    final file = await FileTransferService.pickTextFile(
      dialogTitle: 'Choose an M3U playlist',
    );
    if (file == null) return null;
    final entries = parseM3u(file.text);
    final resolution = resolveM3uEntries(entries, library);
    final trimmedName = file.name
        .replaceFirst(RegExp(r'\.(m3u8?|M3U8?)$'), '')
        .trim();
    return M3uImportPreview(
      suggestedName: trimmedName.isEmpty ? 'Imported playlist' : trimmedName,
      resolution: resolution,
    );
  }
}

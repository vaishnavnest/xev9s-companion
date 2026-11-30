import 'dart:typed_data';
import 'package:file_saver/file_saver.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Abstraction over platform file saving so download controllers can be tested
/// with fakes without touching platform channels or browser APIs.
abstract class FileSaverService {
  /// Saves [bytes] as [fileName] with [mimeType] and returns a platform
  /// location or confirmation string if available.
  Future<String> save({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  });
}

/// Default [FileSaverService] implementation backed by `file_saver`.
class PlatformFileSaverService implements FileSaverService {
  const PlatformFileSaverService();

  @override
  Future<String> save({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) {
    final normalizedMime = mimeType.toLowerCase().split(';').first.trim();
    final (baseName, extension) = _splitFileName(fileName);
    final resolvedMime = switch (normalizedMime) {
      'application/pdf' => MimeType.pdf,
      'text/csv' => MimeType.csv,
      _ => MimeType.other,
    };

    return FileSaver.instance.saveFile(
      name: baseName,
      bytes: bytes,
      fileExtension: extension,
      includeExtension: extension.isNotEmpty,
      mimeType: resolvedMime,
    );
  }

  (String baseName, String extension) _splitFileName(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex <= 0 || dotIndex == fileName.length - 1) {
      return (fileName, '');
    }
    return (
      fileName.substring(0, dotIndex),
      fileName.substring(dotIndex + 1),
    );
  }
}

/// Riverpod provider for [FileSaverService]. Overridable in tests.
final fileSaverServiceProvider = Provider<FileSaverService>((ref) {
  return const PlatformFileSaverService();
});

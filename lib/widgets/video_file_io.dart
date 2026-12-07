import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

Future<VideoPlayerController?> openVideoFileController(String path) async {
  if (path.startsWith('content://')) {
    if (!Platform.isAndroid) return null;
    try {
      return VideoPlayerController.contentUri(Uri.parse(path));
    } catch (_) {
      return null;
    }
  }
  final file = File(path);
  if (!await file.exists()) return null;
  return VideoPlayerController.file(file);
}

Future<bool> videoFileExists(String path) async {
  try {
    if (path.startsWith('content://')) return Platform.isAndroid;
    return await File(path).exists();
  } catch (_) {
    return false;
  }
}

/// iOS güvenlik kapsamı / geçici erişim: doğrudan File başarısız olursa
/// uygulama geçici dizinine kopyalayıp oradan dene (büyük dosyada üst sınır).
const _copyRetryMaxBytes = 512 * 1024 * 1024; // 512 MB

Future<VideoPlayerController?> _tryInit(VideoPlayerController c) async {
  try {
    await c.initialize();
    return c;
  } catch (_) {
    try {
      await c.dispose();
    } catch (_) {}
    return null;
  }
}

Future<File?> _copyToAppTemp(File source) async {
  try {
    final len = await source.length();
    if (len <= 0 || len > _copyRetryMaxBytes) return null;
    final dir = await getTemporaryDirectory();
    final dest = File(
      p.join(dir.path, 'play_${DateTime.now().millisecondsSinceEpoch}_${p.basename(source.path)}'),
    );
    await source.copy(dest.path);
    return dest;
  } catch (_) {
    return null;
  }
}

/// Önce content URI / verilen yol; olmazsa [fallbackPath] (ör. file path).
/// Başarılı dönüşte controller zaten [initialize] edilmiş olur.
Future<VideoPlayerController?> openVideoControllerWithFallback({
  required String? primary,
  String? fallbackPath,
  bool preferFileFirst = false,
}) async {
  Future<VideoPlayerController?> tryOpen(String? path) async {
    if (path == null || path.isEmpty) return null;
    final c = await openVideoFileController(path);
    if (c == null) return null;
    final ok = await _tryInit(c);
    if (ok != null) return ok;

    // iOS Files / HDD: scoped access düşünce initialize düşer → temp kopya.
    if (!path.startsWith('content://') &&
        (Platform.isIOS || Platform.isMacOS)) {
      final src = File(path);
      if (await src.exists()) {
        final copied = await _copyToAppTemp(src);
        if (copied != null) {
          final c2 = VideoPlayerController.file(copied);
          return _tryInit(c2);
        }
      }
    }
    return null;
  }

  if (preferFileFirst &&
      fallbackPath != null &&
      fallbackPath.isNotEmpty) {
    final fileFirst = await tryOpen(fallbackPath);
    if (fileFirst != null) return fileFirst;
  }

  final first = await tryOpen(primary);
  if (first != null) return first;
  if (fallbackPath != null &&
      fallbackPath.isNotEmpty &&
      fallbackPath != primary) {
    return tryOpen(fallbackPath);
  }
  return null;
}

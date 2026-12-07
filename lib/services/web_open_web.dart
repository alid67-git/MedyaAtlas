import 'package:web/web.dart' as web;

/// Yeni sekme / pencere aç. Dönüş: mümkünse kapatmak için tutamak.
Object? openUrlInNewTab(String url) {
  if (url.isEmpty) return null;
  try {
    return web.window.open(url, '_blank');
  } catch (_) {
    return null;
  }
}

/// [openUrlInNewTab] ile açılan sekmeyi kapat (geri gidince ses kesilsin).
void closeOpenedTab(Object? handle) {
  if (handle == null) return;
  try {
    final win = handle as web.Window?;
    win?.close();
  } catch (_) {}
}

/// Boş MIME’li File’ı uzantıya göre etiketleyip blob URL üret (Safari <video>).
String createObjectUrlForMediaFile(Object file, String name, String mime) {
  final f = file as web.File;
  final type = mime.trim().isEmpty ? 'application/octet-stream' : mime.trim();
  if (f.type.trim().isNotEmpty &&
      f.type.trim() != 'application/octet-stream') {
    return web.URL.createObjectURL(f);
  }
  // Dosyalar/HDD: File.type sıkça boş — slice ile doğru Content-Type ver.
  final typed = f.slice(0, f.size, type);
  return web.URL.createObjectURL(typed);
}

void revokeObjectUrlSafe(String? url) {
  if (url == null || url.isEmpty) return;
  try {
    web.URL.revokeObjectURL(url);
  } catch (_) {}
}

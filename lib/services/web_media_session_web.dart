import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'media_mime.dart';
import 'web_open.dart';

final Map<String, web.File> _files = {};
final Map<String, String> _urls = {};
final Set<String> _liveBlobUrls = {};

String _key(String name, int size) => '$name|$size';

/// Seçim anında File tut — içerik okunmaz, blob sonra (oynatınca) üretilir.
void webSessionRegister(String name, int size, Object file) {
  // ignore: avoid_dynamic_calls — package:web File from picker
  _files[_key(name, size)] = file as dynamic;
}

/// Bu oturumda üretilmiş blob URL’yi canlı say (Hive’dan gelen ölü blob değil).
void webSessionRememberBlob(String url) {
  if (url.startsWith('blob:')) _liveBlobUrls.add(url);
}

/// Klasör seçiminde üretilen (MIME’li) blob’u isim+boyut anahtarına bağla.
void webSessionRememberBlobFor(String name, int size, String url) {
  if (!url.startsWith('blob:')) return;
  _urls[_key(name, size)] = url;
  _liveBlobUrls.add(url);
}

bool webSessionIsLiveBlob(String? url) =>
    url != null && url.startsWith('blob:') && _liveBlobUrls.contains(url);

bool webSessionHasFile(String name, int size) =>
    _files.containsKey(_key(name, size));

/// İlk oynatmada / gösterimde blob URL (lazy).
/// Dosyalar/HDD boş MIME → uzantıdan video/mp4 vb. etiketle.
String? webSessionBlobUrl(String name, int size) {
  final k = _key(name, size);
  final existing = _urls[k];
  if (existing != null) return existing;
  final file = _files[k];
  if (file == null) return null;
  final mime = effectiveMediaMime(name: name, declaredMime: file.type);
  final url = createObjectUrlForMediaFile(file, name, mime);
  if (url.isEmpty) return null;
  _urls[k] = url;
  _liveBlobUrls.add(url);
  return url;
}

/// Oturumdaki File'dan baştan `maxBytes` oku — GPS/EXIF için (iOS/Safari dahil
/// hiçbir dosya yolu yok, tek erişim bu bellek referansı).
Future<Uint8List?> webSessionReadHead(
  String name,
  int size,
  int maxBytes,
) async {
  final file = _files[_key(name, size)];
  if (file == null) return null;
  final end = math.min(file.size, maxBytes);
  final blob = file.slice(0, end);
  final buffer = await blob.arrayBuffer().toDart;
  return buffer.toDart.asUint8List();
}

void webSessionClear() {
  for (final url in _urls.values) {
    revokeObjectUrlSafe(url);
  }
  _urls.clear();
  _files.clear();
  _liveBlobUrls.clear();
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'host_platform.dart';

/// iOS: Files / harici disk klasörü — security-scoped erişim.
/// [file_picker] yolu scope başlatmadan döndüğü için Directory.list boş kalır.
class IosScopedFolder {
  IosScopedFolder._();

  static const _channel = MethodChannel('mediaatlas/ios_folder');
  static String? _activePath;

  static bool get isSupported => !kIsWeb && hostIsIOS;

  static String? get activePath => _activePath;

  /// Kullanıcı klasör seçer; erişim tarama + ingest bitene kadar açık kalır.
  static Future<String?> pickFolder() async {
    if (!isSupported) return null;
    await release();
    try {
      final path = await _channel.invokeMethod<String>('pickFolder');
      if (path == null || path.isEmpty) return null;
      _activePath = path;
      return path;
    } on PlatformException catch (e) {
      throw StateError('iOS klasör seçilemedi: ${e.message ?? e.code}');
    } on MissingPluginException {
      throw StateError(
        'iOS klasör eklentisi yok — uygulamayı yeniden derleyin (TestFlight).',
      );
    }
  }

  static Future<void> release([String? path]) async {
    if (!isSupported) return;
    final target = path ?? _activePath;
    if (target == null) return;
    try {
      await _channel.invokeMethod<void>('stopAccess', {'path': target});
    } catch (_) {}
    if (_activePath == target) _activePath = null;
  }
}

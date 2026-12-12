import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'host_platform.dart';

/// iOS: uzun tarama sırasında [UIApplication.beginBackgroundTask].
/// Uygulama kısa süre başka uygulamaya geçilince taramanın sürmesine yardım eder.
/// Süre iOS’a bağlıdır; bitince tarama duraklar, öne gelince kaldığı yerden devam eder.
class IosBackgroundWork {
  IosBackgroundWork._();

  static const _channel = MethodChannel('mediaatlas/ios_background');
  static var _holding = false;

  static bool get isSupported => !kIsWeb && hostIsIOS;
  static bool get isHolding => _holding;

  static Future<void> begin({
    String name = 'MediaAtlasScan',
    bool keepScreenOn = true,
  }) async {
    if (!isSupported) return;
    try {
      final ok = await _channel.invokeMethod<bool>('begin', {
        'name': name,
        'keepScreenOn': keepScreenOn,
      });
      _holding = ok == true || _holding;
    } catch (_) {}
  }

  static Future<void> end() async {
    if (!isSupported) return;
    if (!_holding) {
      // Hâlâ native idle-timer / task açık kalmış olabilir.
    }
    _holding = false;
    try {
      await _channel.invokeMethod<void>('end');
    } catch (_) {}
  }
}

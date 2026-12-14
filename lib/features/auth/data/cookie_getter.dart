import 'package:flutter/services.dart';

class CookieGetter {
  static const _channel = MethodChannel('net.mcben.cellpulse/cookies');

  static Future<String> getCookies(String url) async {
    try {
      final result = await _channel.invokeMethod<String>('getCookies', {
        'url': url,
      });
      return result ?? '';
    } on MissingPluginException {
      return '';
    } catch (_) {
      return '';
    }
  }
}

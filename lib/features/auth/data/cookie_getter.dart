import 'package:flutter/services.dart';

class CookieGetter {
  static const _channel = MethodChannel(
    'com.example.ingress_cell_score/cookies',
  );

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

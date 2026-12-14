import 'package:flutter/services.dart';

/// Sends the few strings shown on the Android home-screen widget.
class WidgetSync {
  static const _ch = MethodChannel('arthiq/widget');

  static Future<void> push({
    required String amount,
    required String sub,
    required int accent,
  }) async {
    try {
      await _ch.invokeMethod('update', {
        'title': 'ARTHIQ',
        'amount': amount,
        'sub': sub,
        'accent': accent,
      });
    } catch (_) {}
  }
}

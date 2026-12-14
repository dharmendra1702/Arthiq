import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Hides the app from the recent-apps list and blocks screenshots (Android).
class ScreenSecure {
  static const _ch = MethodChannel('arthiq/secure');

  static Future<void> set(bool on) async {
    try {
      await _ch.invokeMethod('setSecure', {'on': on});
    } catch (_) {}
  }

  /// {model, os, abi} of this phone.
  static Future<Map<String, String>> deviceInfo() async {
    try {
      final m = await _ch.invokeMethod<Map>('deviceInfo');
      return {
        'model': '${m?['model'] ?? ''}',
        'os': '${m?['os'] ?? ''}',
        'abi': '${m?['abi'] ?? ''}',
      };
    } catch (_) {
      return {'model': '', 'os': '', 'abi': ''};
    }
  }

  /// 'wifi', 'mobile', 'none' or 'other'.
  static Future<String> networkType() async {
    try {
      return (await _ch.invokeMethod<String>('networkType')) ?? 'other';
    } catch (_) {
      return 'other';
    }
  }

  /// Opens Android's installer for the APK at [path]. Returns 'ok',
  /// 'permission' (settings were opened so the person can allow installs
  /// from Arthiq) or 'error'.
  static Future<String> installApk(String path) async {
    try {
      return (await _ch.invokeMethod<String>('installApk', {'path': path})) ?? 'error';
    } catch (_) {
      return 'error';
    }
  }

  static Future<String> androidVersion() async {
    try {
      return (await _ch.invokeMethod<String>('androidVersion')) ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Native PBKDF2-HMAC-SHA256. Returns null when the native side cannot do
  /// it (very old Android), and callers fall back to slower Dart code.
  static Future<Uint8List?> pbkdf2(
      String pin, Uint8List salt, int rounds, int bytes) async {
    try {
      return await _ch.invokeMethod<Uint8List>(
          'pbkdf2', {'pin': pin, 'salt': salt, 'rounds': rounds, 'bytes': bytes});
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> keystoreSeal(Uint8List data) async {
    try {
      return await _ch.invokeMethod<Uint8List>('keystoreSeal', {'data': data});
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> keystoreOpen(Uint8List data) async {
    try {
      return await _ch.invokeMethod<Uint8List>('keystoreOpen', {'data': data});
    } catch (_) {
      return null;
    }
  }

  static Future<void> keystoreForget() async {
    try {
      await _ch.invokeMethod('keystoreForget');
    } catch (_) {}
  }
}

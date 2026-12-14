import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ScreenSecurityService {
  ScreenSecurityService._();

  static const _channel = MethodChannel('dafmoney/secure_screen');
  static const _allowKey = 'allow_screenshot';

  static bool _wanted = false;
  static bool _allowed = false;

  static bool get allowed => _allowed;

  static void load(SharedPreferences prefs) =>
      _allowed = prefs.getBool(_allowKey) ?? false;

  static Future<void> setAllowed(SharedPreferences prefs, bool value) async {
    _allowed = value;
    await prefs.setBool(_allowKey, value);
    await setSecure(_wanted);
  }

  static Future<void> setSecure(bool secure) async {
    _wanted = secure;
    try {
      await _channel.invokeMethod<void>('setSecure', secure && !_allowed);
    } catch (_) {}
  }
}

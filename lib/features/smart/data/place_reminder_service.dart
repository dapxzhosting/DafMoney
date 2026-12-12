import 'package:flutter/services.dart';

class SavedPlace {
  const SavedPlace(this.id, this.name);

  final String id;
  final String name;
}

class PlaceStatus {
  const PlaceStatus({
    required this.enabled,
    required this.permission,
    required this.places,
  });

  final bool enabled;
  final String permission;
  final List<SavedPlace> places;

  bool get granted => permission == 'granted';
}

class PlaceReminderService {
  PlaceReminderService._();

  static const _channel = MethodChannel('dafmoney/places');

  static Future<PlaceStatus> status() async {
    final raw = await _channel.invokeMapMethod<String, dynamic>('status');
    return PlaceStatus(
      enabled: raw?['enabled'] as bool? ?? false,
      permission: raw?['permission'] as String? ?? 'location',
      places: [
        for (final p in raw?['places'] as List? ?? const [])
          SavedPlace(p['id'] as String, p['name'] as String),
      ],
    );
  }

  static Future<void> requestPermission() =>
      _channel.invokeMethod('requestPermission');

  static Future<void> setEnabled(bool value) =>
      _channel.invokeMethod('setEnabled', value);

  static Future<void> addHere(String name) =>
      _channel.invokeMethod('addHere', name);

  static Future<void> remove(String id) => _channel.invokeMethod('remove', id);

  static Future<void> clear() async {
    try {
      await _channel.invokeMethod('clear');
    } catch (_) {}
  }

  static Future<void> refresh() async {
    try {
      await _channel.invokeMethod('refresh');
    } catch (_) {}
  }
}

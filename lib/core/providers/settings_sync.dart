import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/allocation/allocation.dart';
import '../../features/dashboard/presentation/home_layout.dart';
import '../../features/smart/presentation/smart_providers.dart';
import '../../features/templates/tx_template.dart';
import '../../features/wishlist/wishlist.dart';
import '../services/screen_security_service.dart';
import 'app_pin_provider.dart';
import 'firebase_providers.dart';
import 'privacy_providers.dart';
import 'quick_entry_provider.dart';
import 'reminder_provider.dart';
import 'shared_prefs_provider.dart';
import 'sound_provider.dart';
import 'login_lock.dart';

class SyncedKey {
  const SyncedKey(this.name, {this.perUser = false});

  final String name;
  final bool perUser;

  String localKey(String uid) => perUser ? '${name}_$uid' : name;
}

const syncedKeys = [
  SyncedKey('hide_balance'),
  SyncedKey('reminder_enabled'),
  SyncedKey('reminder_hour'),
  SyncedKey('reminder_minute'),
  SyncedKey('budget_alerts_enabled'),
  SyncedKey('sound_enabled'),
  SyncedKey('quick_entry_enabled'),
  SyncedKey('home_order'),
  SyncedKey('home_hidden'),
  SyncedKey('allow_screenshot'),
  SyncedKey('smart_missed_enabled'),
  SyncedKey('smart_missed_hour'),
  SyncedKey('smart_routine_dismissed'),
  SyncedKey('app_pin_hash', perUser: true),
  SyncedKey('app_pin_salt', perUser: true),
  SyncedKey('app_pin_len', perUser: true),
  SyncedKey('app_pin_off', perUser: true),
  SyncedKey('tx_templates', perUser: true),
  SyncedKey('salary_alloc', perUser: true),
  SyncedKey('wishlist', perUser: true),
];

String encodePrefValue(Object value) => jsonEncode(value);

Future<void> applyPrefValue(
  SharedPreferences prefs,
  String key,
  String json,
) async {
  final v = jsonDecode(json);
  if (v is bool) {
    await prefs.setBool(key, v);
  } else if (v is int) {
    await prefs.setInt(key, v);
  } else if (v is double) {
    await prefs.setDouble(key, v);
  } else if (v is String) {
    await prefs.setString(key, v);
  } else if (v is List) {
    await prefs.setStringList(key, [for (final e in v) '$e']);
  }
}

class SettingsSync {
  SettingsSync(this._ref);

  final Ref _ref;
  Timer? _timer;
  String? _uid;
  bool _ready = false;
  bool _busy = false;
  bool _blocked = false;
  Map<String, String> _remote = {};
  Set<String> _localNames = {};

  Map<String, String> _snapshot(SharedPreferences prefs, String uid) {
    final out = <String, String>{};
    for (final k in syncedKeys) {
      final v = prefs.get(k.localKey(uid));
      if (v != null) out[k.name] = encodePrefValue(v);
    }
    return out;
  }

  Future<void> start(String uid) async {
    stop();
    _uid = uid;
    _blocked = false;
    try {
      final doc = await _ref
          .read(firestoreProvider)
          .collection('users')
          .doc(uid)
          .get();
      if (_uid != uid) return;
      final raw = doc.data()?['prefs'];
      final remote = <String, String>{};
      if (raw is Map) {
        for (final e in raw.entries) {
          if (e.value is String) remote['${e.key}'] = e.value as String;
        }
      }
      final prefs = _ref.read(sharedPrefsProvider);
      var changed = false;
      for (final k in syncedKeys) {
        final json = remote[k.name];
        if (json == null) continue;
        final key = k.localKey(uid);
        final current = prefs.get(key);
        if (current != null && encodePrefValue(current) == json) continue;
        try {
          await applyPrefValue(prefs, key, json);
          changed = true;
        } catch (_) {}
      }
      _remote = remote;
      _localNames = _snapshot(prefs, uid).keys.toSet();
      _ready = true;
      if (changed) _reload();
      _lockAfterLogin();
      _timer = Timer.periodic(const Duration(seconds: 30), (_) => push());
      await push();
    } catch (_) {
      _lockAfterLogin();
    }
  }

  void _lockAfterLogin() {
    if (!_ref.read(loginLockPendingProvider)) return;
    _ref.read(loginLockPendingProvider.notifier).state = false;
    if (_ref.read(appPinProvider)) {
      _ref.read(loginLockRequestProvider.notifier).state++;
    }
  }

  void _reload() {
    _ref.invalidate(soundEnabledProvider);
    _ref.invalidate(budgetAlertsEnabledProvider);
    _ref.invalidate(hideBalanceProvider);
    _ref.invalidate(homeLayoutProvider);
    _ref.invalidate(dismissedProvider);
    _ref.invalidate(appPinProvider);
    _ref.invalidate(templatesProvider);
    _ref.invalidate(allocationProvider);
    _ref.invalidate(wishlistProvider);
    _ref.invalidate(reminderProvider);
    _ref.invalidate(quickEntryProvider);
    _ref.invalidate(missedProvider);
    ScreenSecurityService.load(_ref.read(sharedPrefsProvider));
    unawaited(_ref.read(reminderProvider.notifier).sync());
    unawaited(_ref.read(quickEntryProvider.notifier).sync());
    unawaited(_ref.read(missedProvider.notifier).sync());
  }

  Future<void> push() async {
    final uid = _uid;
    if (!_ready || _blocked || _busy || uid == null) return;
    _busy = true;
    try {
      final local = _snapshot(_ref.read(sharedPrefsProvider), uid);
      final updates = <String, Object?>{};
      for (final e in local.entries) {
        if (_remote[e.key] != e.value) updates['prefs.${e.key}'] = e.value;
      }
      for (final name in _localNames) {
        if (!local.containsKey(name)) {
          updates['prefs.$name'] = FieldValue.delete();
        }
      }
      if (updates.isEmpty) return;
      await _ref
          .read(firestoreProvider)
          .collection('users')
          .doc(uid)
          .update(updates);
      final next = {..._remote};
      for (final name in _localNames) {
        if (!local.containsKey(name)) next.remove(name);
      }
      next.addAll(local);
      _remote = next;
      _localNames = local.keys.toSet();
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') _blocked = true;
    } catch (_) {
    } finally {
      _busy = false;
    }
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _ready = false;
    _uid = null;
    _remote = {};
    _localNames = {};
  }
}

final settingsSyncProvider = Provider<SettingsSync>((ref) {
  final sync = SettingsSync(ref);
  ref.onDispose(sync.stop);
  return sync;
});

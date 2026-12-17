import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/app_constants.dart';
import 'firebase_providers.dart';
import 'session_providers.dart';
import 'shared_prefs_provider.dart';
import 'account_sync.dart';
import '../../features/transactions/data/transaction_repository.dart'
    show writeSafe;

class AppLockEnabled extends Notifier<bool> {
  bool changedByRemote = false;

  String _key(String? uid) =>
      uid != null ? '${AppConstants.appLockKey}_$uid' : AppConstants.appLockKey;

  @override
  bool build() {
    final uid = ref.watch(uidProvider);
    return ref.read(sharedPrefsProvider).getBool(_key(uid)) ?? false;
  }

  Future<void> set(bool value, {bool syncRemote = true}) async {
    changedByRemote = false;
    state = value;
    await ref
        .read(sharedPrefsProvider)
        .setBool(_key(ref.read(uidProvider)), value);
  }
}

final appLockEnabledProvider = NotifierProvider<AppLockEnabled, bool>(
  AppLockEnabled.new,
);

class AppLockGrace extends Notifier<int> {
  static const options = [0, 60, 300];

  @override
  int build() {
    final uid = ref.watch(uidProvider);
    final prefs = ref.read(sharedPrefsProvider);
    final key = uid != null
        ? '${AppConstants.appLockGraceKey}_$uid'
        : AppConstants.appLockGraceKey;
    final v = prefs.getInt(key);
    var localVal = options.contains(v) ? v! : 0;

    if (uid != null) {
      ref.listen<AsyncValue<DocumentSnapshot<Map<String, dynamic>>>>(
        userDocStreamProvider(uid),
        (previous, next) {
          final data = next.value?.data();
          if (data != null && data.containsKey('appLockGrace')) {
            final remoteVal = (data['appLockGrace'] as num?)?.toInt();
            if (remoteVal != null &&
                options.contains(remoteVal) &&
                remoteVal != state) {
              state = remoteVal;
              ref.read(sharedPrefsProvider).setInt(key, remoteVal);
            }
          }
        },
      );

      final remote = loadedUserData(ref, uid)?['appLockGrace'];
      if (remote is num && options.contains(remote.toInt())) {
        localVal = remote.toInt();
        prefs.setInt(key, localVal);
      }
    }

    return localVal;
  }

  Future<void> set(int seconds) async {
    state = seconds;
    final uid = ref.read(uidProvider);
    final prefs = ref.read(sharedPrefsProvider);
    final key = uid != null
        ? '${AppConstants.appLockGraceKey}_$uid'
        : AppConstants.appLockGraceKey;
    await prefs.setInt(key, seconds);

    if (uid != null) {
      await writeSafe(
        () => ref.read(firestoreProvider).collection('users').doc(uid).set({
          'appLockGrace': seconds,
        }, SetOptions(merge: true)),
      );
    }
  }
}

final appLockGraceProvider = NotifierProvider<AppLockGrace, int>(
  AppLockGrace.new,
);

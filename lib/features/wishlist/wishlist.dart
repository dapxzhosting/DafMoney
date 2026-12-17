import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/session_providers.dart';
import '../../core/providers/shared_prefs_provider.dart';
import '../../core/services/notification_service.dart';

enum WishStatus { waiting, cancelled, bought }

class WishItem {
  const WishItem({
    required this.id,
    required this.name,
    required this.price,
    required this.addedAt,
    required this.waitDays,
    this.status = WishStatus.waiting,
  });

  final String id;
  final String name;
  final int price;
  final DateTime addedAt;
  final int waitDays;
  final WishStatus status;

  DateTime get readyAt =>
      DateTime(addedAt.year, addedAt.month, addedAt.day + waitDays, 9);

  int daysLeft(DateTime now) {
    final left = readyAt.difference(now).inHours / 24;
    return left <= 0 ? 0 : left.ceil();
  }

  WishItem withStatus(WishStatus s) => WishItem(
    id: id,
    name: name,
    price: price,
    addedAt: addedAt,
    waitDays: waitDays,
    status: s,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'price': price,
    'at': addedAt.millisecondsSinceEpoch,
    'wait': waitDays,
    'status': status.name,
  };

  static WishItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    final price = raw['price'];
    final at = raw['at'];
    final wait = raw['wait'];
    if (id is! String || name is! String) return null;
    if (price is! int || at is! int || wait is! int) return null;
    return WishItem(
      id: id,
      name: name,
      price: price,
      addedAt: DateTime.fromMillisecondsSinceEpoch(at),
      waitDays: wait,
      status: WishStatus.values.firstWhere(
        (s) => s.name == raw['status'],
        orElse: () => WishStatus.waiting,
      ),
    );
  }
}

int _notifId(String id) => 21000 + (id.hashCode & 0xfff);

class WishlistNotifier extends Notifier<List<WishItem>> {
  @override
  List<WishItem> build() {
    final uid = ref.watch(uidProvider);
    if (uid == null) return const [];
    final raw = ref.read(sharedPrefsProvider).getString('wishlist_$uid');
    if (raw == null) return const [];
    try {
      return [
        for (final item in jsonDecode(raw) as List)
          if (WishItem.fromJson(item) != null) WishItem.fromJson(item)!,
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _persist(List<WishItem> list) async {
    state = list;
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    await ref
        .read(sharedPrefsProvider)
        .setString(
          'wishlist_$uid',
          jsonEncode([for (final i in list) i.toJson()]),
        );
  }

  Future<void> add(String name, int price, int waitDays) async {
    final item = WishItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name,
      price: price,
      addedAt: DateTime.now(),
      waitDays: waitDays,
    );
    await _persist([item, ...state]);
    try {
      await NotificationService.scheduleOnce(
        id: _notifId(item.id),
        title: 'Masa tunggu selesai',
        body: '$name sudah lewat $waitDays hari. Masih mau dibeli?',
        when: item.readyAt,
      );
    } catch (_) {}
  }

  Future<void> resolve(String id, WishStatus status) async {
    await _persist([
      for (final i in state) i.id == id ? i.withStatus(status) : i,
    ]);
    try {
      await NotificationService.cancel(_notifId(id));
    } catch (_) {}
  }

  Future<void> remove(String id) async {
    await _persist([
      for (final i in state)
        if (i.id != id) i,
    ]);
    try {
      await NotificationService.cancel(_notifId(id));
    } catch (_) {}
  }
}

final wishlistProvider = NotifierProvider<WishlistNotifier, List<WishItem>>(
  WishlistNotifier.new,
);

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/entry_type.dart';
import '../../core/providers/session_providers.dart';
import '../../core/providers/shared_prefs_provider.dart';

class TxTemplate {
  const TxTemplate({
    required this.id,
    required this.name,
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.note,
    this.walletId,
  });

  final String id;
  final String name;
  final EntryType type;
  final int amount;
  final String categoryId;
  final String note;
  final String? walletId;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'amount': amount,
    'categoryId': categoryId,
    'note': note,
    if (walletId != null) 'walletId': walletId,
  };

  static TxTemplate? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final amount = raw['amount'];
    final id = raw['id'];
    final name = raw['name'];
    final categoryId = raw['categoryId'];
    if (amount is! int || id is! String || name is! String) return null;
    if (categoryId is! String) return null;
    final wallet = raw['walletId'];
    return TxTemplate(
      id: id,
      name: name,
      type: EntryType.parse(raw['type'] as String?),
      amount: amount,
      categoryId: categoryId,
      note: (raw['note'] as String?) ?? '',
      walletId: wallet is String ? wallet : null,
    );
  }
}

class TemplatesNotifier extends Notifier<List<TxTemplate>> {
  String? get _key {
    final uid = ref.read(uidProvider);
    return uid == null ? null : 'tx_templates_$uid';
  }

  @override
  List<TxTemplate> build() {
    final uid = ref.watch(uidProvider);
    if (uid == null) return const [];
    final raw = ref.read(sharedPrefsProvider).getString('tx_templates_$uid');
    if (raw == null) return const [];
    try {
      return [
        for (final item in jsonDecode(raw) as List)
          if (TxTemplate.fromJson(item) != null) TxTemplate.fromJson(item)!,
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _persist(List<TxTemplate> list) async {
    state = list;
    final key = _key;
    if (key == null) return;
    await ref
        .read(sharedPrefsProvider)
        .setString(key, jsonEncode([for (final t in list) t.toJson()]));
  }

  Future<void> add(TxTemplate template) =>
      _persist([...state, template].take(12).toList());

  Future<void> remove(String id) => _persist([
    for (final t in state)
      if (t.id != id) t,
  ]);
}

final templatesProvider = NotifierProvider<TemplatesNotifier, List<TxTemplate>>(
  TemplatesNotifier.new,
);

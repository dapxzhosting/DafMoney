import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/session_providers.dart';
import '../../core/providers/shared_prefs_provider.dart';

class AllocationRule {
  const AllocationRule(this.walletId, this.percent);

  final String walletId;
  final int percent;
}

class AllocationState {
  const AllocationState({this.active = false, this.rules = const []});

  final bool active;
  final List<AllocationRule> rules;

  int get totalPercent => rules.fold(0, (s, r) => s + r.percent);

  List<({String walletId, int amount})> plan(
    int income,
    String sourceWalletId,
  ) {
    return [
      for (final r in rules)
        if (r.walletId != sourceWalletId && income * r.percent ~/ 100 > 0)
          (walletId: r.walletId, amount: income * r.percent ~/ 100),
    ];
  }
}

class AllocationNotifier extends Notifier<AllocationState> {
  String? get _key {
    final uid = ref.read(uidProvider);
    return uid == null ? null : 'salary_alloc_$uid';
  }

  @override
  AllocationState build() {
    final uid = ref.watch(uidProvider);
    if (uid == null) return const AllocationState();
    final raw = ref.read(sharedPrefsProvider).getString('salary_alloc_$uid');
    if (raw == null) return const AllocationState();
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return AllocationState(
        active: map['active'] == true,
        rules: [
          for (final r in map['rules'] as List)
            AllocationRule(r['w'] as String, r['p'] as int),
        ],
      );
    } catch (_) {
      return const AllocationState();
    }
  }

  Future<void> _persist(AllocationState next) async {
    state = next;
    final key = _key;
    if (key == null) return;
    await ref
        .read(sharedPrefsProvider)
        .setString(
          key,
          jsonEncode({
            'active': next.active,
            'rules': [
              for (final r in next.rules) {'w': r.walletId, 'p': r.percent},
            ],
          }),
        );
  }

  Future<void> setActive(bool value) =>
      _persist(AllocationState(active: value, rules: state.rules));

  Future<String?> addRule(String walletId, int percent) async {
    if (percent < 1 || percent > 100) return 'Persen harus 1 sampai 100.';
    if (state.rules.any((r) => r.walletId == walletId)) {
      return 'Dompet ini sudah ada di aturan.';
    }
    if (state.totalPercent + percent > 100) {
      return 'Total persen tidak boleh lebih dari 100.';
    }
    await _persist(
      AllocationState(
        active: state.active,
        rules: [...state.rules, AllocationRule(walletId, percent)],
      ),
    );
    return null;
  }

  Future<void> removeRule(String walletId) => _persist(
    AllocationState(
      active: state.active,
      rules: [
        for (final r in state.rules)
          if (r.walletId != walletId) r,
      ],
    ),
  );
}

final allocationProvider =
    NotifierProvider<AllocationNotifier, AllocationState>(
      AllocationNotifier.new,
    );

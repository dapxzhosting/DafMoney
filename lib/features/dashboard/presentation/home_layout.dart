import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/shared_prefs_provider.dart';
import '../../../core/widgets/app_card.dart';

abstract class HomeSection {
  static const all = [
    'insights',
    'wallets',
    'challenge',
    'budgets',
    'recent',
    'categories',
    'trend',
  ];

  static const labels = {
    'insights': 'Wawasan dan Kilas',
    'wallets': 'Dompet',
    'challenge': 'Tantangan',
    'budgets': 'Anggaran bulan ini',
    'recent': 'Transaksi terbaru',
    'categories': 'Pengeluaran per kategori',
    'trend': 'Tren 6 bulan',
  };
}

class HomeLayout {
  const HomeLayout(this.order, this.hidden);

  final List<String> order;
  final Set<String> hidden;

  List<String> get visible => [
    for (final k in order)
      if (!hidden.contains(k)) k,
  ];
}

class HomeLayoutNotifier extends Notifier<HomeLayout> {
  static const _orderKey = 'home_order';
  static const _hiddenKey = 'home_hidden';

  @override
  HomeLayout build() {
    final prefs = ref.read(sharedPrefsProvider);
    final saved = prefs.getStringList(_orderKey) ?? const <String>[];
    final order = [
      for (final k in saved)
        if (HomeSection.all.contains(k)) k,
    ];
    for (final k in HomeSection.all) {
      if (!order.contains(k)) order.add(k);
    }
    final hidden = (prefs.getStringList(_hiddenKey) ?? const <String>[])
        .where(HomeSection.all.contains)
        .toSet();
    return HomeLayout(order, hidden);
  }

  Future<void> _save(HomeLayout next) async {
    state = next;
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setStringList(_orderKey, next.order);
    await prefs.setStringList(_hiddenKey, next.hidden.toList());
  }

  Future<void> move(int from, int to) {
    final order = [...state.order];
    final item = order.removeAt(from);
    order.insert(to, item);
    return _save(HomeLayout(order, state.hidden));
  }

  Future<void> toggle(String key) {
    final hidden = {...state.hidden};
    if (!hidden.remove(key)) hidden.add(key);
    return _save(HomeLayout(state.order, hidden));
  }

  Future<void> reset() => _save(const HomeLayout(HomeSection.all, {}));
}

final homeLayoutProvider = NotifierProvider<HomeLayoutNotifier, HomeLayout>(
  HomeLayoutNotifier.new,
);

class HomeLayoutPage extends ConsumerWidget {
  const HomeLayoutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(homeLayoutProvider);
    final notifier = ref.read(homeLayoutProvider.notifier);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Susunan beranda'),
        actions: [
          TextButton(onPressed: notifier.reset, child: const Text('Atur ulang')),
        ],
      ),
      body: ReorderableListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        onReorderStart: (_) => HapticFeedback.selectionClick(),
        onReorder: (from, to) {
          notifier.move(from, to > from ? to - 1 : to);
        },
        children: [
          for (var i = 0; i < layout.order.length; i++)
            Padding(
              key: ValueKey(layout.order[i]),
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                child: SwitchListTile(
                  secondary: ReorderableDragStartListener(
                    index: i,
                    child: Icon(
                      Icons.drag_indicator_rounded,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  title: Text(
                    HomeSection.labels[layout.order[i]]!,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  value: !layout.hidden.contains(layout.order[i]),
                  onChanged: (_) => notifier.toggle(layout.order[i]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

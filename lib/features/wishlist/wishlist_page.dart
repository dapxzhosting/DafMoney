import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/amount_formatter.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbar.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/form_bits.dart';
import 'wishlist.dart';
import '../../core/widgets/app_card.dart';

class WishlistPage extends ConsumerWidget {
  const WishlistPage({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final price = TextEditingController();
    var wait = 7;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Barang incaran'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: name,
                  autofocus: true,
                  maxLength: 40,
                  decoration: const InputDecoration(labelText: 'Nama barang'),
                ),
                AmountField(controller: price, label: 'Perkiraan harga'),
                const SizedBox(height: 16),
                const Text('Masa tunggu'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final d in const [3, 7, 14, 30])
                      ChoiceChip(
                        label: Text('$d hari'),
                        selected: wait == d,
                        onSelected: (_) => setState(() => wait = d),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    final label = name.text.trim();
    final value = parseAmount(price.text) ?? 0;
    name.dispose();
    price.dispose();
    if (ok != true || !context.mounted) return;
    if (label.isEmpty || value <= 0) {
      context.showSnack('Isi nama dan harga.', error: true);
      return;
    }
    await ref.read(wishlistProvider.notifier).add(label, value, wait);
  }

  Future<void> _bought(BuildContext context, WidgetRef ref, WishItem i) async {
    if (i.daysLeft(DateTime.now()) > 0) {
      final ok = await confirmDialog(
        context,
        title: 'Masa tunggu belum selesai',
        message:
            'Masih ${i.daysLeft(DateTime.now())} hari lagi. Tetap tandai sudah dibeli?',
        confirmLabel: 'Tetap beli',
      );
      if (!ok) return;
    }
    await ref.read(wishlistProvider.notifier).resolve(i.id, WishStatus.bought);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final items = ref.watch(wishlistProvider);
    final waiting = [
      for (final i in items)
        if (i.status == WishStatus.waiting) i,
    ];
    final cancelled = [
      for (final i in items)
        if (i.status == WishStatus.cancelled) i,
    ];
    final history = [
      for (final i in items)
        if (i.status != WishStatus.waiting) i,
    ];
    final saved = cancelled.fold(0, (s, i) => s + i.price);
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(title: const Text('Wishlist')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Barang'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Uang terselamatkan',
                  style: tt.labelLarge?.copyWith(color: cs.onPrimaryContainer),
                ),
                const SizedBox(height: 4),
                Text(
                  Fmt.rupiah(saved),
                  style: tt.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: cs.onPrimaryContainer,
                  ),
                ),
                Text(
                  '${cancelled.length} barang batal dibeli setelah masa tunggu',
                  style: tt.bodySmall?.copyWith(color: cs.onPrimaryContainer),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (waiting.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text(
                'Tambah barang yang kamu incar. Setelah masa tunggu lewat, kamu ditanya lagi apakah masih benar-benar ingin membelinya.',
                textAlign: TextAlign.center,
                style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          for (final i in waiting)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              i.name,
                              style: tt.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            Fmt.rupiah(i.price),
                            style: tt.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          minHeight: 8,
                          value: (1 - i.daysLeft(now) / i.waitDays)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        i.daysLeft(now) == 0
                            ? 'Masa tunggu selesai. Masih mau?'
                            : 'Tunggu ${i.daysLeft(now)} hari lagi',
                        style: tt.bodySmall?.copyWith(
                          color: i.daysLeft(now) == 0
                              ? cs.primary
                              : cs.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => ref
                                .read(wishlistProvider.notifier)
                                .resolve(i.id, WishStatus.cancelled),
                            child: const Text('Batal beli'),
                          ),
                          FilledButton.tonal(
                            onPressed: () => _bought(context, ref, i),
                            child: const Text('Sudah beli'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (history.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Riwayat',
              style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            for (final i in history.take(10))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  i.status == WishStatus.cancelled
                      ? Icons.savings_rounded
                      : Icons.shopping_bag_rounded,
                  color: i.status == WishStatus.cancelled
                      ? cs.primary
                      : cs.onSurfaceVariant,
                ),
                title: Text(i.name),
                subtitle: Text(
                  i.status == WishStatus.cancelled ? 'Batal dibeli' : 'Dibeli',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(Fmt.rupiah(i.price)),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () =>
                          ref.read(wishlistProvider.notifier).remove(i.id),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

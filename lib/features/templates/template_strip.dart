import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/entry_type.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbar.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../categories/presentation/providers/category_providers.dart';
import '../transactions/presentation/providers/transaction_providers.dart';
import '../wallets/presentation/providers/wallet_providers.dart';
import 'tx_template.dart';

class TemplateStrip extends ConsumerWidget {
  const TemplateStrip({super.key});

  Future<void> _use(
    BuildContext context,
    WidgetRef ref,
    TxTemplate t,
  ) async {
    final cats = ref.read(categoriesProvider).valueOrNull ?? const [];
    if (!cats.any((c) => c.id == t.categoryId)) {
      context.showSnack('Kategori template sudah dihapus.', error: true);
      return;
    }
    final wallets = ref.read(walletsProvider).valueOrNull ?? const [];
    final walletId = wallets.any((w) => w.id == t.walletId)
        ? t.walletId
        : (wallets.isEmpty ? null : wallets.first.id);
    HapticFeedback.mediumImpact();
    final now = DateTime.now();
    final error = await ref
        .read(transactionActionsProvider)
        .add(
          type: t.type,
          amount: t.amount,
          categoryId: t.categoryId,
          note: t.note,
          date: DateTime(now.year, now.month, now.day),
          walletId: walletId,
        );
    if (!context.mounted) return;
    context.showSnack(
      error ?? '${t.name} tercatat ${Fmt.rupiah(t.amount)}.',
      error: error != null,
    );
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    TxTemplate t,
  ) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus template?',
      message: '"${t.name}" akan dihapus dari daftar template.',
      confirmLabel: 'Hapus',
    );
    if (ok) await ref.read(templatesProvider.notifier).remove(t.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(templatesProvider);
    if (list.isEmpty) return const SizedBox.shrink();
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Template, ketuk untuk mencatat',
            style: tt.labelLarge?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final t = list[i];
                final income = t.type == EntryType.income;
                return GestureDetector(
                  onLongPress: () => _remove(context, ref, t),
                  child: ActionChip(
                    avatar: Icon(
                      income
                          ? Icons.north_east_rounded
                          : Icons.south_east_rounded,
                      size: 16,
                    ),
                    label: Text('${t.name} · ${Fmt.rupiahCompact(t.amount)}'),
                    onPressed: () => _use(context, ref, t),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

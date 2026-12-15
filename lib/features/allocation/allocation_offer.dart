import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/formatters.dart';
import '../../core/utils/snackbar.dart';
import '../transfers/presentation/transfer_providers.dart';
import '../wallets/domain/wallet.dart';
import '../wallets/presentation/providers/wallet_providers.dart';
import 'allocation.dart';

Future<void> offerSalaryAllocation(
  BuildContext context,
  WidgetRef ref, {
  required int amount,
  required String? walletId,
  required String categoryName,
  required DateTime date,
}) async {
  final state = ref.read(allocationProvider);
  if (!state.active || walletId == null) return;
  if (!categoryName.toLowerCase().contains('gaji')) return;
  final plan = state.plan(amount, walletId);
  if (plan.isEmpty) return;
  final wallets = ref.read(walletsProvider).valueOrNull ?? const <Wallet>[];
  final names = {for (final w in wallets) w.id: w.name};
  plan.removeWhere((p) => !names.containsKey(p.walletId));
  if (plan.isEmpty) return;

  final ok = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (context) {
      final tt = Theme.of(context).textTheme;
      final total = plan.fold<int>(0, (s, p) => s + p.amount);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Bagi gaji ${Fmt.rupiah(amount)}?',
                style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              for (final p in plan)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.swap_horiz_rounded),
                  title: Text(names[p.walletId]!),
                  trailing: Text(
                    Fmt.rupiah(p.amount),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              const Divider(),
              Text(
                'Sisa di ${names[walletId] ?? 'dompet asal'}: ${Fmt.rupiah(amount - total)}',
                style: tt.bodyMedium,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Bagikan sekarang'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Lewati'),
              ),
            ],
          ),
        ),
      );
    },
  );
  if (ok != true) return;
  String? failure;
  for (final p in plan) {
    failure ??= await ref
        .read(transferActionsProvider)
        .add(
          fromWalletId: walletId,
          toWalletId: p.walletId,
          amount: p.amount,
          note: 'Alokasi gaji',
          date: date,
        );
  }
  if (!context.mounted) return;
  context.showSnack(failure ?? 'Gaji dibagikan.', error: failure != null);
}

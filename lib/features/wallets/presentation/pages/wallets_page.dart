import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_images.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/snackbar.dart';
import '../../../../core/widgets/animated_amount.dart';
import '../../../../core/widgets/async_view.dart';
import '../../../../core/widgets/category_avatar.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/fab_scroll.dart';
import '../../../settings/presentation/providers/settings_providers.dart';
import '../../../transactions/domain/money_transaction.dart';
import '../../../transactions/presentation/providers/transaction_providers.dart';
import '../../domain/wallet.dart';
import '../providers/wallet_providers.dart';
import '../wallet_style.dart';
import '../widgets/wallet_adjust_sheet.dart';
import '../widgets/wallet_form_sheet.dart';
import '../../../transfers/presentation/transfer_history.dart';
import '../../../transfers/presentation/transfer_sheet.dart';
import '../../../../core/widgets/app_card.dart';

class WalletsPage extends ConsumerWidget {
  const WalletsPage({super.key});

  Future<void> _delete(BuildContext context, WidgetRef ref, Wallet w) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus dompet?',
      message:
          'Dompet "${w.name}" akan dihapus. Transaksinya tidak ikut terhapus dan menjadi "tanpa dompet".',
      confirmLabel: 'Hapus',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final err = await ref.read(walletActionsProvider).delete(w.id);
    if (!context.mounted) return;
    if (err != null) context.showSnack(err, error: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallets = ref.watch(walletsProvider);
    final totals =
        ref.watch(walletTotalsProvider).valueOrNull ??
        const <String, Balance>{};
    final all = ref.watch(balanceProvider).valueOrNull ?? Balance.zero;
    final profileInitial =
        ref.watch(userProfileProvider).valueOrNull?.initialBalance ?? 0;
    final walletsInitial = ref.watch(walletsInitialSumProvider);
    final totalBalance = all.total + profileInitial + walletsInitial;
    final unassigned = totals[''];

    return FabScroll(
      builder: (context, fabExtended, onScroll) => Scaffold(
        appBar: AppBar(
          title: const Text('Dompet'),
          actions: [
            IconButton(
              tooltip: 'Transfer antar dompet',
              onPressed: () => showTransferSheet(context),
              icon: const Icon(Icons.swap_horiz_rounded),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          isExtended: fabExtended,
          onPressed: () => showWalletSheet(context),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Dompet'),
        ),
        body: NotificationListener<ScrollNotification>(
          onNotification: onScroll,
          child: AsyncView<List<Wallet>>(
            value: wallets,
            onRetry: () => ref.invalidate(walletsProvider),
            data: (list) {
              if (list.isEmpty) {
                return EmptyState(
                  image: AppImages.walletEmpty,
                  icon: Icons.account_balance_wallet_rounded,
                  title: 'Belum ada dompet',
                  message: 'Pisahkan saldo Anda, mis. Tunai, rekening bank, atau dompet digital.',
                  actionLabel: 'Tambah dompet',
                  onAction: () => showWalletSheet(context),
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
                children: [
                  _TotalCard(
                    total: totalBalance,
                    parts: [
                      for (final w in list)
                        (
                          w.color,
                          w.initialBalance + (totals[w.id]?.total ?? 0),
                          w.name,
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.4,
                    children: [
                      for (final w in list)
                        _WalletCard(
                          wallet: w,
                          balance:
                              w.initialBalance + (totals[w.id]?.total ?? 0),
                          onTap: () => showWalletSheet(context, initial: w),
                          onAdjust: () => showWalletAdjustSheet(
                            context,
                            wallet: w,
                            balance:
                                w.initialBalance + (totals[w.id]?.total ?? 0),
                          ),
                          onDelete: () => _delete(context, ref, w),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (unassigned != null && (unassigned.total != 0))
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: _UnassignedCard(net: unassigned.total),
                    ),
                  const TransferHistory(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.total, required this.parts});

  final int total;
  final List<(Color, int, String)> parts;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final dark = cs.brightness == Brightness.dark;
    const white = Colors.white;
    final positive = [
      for (final p in parts)
        if (p.$2 > 0) p,
    ];
    final sum = positive.fold<int>(0, (s, p) => s + p.$2);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color.lerp(cs.primary, Colors.black, dark ? 0.40 : 0.06)!,
            Color.lerp(cs.primary, Colors.black, 0.72)!,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border(left: BorderSide(color: cs.primary, width: 6)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'TOTAL SALDO',
                style: tt.labelSmall?.copyWith(
                  color: white.withValues(alpha: 0.8),
                  letterSpacing: 2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                '${parts.length} dompet',
                style: tt.labelSmall?.copyWith(
                  color: white.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedAmount(
              value: total,
              style: tt.displaySmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: white,
                letterSpacing: -1,
              ),
            ),
          ),
          if (positive.length > 1 && sum > 0) ...[
            const SizedBox(height: 18),
            SizedBox(
              height: 12,
              child: Row(
                children: [
                  for (var i = 0; i < positive.length; i++) ...[
                    if (i > 0) const SizedBox(width: 2),
                    Expanded(
                      flex: positive[i].$2,
                      child: ColoredBox(color: positive[i].$1),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            for (final p in positive.take(4))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Container(width: 10, height: 10, color: p.$1),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        p.$3,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tt.bodySmall?.copyWith(
                          color: white.withValues(alpha: 0.9),
                        ),
                      ),
                    ),
                    Text(
                      '${(p.$2 * 100 / sum).round()}%',
                      style: tt.bodySmall?.copyWith(
                        color: white,
                        fontWeight: FontWeight.w800,
                      ),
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

class _WalletCard extends StatelessWidget {
  const _WalletCard({
    required this.wallet,
    required this.balance,
    required this.onTap,
    required this.onAdjust,
    required this.onDelete,
  });

  final Wallet wallet;
  final int balance;
  final VoidCallback onTap;
  final VoidCallback onAdjust;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final fin = context.finance;
    final base = Theme.of(context).cardTheme.color ?? cs.surface;
    return AppCard(
      color: Color.alphaBlend(wallet.color.withValues(alpha: 0.14), base),
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  CategoryAvatar(icon: wallet.icon, color: wallet.color),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      wallet.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: PopupMenuButton<int>(
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 20,
                        color: cs.onSurfaceVariant,
                      ),
                      onSelected: (v) => v == 0 ? onAdjust() : onDelete(),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 0, child: Text('Tambah selisih')),
                        PopupMenuItem(value: 1, child: Text('Hapus dompet')),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AnimatedAmount(
                    value: balance,
                    style: tt.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: balance < 0 ? fin.expense : cs.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UnassignedCard extends StatelessWidget {
  const _UnassignedCard({required this.net});

  final int net;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return AppCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            CategoryAvatar(
              icon: Icons.help_outline_rounded,
              color: const Color(0xFF9CA3AF),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tanpa dompet',
                    style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Selisih transaksi yang belum dikaitkan ke dompet',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              Fmt.rupiah(net),
              style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

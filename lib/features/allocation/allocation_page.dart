import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/snackbar.dart';
import '../../core/widgets/settings_group.dart';
import '../wallets/domain/wallet.dart';
import '../wallets/presentation/providers/wallet_providers.dart';
import 'allocation.dart';

class AllocationPage extends ConsumerWidget {
  const AllocationPage({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final wallets = ref.read(walletsProvider).valueOrNull ?? const <Wallet>[];
    final used = ref.read(allocationProvider).rules.map((r) => r.walletId);
    final options = [for (final w in wallets) if (!used.contains(w.id)) w];
    if (options.isEmpty) {
      context.showSnack('Tidak ada dompet yang tersisa.', error: true);
      return;
    }
    var selected = options.first.id;
    final percent = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Tambah aturan'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selected,
                decoration: const InputDecoration(labelText: 'Dompet tujuan'),
                items: [
                  for (final w in options)
                    DropdownMenuItem(value: w.id, child: Text(w.name)),
                ],
                onChanged: (v) => setState(() => selected = v ?? selected),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: percent,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Persen dari gaji',
                  suffixText: '%',
                ),
              ),
            ],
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
    final value = int.tryParse(percent.text.trim());
    percent.dispose();
    if (ok != true || !context.mounted) return;
    final error = await ref
        .read(allocationProvider.notifier)
        .addRule(selected, value ?? 0);
    if (error != null && context.mounted) context.showSnack(error, error: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(allocationProvider);
    final wallets = ref.watch(walletsProvider).valueOrNull ?? const <Wallet>[];
    final names = {for (final w in wallets) w.id: w.name};
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Alokasi gaji')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: [
          SettingsGroup(
            children: [
              SwitchListTile(
                secondary: const SettingsIcon(Icons.pie_chart_rounded),
                title: const Text(
                  'Tawarkan pembagian gaji',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Muncul saat kamu mencatat pemasukan berkategori "Gaji".',
                ),
                value: state.active,
                onChanged: (v) =>
                    ref.read(allocationProvider.notifier).setActive(v),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Aturan (${state.totalPercent}% dari 100%)',
            children: [
              for (final r in state.rules)
                ListTile(
                  leading: const SettingsIcon(Icons.account_balance_wallet_rounded),
                  title: Text(names[r.walletId] ?? 'Dompet dihapus'),
                  subtitle: Text('${r.percent}% dari gaji'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => ref
                        .read(allocationProvider.notifier)
                        .removeRule(r.walletId),
                  ),
                ),
              ListTile(
                leading: const SettingsIcon(Icons.add_rounded),
                title: const Text('Tambah aturan'),
                onTap: state.totalPercent >= 100
                    ? null
                    : () => _add(context, ref),
              ),
            ],
          ),
          Text(
            'Sisanya tetap di dompet tempat gaji dicatat. Pembagian dibuat sebagai transfer antar dompet dan hanya dijalankan setelah kamu menyetujuinya.',
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

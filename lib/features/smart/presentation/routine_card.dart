import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/utils/snackbar.dart';
import '../../categories/presentation/category_style.dart';
import '../../categories/presentation/providers/category_providers.dart';
import '../../recurring/presentation/recurring_providers.dart';
import '../domain/habit_detector.dart';
import 'smart_providers.dart';
import '../../../core/widgets/app_card.dart';

class RoutineSuggestionCard extends ConsumerStatefulWidget {
  const RoutineSuggestionCard({super.key});

  @override
  ConsumerState<RoutineSuggestionCard> createState() => _State();
}

class _State extends ConsumerState<RoutineSuggestionCard> {
  bool _saving = false;

  Future<void> _accept(RoutineSuggestion s) async {
    setState(() => _saving = true);
    final error = await ref
        .read(recurringActionsProvider)
        .add(
          type: s.last.type,
          amount: s.amount,
          categoryId: s.last.categoryId,
          note: s.last.note,
          frequency: s.frequency,
          startDate: s.nextDate,
          walletId: s.last.walletId,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    context.showSnack(
      error ?? 'Dijadikan transaksi berulang.',
      error: error != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(routineSuggestionsProvider);
    if (list.isEmpty) return const SizedBox.shrink();
    final s = list.first;
    final name = s.last.note.trim().isEmpty
        ? resolveCategory(
            ref.watch(categoryMapProvider),
            s.last.categoryId,
          ).name
        : s.last.note.trim();
    return AppCard(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sepertinya $name ini rutin',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              '${s.count}x tercatat, sekitar ${Fmt.rupiah(s.amount)} (${s.frequency.label.toLowerCase()}). Berikutnya ${Fmt.dateShort(s.nextDate)}.',
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => ref.read(dismissedProvider.notifier).add(s.key),
                  child: const Text('Abaikan'),
                ),
                FilledButton.tonal(
                  onPressed: _saving ? null : () => _accept(s),
                  child: const Text('Jadikan berulang'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

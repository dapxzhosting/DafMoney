import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_images.dart';
import '../../../../core/models/entry_type.dart';
import '../../../../core/providers/session_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/snackbar.dart';
import '../../../../core/widgets/async_view.dart';
import '../../../../core/widgets/category_avatar.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/fab_scroll.dart';
import '../../../../core/widgets/month_selector.dart';
import '../../../categories/presentation/category_style.dart';
import '../../../categories/presentation/providers/category_providers.dart';
import '../../domain/budget.dart';
import '../providers/budget_providers.dart';
import '../widgets/budget_form_sheet.dart';
import '../../../../core/widgets/app_card.dart';

Color budgetColor(BuildContext context, BudgetStatus s) {
  final fin = context.finance;
  switch (s) {
    case BudgetStatus.safe:
      return fin.income;
    case BudgetStatus.warning:
      return fin.warning;
    case BudgetStatus.over:
      return fin.expense;
  }
}

class BudgetsPage extends ConsumerWidget {
  const BudgetsPage({super.key});

  void _openAdd(
    BuildContext context,
    WidgetRef ref,
    List<BudgetProgress> current,
  ) {
    final month = ref.read(selectedMonthProvider);
    final cats = ref.read(categoriesProvider).valueOrNull ?? const [];
    final used = current.map((p) => p.budget.categoryId).toSet();
    final choices = cats
        .where((c) => c.type == EntryType.expense && !used.contains(c.id))
        .toList();
    if (choices.isEmpty) {
      context.showSnack(
        'Semua kategori pengeluaran sudah punya anggaran bulan ini.',
        error: true,
      );
      return;
    }
    showBudgetSheet(context, month: month, choices: choices);
  }

  Future<void> _copy(BuildContext context, WidgetRef ref) async {
    final month = ref.read(selectedMonthProvider);
    final err = await ref
        .read(budgetActionsProvider)
        .copyFromPreviousMonth(month);
    if (!context.mounted) return;
    context.showSnack(
      err ?? 'Anggaran bulan lalu berhasil disalin.',
      error: err != null,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(budgetProgressProvider);
    final cats = ref.watch(categoryMapProvider);
    final month = ref.watch(selectedMonthProvider);
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;

    return FabScroll(
      builder: (context, fabExtended, onScroll) => Scaffold(
        appBar: AppBar(title: const Text('Anggaran')),
        floatingActionButton: FloatingActionButton.extended(
          isExtended: fabExtended,
          onPressed: () =>
              _openAdd(context, ref, progress.valueOrNull ?? const []),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Anggaran'),
        ),
        body: NotificationListener<ScrollNotification>(
          onNotification: onScroll,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: MonthSelector(),
              ),
              Expanded(
                child: AsyncView<List<BudgetProgress>>(
                  value: progress,
                  data: (list) {
                    if (list.isEmpty) {
                      return Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          EmptyState(
                            image: AppImages.budgetEmpty,
                            icon: Icons.pie_chart_rounded,
                            title: 'Belum ada anggaran',
                            message:
                                'Atur batas pengeluaran per kategori untuk ${Fmt.monthYear(month)}.',
                            actionLabel: 'Tambah anggaran',
                            onAction: () => _openAdd(context, ref, list),
                          ),
                          TextButton(
                            onPressed: () => _copy(context, ref),
                            child: const Text('Salin dari bulan lalu'),
                          ),
                        ],
                      );
                    }

                    final totalBudget = list.fold<int>(
                      0,
                      (s, p) => s + p.budget.amount,
                    );
                    final totalSpent = list.fold<int>(0, (s, p) => s + p.spent);
                    final overall = totalBudget == 0
                        ? 0.0
                        : totalSpent / totalBudget;
                    final overallStatus = overall >= 1
                        ? BudgetStatus.over
                        : (overall >= 0.8
                              ? BudgetStatus.warning
                              : BudgetStatus.safe);
                    final overallColor = budgetColor(context, overallStatus);
                    final now = DateTime.now();
                    final isCurrent =
                        month.year == now.year && month.month == now.month;
                    final daysLeft = isCurrent
                        ? DateTime(month.year, month.month + 1, 0).day -
                              now.day +
                              1
                        : 0;
                    final perDay = isCurrent && totalBudget > totalSpent
                        ? (totalBudget - totalSpent) ~/ daysLeft
                        : null;
                    final sorted = [...list]
                      ..sort((a, c) => c.ratio.compareTo(a.ratio));

                    return ListView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                      children: [
                        AppCard(
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Row(
                              children: [
                                _Ring(value: overall, color: overallColor),
                                const SizedBox(width: 18),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Total terpakai',
                                        style: tt.labelLarge?.copyWith(
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        Fmt.rupiah(totalSpent),
                                        style: tt.titleLarge?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        'dari ${Fmt.rupiah(totalBudget)}',
                                        style: tt.bodySmall?.copyWith(
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        totalBudget - totalSpent >= 0
                                            ? 'Sisa ${Fmt.rupiah(totalBudget - totalSpent)}'
                                            : 'Melebihi ${Fmt.rupiah(totalSpent - totalBudget)}',
                                        style: tt.bodySmall?.copyWith(
                                          color: overallColor,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (perDay != null)
                                        Text(
                                          'Rata-rata ${Fmt.rupiah(perDay)} per hari untuk $daysLeft hari lagi',
                                          style: tt.bodySmall?.copyWith(
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: 2,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 0.9,
                          children: [
                            for (final p in sorted)
                              _BudgetCard(
                                progress: p,
                                onTap: () => showBudgetSheet(
                                  context,
                                  month: month,
                                  choices: const [],
                                  existing: p.budget,
                                  existingCategory: cats[p.budget.categoryId],
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: 84,
      height: 84,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0).toDouble()),
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: v,
              strokeWidth: 9,
              strokeCap: StrokeCap.round,
              color: color,
              backgroundColor: cs.outlineVariant.withValues(alpha: 0.4),
            ),
            Center(
              child: Text(
                Fmt.percent(value),
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0).toDouble()),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => LinearProgressIndicator(
          value: v,
          minHeight: 10,
          color: color,
          backgroundColor: cs.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
    );
  }
}

class _BudgetCard extends ConsumerWidget {
  const _BudgetCard({required this.progress, required this.onTap});

  final BudgetProgress progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final cats = ref.watch(categoryMapProvider);
    final look = resolveCategory(cats, progress.budget.categoryId);
    final color = budgetColor(context, progress.status);
    final over = progress.remaining < 0;

    return AppCard(
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CategoryAvatar(icon: look.icon, color: look.color, size: 40),
                  const Spacer(),
                  Text(
                    Fmt.percent(progress.ratio),
                    style: tt.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                look.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text(
                'dari ${Fmt.rupiahCompact(progress.budget.amount)}',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              _Bar(value: progress.ratio, color: color),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  over
                      ? 'Lebih ${Fmt.rupiah(-progress.remaining)}'
                      : 'Sisa ${Fmt.rupiah(progress.remaining)}',
                  style: tt.bodySmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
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

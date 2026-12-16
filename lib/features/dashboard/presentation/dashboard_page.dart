import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import '../../transfers/presentation/transfer_sheet.dart';
import '../../smart/presentation/routine_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/models/entry_type.dart';
import '../../../core/providers/app_lock_providers.dart';
import '../../../core/providers/firebase_providers.dart';
import '../../../core/providers/privacy_providers.dart';
import '../../../core/providers/session_providers.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/widget_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/snackbar.dart';
import '../../../core/widgets/animated_amount.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/category_avatar.dart';
import '../../../core/widgets/charts/category_donut.dart';
import '../../../core/widgets/charts/month_bar_chart.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/speed_dial_fab.dart';
import '../../../core/widgets/sync_status_banner.dart';
import '../../budgets/domain/budget.dart';
import '../../budgets/presentation/pages/budgets_page.dart';
import '../../budgets/presentation/providers/budget_providers.dart';
import '../../categories/presentation/category_style.dart';
import '../../categories/presentation/providers/category_providers.dart';
import '../../challenge/presentation/challenge_card.dart';
import '../../export/domain/export_builder.dart';
import '../../export/domain/export_report.dart';
import '../../insights/domain/insight_engine.dart';
import '../../insights/presentation/insight_share_page.dart';
import '../../insights/presentation/insights_carousel.dart';
import '../../insights/presentation/month_story_page.dart';
import '../../reports/domain/report_calculator.dart';
import '../../settings/presentation/providers/settings_providers.dart';
import '../../transactions/domain/money_transaction.dart';
import '../../transactions/presentation/providers/transaction_providers.dart';
import '../../transactions/presentation/widgets/transaction_tile.dart';
import '../../wallets/domain/wallet.dart';
import '../../wallets/presentation/providers/wallet_providers.dart';
import '../../wallets/presentation/wallet_style.dart';
import '../../../core/widgets/motion.dart';
import '../../templates/template_strip.dart';
import 'home_layout.dart';
import '../../../core/widgets/app_card.dart';

final dashboardRangeProvider = Provider.autoDispose<DateRange>((ref) {
  final m = ref.watch(selectedMonthProvider);
  return DateRange(
    DateTime(m.year, m.month - 5),
    DateTime(m.year, m.month + 1),
  );
});

final dashboardTransactionsProvider =
    Provider.autoDispose<AsyncValue<List<MoneyTransaction>>>((ref) {
      return ref.watch(
        transactionsByRangeProvider(ref.watch(dashboardRangeProvider)),
      );
    });

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  bool _dialOpen = false;
  bool _compact = false;
  String? _widgetSignature;

  static const _compactThreshold = 250.0;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final pixels = n.metrics.pixels;
    final compact = pixels > _compactThreshold;
    if (compact != _compact) setState(() => _compact = compact);
    return false;
  }

  void _closeDial() {
    if (_dialOpen) setState(() => _dialOpen = false);
  }

  void _addTransaction(EntryType type) {
    setState(() => _dialOpen = false);
    context.push('${AppRoutes.transactionForm}?type=${type.name}');
  }

  void _openStory(
    List<MoneyTransaction> monthTxns,
    List<MoneyTransaction> all,
  ) {
    final month = ref.read(selectedMonthProvider);
    final report = buildExportReport(
      scope: ExportScope.month,
      range: DateRange.month(month),
      txns: monthTxns,
      cats: ref.read(categoryMapProvider),
      wallets: ref.read(walletMapProvider),
      previous: previousPeriodTxns(
        scope: ExportScope.month,
        start: month,
        all: all,
      ),
    );
    Navigator.of(
      context,
      rootNavigator: true,
    ).push(MonthStoryPage.route(report));
  }

  Future<void> _openYearStory(int year) async {
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    try {
      final repo = ref.read(transactionRepositoryProvider);
      final current = await repo
          .watchRange(uid, DateRange(DateTime(year), DateTime(year + 1)))
          .first
          .timeout(const Duration(seconds: 20));
      final before = await repo
          .watchRange(uid, DateRange(DateTime(year - 1), DateTime(year)))
          .first
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      if (current.isEmpty) {
        context.showSnack('Belum ada transaksi di tahun $year.');
        return;
      }
      final report = buildExportReport(
        scope: ExportScope.year,
        range: DateRange(DateTime(year), DateTime(year + 1)),
        txns: current,
        cats: ref.read(categoryMapProvider),
        wallets: ref.read(walletMapProvider),
        previous: previousPeriodTxns(
          scope: ExportScope.year,
          start: DateTime(year),
          all: before,
        ),
      );
      await Navigator.of(
        context,
        rootNavigator: true,
      ).push(MonthStoryPage.route(report));
    } catch (e) {
      if (mounted) context.showSnack(errorText(e), error: true);
    }
  }

  void _shareInsight(Insight insight, DateTime month) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => InsightSharePage(
          insight: insight,
          periodLabel: Fmt.monthYear(month),
        ),
      ),
    );
  }

  List<double> _sparkline(List<MoneyTransaction> all) {
    final today = DateTime.now();
    final days = List.generate(
      7,
      (i) => DateTime(today.year, today.month, today.day - (6 - i)),
    );
    final net = <DateTime, int>{for (final d in days) d: 0};
    for (final t in all) {
      final d = DateTime(t.date.year, t.date.month, t.date.day);
      if (!net.containsKey(d)) continue;
      net[d] = net[d]! + (t.type == EntryType.income ? t.amount : -t.amount);
    }
    if (net.values.every((v) => v == 0)) return const <double>[];
    var running = 0;
    return [for (final d in days) (running += net[d]!).toDouble()];
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(selectedMonthProvider);
    final txAsync = ref.watch(dashboardTransactionsProvider);
    final balance = ref.watch(balanceProvider);
    final cats = ref.watch(categoryMapProvider);
    final budgets = ref.watch(budgetProgressProvider);
    final user = ref.watch(authStateProvider).valueOrNull;

    final allTxns = txAsync.valueOrNull;
    final monthRange = DateRange.month(month);
    final monthSummary = allTxns == null
        ? const PeriodSummary(0, 0)
        : summarize(allTxns.where((t) => monthRange.contains(t.date)).toList());

    final profileAsync = ref.watch(userProfileProvider);
    final profile = profileAsync.valueOrNull;
    final int initialBalance =
        (profile?.initialBalance ?? 0).toInt() +
        ref.watch(walletsInitialSumProvider).toInt();
    final wallets = ref.watch(walletMapProvider);
    final rawName = (profile?.name.trim().isNotEmpty ?? false)
        ? profile!.name.trim()
        : (user?.displayName?.trim() ?? '');
    final name = rawName.isNotEmpty
        ? rawName.split(' ').first
        : (profileAsync.isLoading && profile == null ? null : 'Pengguna');

    final totalBalance = balance.isLoading && !balance.hasValue
        ? null
        : (balance.valueOrNull?.total ?? 0) + initialBalance;

    final incomeVal = txAsync.isLoading && !txAsync.hasValue
        ? null
        : monthSummary.income;
    final expenseVal = txAsync.isLoading && !txAsync.hasValue
        ? null
        : monthSummary.expense;
    final budgetList = budgets.valueOrNull ?? const <BudgetProgress>[];
    final monthTxnsAll = allTxns == null
        ? const <MoneyTransaction>[]
        : allTxns.where((t) => monthRange.contains(t.date)).toList();
    final insights = allTxns == null
        ? const <Insight>[]
        : buildInsights(
            all: allTxns,
            month: month,
            cats: cats,
            budgets: budgetList,
          );
    final remainingBudget = budgetList.fold<int>(
      0,
      (sum, b) => sum + (b.remaining > 0 ? b.remaining : 0),
    );

    final hideBalanceForWidget =
        ref.watch(hideBalanceProvider) || ref.watch(appLockEnabledProvider);
    if (balance.hasValue && budgets.hasValue) {
      final signature =
          '${totalBalance ?? 0}|$remainingBudget|$hideBalanceForWidget';
      if (signature != _widgetSignature) {
        _widgetSignature = signature;
        WidgetService.updateWidgetData(
          balance: totalBalance ?? 0,
          remainingBudget: remainingBudget,
          hidden: hideBalanceForWidget,
        );
      }
    }

    final slices = buildSlices(byCategory(monthTxnsAll, EntryType.expense), cats);

    Widget? section(String key) {
      switch (key) {
        case 'insights':
          if (monthTxnsAll.isEmpty) return null;
          return InsightsCarousel(
            insights: insights,
            storyTitle: 'Kilas ${Fmt.monthYear(month)}',
            onOpenStory: () => _openStory(monthTxnsAll, allTxns ?? const []),
            yearTitle: 'Kilas Tahun ${month.year}',
            onOpenYearStory: () => _openYearStory(month.year),
            onShareInsight: (i) => _shareInsight(i, month),
          );
        case 'wallets':
          return const _WalletStrip();
        case 'challenge':
          return const ChallengeCard();
        case 'budgets':
          if (budgetList.isEmpty) return null;
          return _SectionCard(
            title: 'Anggaran bulan ini',
            actionLabel: 'Lihat',
            onAction: () => context.go(AppRoutes.budgets),
            child: Column(
              children: [
                for (final p in budgetList.take(3)) _BudgetRow(progress: p),
              ],
            ),
          );
        case 'recent':
          return AsyncView<List<MoneyTransaction>>(
            value: txAsync,
            loading: const SkeletonList(padding: EdgeInsets.zero, count: 3),
            onRetry: () => ref.invalidate(transactionsByRangeProvider),
            data: (_) {
              final recent = monthTxnsAll.take(5).toList();
              return _SectionCard(
                title: 'Transaksi terbaru',
                actionLabel: 'Semua',
                onAction: () => context.go(AppRoutes.transactions),
                child: recent.isEmpty
                    ? const _Hint('Belum ada transaksi bulan ini.')
                    : Column(
                        children: [
                          for (final t in recent)
                            Padding(
                              padding: const EdgeInsets.only(bottom: Gap.xs),
                              child: TransactionTile(
                                transaction: t,
                                categories: cats,
                                wallets: wallets,
                                showDate: true,
                                onTap: () => context.push(
                                  AppRoutes.transactionForm,
                                  extra: t,
                                ),
                              ),
                            ),
                        ],
                      ),
              );
            },
          );
        case 'categories':
          if (allTxns == null) return null;
          return _SectionCard(
            title: 'Pengeluaran per kategori',
            child: slices.isEmpty
                ? const _Hint('Belum ada pengeluaran bulan ini.')
                : CategoryDonut(slices: slices, centerLabel: 'Total'),
          );
        case 'trend':
          if (allTxns == null) return null;
          return _SectionCard(
            title: 'Tren 6 bulan',
            child: MonthBarChart(
              data: byMonth(
                allTxns,
                DateTime(month.year, month.month - 5),
                6,
              ),
            ),
          );
      }
      return null;
    }

    return PopScope(
      canPop: !_dialOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeDial();
      },
      child: Scaffold(
        floatingActionButton: SpeedDialFab(
          open: _dialOpen,
          extended: _dialOpen,
          onToggle: () => setState(() => _dialOpen = !_dialOpen),
          actions: [
            SpeedDialAction(
              icon: Icons.arrow_downward_rounded,
              label: 'Pemasukan',
              color: context.finance.income,
              onTap: () => _addTransaction(EntryType.income),
            ),
            SpeedDialAction(
              icon: Icons.arrow_upward_rounded,
              label: 'Pengeluaran',
              color: context.finance.expense,
              onTap: () => _addTransaction(EntryType.expense),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Stack(
            children: [
              RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(txTotalsByWalletProvider);
                  await ref.read(txTotalsByWalletProvider.future);
                },
                child: NotificationListener<ScrollNotification>(
                  onNotification: _onScroll,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 120),
                    children: [
                      _HeroPanel(
                        name: name,
                        onAvatarTap: () => context.push(AppRoutes.settings),
                        total: totalBalance,
                        sparkline: allTxns == null
                            ? const <double>[]
                            : _sparkline(allTxns),
                        error: balance.hasError
                            ? errorText(balance.error!)
                            : null,
                      ),
                      const SizedBox(height: 46),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Gap.page,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SyncStatusBanner(),
                            const TemplateStrip(),
                            const RoutineSuggestionCard(),
                            const SizedBox(height: Gap.md),
                            _BentoGrid(
                              income: incomeVal,
                              expense: expenseVal,
                              budgetSpent: budgetList.fold(
                                0,
                                (s, p) => s + p.spent,
                              ),
                              budgetTotal: budgetList.fold(
                                0,
                                (s, p) => s + p.budget.amount,
                              ),
                              onBudget: () => context.go(AppRoutes.budgets),
                            ),
                            const SizedBox(height: Gap.lg),
                            for (final key
                                in ref.watch(homeLayoutProvider).visible)
                              if (section(key) case final w?) ...[
                                w,
                                const SizedBox(height: Gap.lg),
                              ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _CompactBar(
                  visible: _compact,
                  name: name,
                  total: balance.valueOrNull == null ? null : totalBalance,
                  onAvatarTap: () => context.push(AppRoutes.settings),
                ),
              ),
              Positioned.fill(
                child: _Scrim(visible: _dialOpen, onTap: _closeDial),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Scrim extends StatelessWidget {
  const _Scrim({required this.visible, required this.onTap});

  final bool visible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IgnorePointer(
      ignoring: !visible,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: visible ? 1 : 0),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOutCubic,
        builder: (context, t, _) => t == 0
            ? const SizedBox.shrink()
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 5 * t, sigmaY: 5 * t),
                    child: ColoredBox(
                      color: cs.scrim.withValues(alpha: 0.35 * t),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _CompactBar extends ConsumerWidget {
  const _CompactBar({
    required this.visible,
    required this.name,
    required this.total,
    required this.onAvatarTap,
  });

  final bool visible;
  final String? name;
  final int? total;
  final VoidCallback onAvatarTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final hidden = ref.watch(hideBalanceProvider);

    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        offset: visible ? Offset.zero : const Offset(0, -1),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: visible ? 1 : 0,
          child: Material(
            color: cs.surface,
            elevation: 2,
            shadowColor: Colors.black.withValues(alpha: 0.25),
            surfaceTintColor: Colors.transparent,
            child: SafeArea(
              bottom: false,
              child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Gap.page,
                vertical: Gap.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total saldo',
                          style: tt.labelSmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        if (total == null)
                          const SkeletonBox(width: 120, height: 20, radius: 6)
                        else
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: AnimatedAmount(
                              value: total!,
                              style: tt.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: hidden ? 'Tampilkan saldo' : 'Sembunyikan saldo',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      ref.read(hideBalanceProvider.notifier).toggle();
                    },
                    icon: Icon(
                      hidden
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_rounded,
                      size: 20,
                    ),
                  ),
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onAvatarTap,
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: cs.primaryContainer,
                      child: name == null || name!.isEmpty
                          ? Icon(Icons.person_rounded, size: 16, color: cs.onPrimaryContainer)
                          : Text(
                              name!.characters.first.toUpperCase(),
                              style: tt.labelLarge?.copyWith(
                                color: cs.onPrimaryContainer,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WalletStrip extends ConsumerWidget {
  const _WalletStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final fin = context.finance;
    final wallets = ref.watch(walletsProvider).valueOrNull ?? const <Wallet>[];
    final totals =
        ref.watch(walletTotalsProvider).valueOrNull ??
        const <String, Balance>{};

    Widget addCard() => InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => context.go(AppRoutes.wallets),
      child: Container(
        width: 150,
        padding: const EdgeInsets.all(Gap.sm),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_rounded, color: cs.primary),
            const SizedBox(height: 4),
            SwapText(
              'Tambah dompet',
              style: tt.labelMedium?.copyWith(
                color: cs.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );

    Widget walletCard(Wallet w) {
      final bal = w.initialBalance + (totals[w.id]?.total ?? 0);
      return InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.go(AppRoutes.wallets),
        child: Container(
          width: 168,
          padding: const EdgeInsets.all(Gap.sm),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: [
                w.color.withValues(alpha: 0.22),
                w.color.withValues(alpha: 0.08),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: w.color.withValues(alpha: 0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  CategoryAvatar(icon: w.icon, color: w.color, size: 32),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      w.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tt.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: AnimatedAmount(
                  value: bal,
                  style: tt.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: bal < 0 ? fin.expense : cs.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Dompet',
          actionLabel: 'Kelola',
          onAction: () => context.go(AppRoutes.wallets),
        ),
        const SizedBox(height: Gap.xs),
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: wallets.isEmpty ? 1 : wallets.length,
            separatorBuilder: (_, __) => const SizedBox(width: Gap.sm),
            itemBuilder: (_, i) =>
                i < wallets.length ? walletCard(wallets[i]) : addCard(),
          ),
        ),
      ],
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        colors: [
          Colors.white.withValues(alpha: alpha),
          Colors.white.withValues(alpha: 0),
        ],
      ),
    ),
  );
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.values);

  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    final minV = values.reduce(math.min);
    final maxV = values.reduce(math.max);
    final range = (maxV - minV) == 0 ? 1.0 : (maxV - minV);
    final dx = size.width / (values.length - 1);

    Offset pt(int i) => Offset(
      dx * i,
      size.height - ((values[i] - minV) / range) * (size.height - 6) - 3,
    );

    final line = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < values.length; i++) {
      final p0 = pt(i - 1);
      final p1 = pt(i);
      final mid = (p0.dx + p1.dx) / 2;
      line.cubicTo(mid, p0.dy, mid, p1.dy, p1.dx, p1.dy);
    }

    final fill = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.22),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      pt(values.length - 1),
      3.5,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_SparklinePainter old) => old.values != values;
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final Widget child;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: title,
              actionLabel: actionLabel,
              onAction: onAction,
            ),
            const SizedBox(height: Gap.sm),
            child,
          ],
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: cs.onSurfaceVariant),
      ),
    );
  }
}

class _BudgetRow extends ConsumerWidget {
  const _BudgetRow({required this.progress});

  final BudgetProgress progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final cats = ref.watch(categoryMapProvider);
    final look = resolveCategory(cats, progress.budget.categoryId);
    final color = budgetColor(context, progress.status);

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.sm),
      child: Column(
        children: [
          Row(
            children: [
              CategoryAvatar(icon: look.icon, color: look.color, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  look.name,
                  style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                Fmt.percent(progress.ratio),
                style: tt.labelLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(
                begin: 0,
                end: progress.ratio.clamp(0.0, 1.0).toDouble(),
              ),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => LinearProgressIndicator(
                value: v,
                minHeight: 8,
                color: color,
                backgroundColor: cs.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroPanel extends ConsumerWidget {
  const _HeroPanel({
    required this.name,
    required this.onAvatarTap,
    required this.total,
    required this.sparkline,
    required this.error,
  });

  final String? name;
  final VoidCallback onAvatarTap;
  final int? total;
  final List<double> sparkline;
  final String? error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final hidden = ref.watch(hideBalanceProvider);
    final month = ref.watch(selectedMonthProvider);
    final notifier = ref.read(selectedMonthProvider.notifier);
    final dark = cs.brightness == Brightness.dark;
    final top = MediaQuery.paddingOf(context).top;
    const white = Colors.white;

    Widget roundButton(IconData icon, String tip, VoidCallback onTap) {
      return Tooltip(
        message: tip,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: white.withValues(alpha: 0.16),
            ),
            child: Icon(icon, size: 20, color: white),
          ),
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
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
          ),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned.fill(child: CustomPaint(painter: _GridPainter())),
              Positioned(
                top: -110,
                right: -80,
                child: _Glow(size: 260, alpha: 0.14),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(Gap.page, top + 14, Gap.page, 74),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        InkWell(
                          customBorder: const CircleBorder(),
                          onTap: onAvatarTap,
                          child: CircleAvatar(
                            radius: 20,
                            backgroundColor: white.withValues(alpha: 0.22),
                            child: name == null || name!.isEmpty
                                ? const Icon(Icons.person_rounded, color: white)
                                : Text(
                                    name!.characters.first.toUpperCase(),
                                    style: tt.titleMedium?.copyWith(
                                      color: white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                Fmt.dateLong(DateTime.now()),
                                style: tt.labelSmall?.copyWith(
                                  color: white.withValues(alpha: 0.75),
                                ),
                              ),
                              Text(
                                name == null ? 'Halo' : 'Halo, $name',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tt.titleMedium?.copyWith(
                                  color: white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        roundButton(
                          hidden
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          hidden ? 'Tampilkan saldo' : 'Sembunyikan saldo',
                          () => ref.read(hideBalanceProvider.notifier).toggle(),
                        ),
                        const SizedBox(width: 8),
                        roundButton(
                          Icons.settings_rounded,
                          'Pengaturan',
                          () => context.push(AppRoutes.settings),
                        ),
                      ],
                    ),
                    const SizedBox(height: 26),
                    Row(
                      children: [
                        Container(
                          width: 3,
                          height: 14,
                          color: white.withValues(alpha: 0.7),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'TOTAL SALDO',
                          style: tt.labelSmall?.copyWith(
                            color: white.withValues(alpha: 0.8),
                            letterSpacing: 2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        InkWell(
                          onTap: notifier.reset,
                          child: Row(
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  HapticFeedback.selectionClick();
                                  notifier.shift(-1);
                                },
                                icon: const Icon(
                                  Icons.chevron_left_rounded,
                                  color: white,
                                  size: 20,
                                ),
                              ),
                              Text(
                                Fmt.monthYear(month),
                                style: tt.labelLarge?.copyWith(
                                  color: white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  HapticFeedback.selectionClick();
                                  notifier.shift(1);
                                },
                                icon: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: white,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (total == null)
                      SkeletonBox(
                        width: 220,
                        height: 48,
                        radius: 0,
                        color: white.withValues(alpha: 0.22),
                      )
                    else
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: AnimatedAmount(
                          value: total!,
                          style: tt.displayMedium?.copyWith(
                            color: white,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.5,
                            height: 1.05,
                          ),
                        ),
                      ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Saldo gagal dimuat: $error',
                          style: tt.labelSmall?.copyWith(
                            color: white.withValues(alpha: 0.9),
                          ),
                        ),
                      ),
                    if (sparkline.length >= 2) ...[
                      const SizedBox(height: 18),
                      SizedBox(
                        height: 44,
                        child: CustomPaint(
                          painter: _SparklinePainter(sparkline),
                          size: Size.infinite,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Pergerakan 7 hari terakhir',
                        style: tt.labelSmall?.copyWith(
                          color: white.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: Gap.page,
          right: Gap.page,
          bottom: -34,
          child: const _ActionDock(),
        ),
      ],
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 32) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += 32) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ActionDock extends StatelessWidget {
  const _ActionDock();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fin = context.finance;
    final card = Theme.of(context).cardTheme.color ?? cs.surface;

    Widget item(IconData icon, String label, Color color, VoidCallback onTap) {
      return Expanded(
        child: Pressable(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 26),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: cs.primary.withValues(alpha: 0.25),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: [
          item(
            Icons.south_west_rounded,
            'Masuk',
            fin.income,
            () => context.push('${AppRoutes.transactionForm}?type=income'),
          ),
          item(
            Icons.north_east_rounded,
            'Keluar',
            fin.expense,
            () => context.push('${AppRoutes.transactionForm}?type=expense'),
          ),
          item(
            Icons.swap_horiz_rounded,
            'Transfer',
            cs.primary,
            () => showTransferSheet(context),
          ),
          item(
            Icons.handshake_rounded,
            'Utang',
            cs.tertiary,
            () => context.push(AppRoutes.debts),
          ),
        ],
      ),
    );
  }
}

class _BentoGrid extends StatelessWidget {
  const _BentoGrid({
    required this.income,
    required this.expense,
    required this.budgetSpent,
    required this.budgetTotal,
    required this.onBudget,
  });

  final int? income;
  final int? expense;
  final int budgetSpent;
  final int budgetTotal;
  final VoidCallback onBudget;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final fin = context.finance;
    final inc = income ?? 0;
    final exp = expense ?? 0;
    final rate = inc <= 0 ? 0.0 : ((inc - exp) / inc).clamp(-1.0, 1.0);
    final used = budgetTotal <= 0
        ? 0.0
        : (budgetSpent / budgetTotal).clamp(0.0, 1.0).toDouble();

    Widget amountTile(String label, IconData icon, Color color, int? value) {
      return Expanded(
        child: AppCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(height: 14),
                Text(
                  label,
                  style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                if (value == null)
                  const SkeletonBox(width: 80, height: 18, radius: 6)
                else
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: AnimatedAmount(
                      value: value,
                      style: tt.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              amountTile(
                'Pemasukan',
                Icons.south_west_rounded,
                fin.income,
                income,
              ),
              const SizedBox(width: 12),
              amountTile(
                'Pengeluaran',
                Icons.north_east_rounded,
                fin.expense,
                expense,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 6,
                child: Pressable(
                  onTap: onBudget,
                  scale: 0.97,
                  child: AppCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 56,
                            height: 56,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CircularProgressIndicator(
                                  value: budgetTotal <= 0 ? 0 : used,
                                  strokeWidth: 7,
                                  strokeCap: StrokeCap.round,
                                  backgroundColor: cs.outlineVariant.withValues(
                                    alpha: 0.4,
                                  ),
                                ),
                                Center(
                                  child: Text(
                                    budgetTotal <= 0
                                        ? '-'
                                        : '${(used * 100).round()}%',
                                    style: tt.labelMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Anggaran',
                                  style: tt.labelMedium?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  budgetTotal <= 0
                                      ? 'Belum diatur'
                                      : 'Sisa ${Fmt.rupiahCompact(budgetTotal - budgetSpent)}',
                                  maxLines: 2,
                                  style: tt.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 4,
                child: AppCard(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Rasio tabung',
                          style: tt.labelMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          inc <= 0 ? '-' : '${(rate * 100).round()}%',
                          style: tt.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: rate >= 0 ? fin.income : fin.expense,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

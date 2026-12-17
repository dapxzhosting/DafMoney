import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/entry_type.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../categories/presentation/category_style.dart';
import '../categories/presentation/providers/category_providers.dart';
import '../debts/domain/debt.dart';
import '../debts/presentation/debt_providers.dart';
import '../recurring/domain/recurring_entry.dart';
import '../recurring/presentation/recurring_providers.dart';
import '../../core/widgets/app_card.dart';

class BillEvent {
  const BillEvent(this.date, this.title, this.amount, this.income, this.debt);

  final DateTime date;
  final String title;
  final int amount;
  final bool income;
  final bool debt;
}

List<BillEvent> billEventsForMonth({
  required DateTime month,
  required List<RecurringEntry> recurring,
  required List<Debt> debts,
  required String Function(String categoryId) categoryName,
}) {
  final start = DateTime(month.year, month.month);
  final end = DateTime(month.year, month.month + 1);
  final out = <BillEvent>[];
  for (final r in recurring) {
    if (!r.active) continue;
    var d = DateTime(r.nextDate.year, r.nextDate.month, r.nextDate.day);
    var guard = 0;
    while (d.isBefore(end) && guard++ < 70) {
      if (!d.isBefore(start)) {
        out.add(
          BillEvent(
            d,
            r.note.isEmpty ? categoryName(r.categoryId) : r.note,
            r.amount,
            r.type == EntryType.income,
            false,
          ),
        );
      }
      d = nextOccurrence(d, r.frequency, r.anchorDay);
    }
  }
  for (final debt in debts) {
    final due = debt.dueDate;
    if (due == null || debt.settled) continue;
    final day = DateTime(due.year, due.month, due.day);
    if (day.isBefore(start) || !day.isBefore(end)) continue;
    final inst = debt.installment;
    final amount = inst == null
        ? debt.remaining
        : (inst.monthly < debt.remaining ? inst.monthly : debt.remaining);
    out.add(
      BillEvent(
        day,
        inst == null ? debt.person : 'Cicilan ${debt.person}',
        amount,
        debt.kind != DebtKind.owe,
        true,
      ),
    );
  }
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}

class BillsCalendarPage extends ConsumerStatefulWidget {
  const BillsCalendarPage({super.key});

  @override
  ConsumerState<BillsCalendarPage> createState() => _BillsCalendarPageState();
}

class _BillsCalendarPageState extends ConsumerState<BillsCalendarPage> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _selected = _today();

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  void _shift(int delta) => setState(() {
    _month = DateTime(_month.year, _month.month + delta);
    _selected = null;
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final fin = context.finance;
    final cats = ref.watch(categoryMapProvider);
    final recurring = ref.watch(recurringListProvider).valueOrNull ?? const [];
    final debts = ref.watch(debtsProvider).valueOrNull ?? const [];
    final events = billEventsForMonth(
      month: _month,
      recurring: recurring,
      debts: debts,
      categoryName: (id) => resolveCategory(cats, id).name,
    );
    final out = events.where((e) => !e.income).fold(0, (s, e) => s + e.amount);
    final inc = events.where((e) => e.income).fold(0, (s, e) => s + e.amount);
    final first = _month;
    final offset = (first.weekday + 6) % 7;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final cells = ((offset + days) / 7).ceil() * 7;
    final today = _today();
    final shown = _selected == null
        ? events
        : [
            for (final e in events)
              if (e.date == _selected) e,
          ];

    Widget cell(int index) {
      final day = index - offset + 1;
      if (day < 1 || day > days) return const SizedBox.shrink();
      final date = DateTime(_month.year, _month.month, day);
      final dayEvents = [
        for (final e in events)
          if (e.date == date) e,
      ];
      final selected = _selected == date;
      final isToday = date == today;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selected = selected ? null : date),
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: selected ? cs.primaryContainer : null,
            borderRadius: BorderRadius.circular(12),
            border: isToday ? Border.all(color: cs.primary, width: 1.5) : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '$day',
                style: tt.labelLarge?.copyWith(
                  fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                height: 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final e in dayEvents.take(3))
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: e.income ? fin.income : fin.expense,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Kalender tagihan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => _shift(-1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    Fmt.monthYear(_month),
                    style: tt.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: () => _shift(1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  label: 'Perlu disiapkan',
                  value: out,
                  color: fin.expense,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Stat(
                  label: 'Akan masuk',
                  value: inc,
                  color: fin.income,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AppCard(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  Row(
                    children: [
                      for (final d in const [
                        'Sen',
                        'Sel',
                        'Rab',
                        'Kam',
                        'Jum',
                        'Sab',
                        'Min',
                      ])
                        Expanded(
                          child: Center(
                            child: Text(
                              d,
                              style: tt.labelSmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  for (var r = 0; r < cells ~/ 7; r++)
                    SizedBox(
                      height: 50,
                      child: Row(
                        children: [
                          for (var c = 0; c < 7; c++)
                            Expanded(child: cell(r * 7 + c)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _selected == null
                ? 'Semua jadwal bulan ini'
                : Fmt.dayHeader(_selected!),
            style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'Tidak ada tagihan atau pemasukan terjadwal.',
                  style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ),
          for (final e in shown)
            AppCard(
              child: ListTile(
                leading: Icon(
                  e.debt ? Icons.handshake_rounded : Icons.event_repeat_rounded,
                  color: e.income ? fin.income : fin.expense,
                ),
                title: Text(
                  e.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(Fmt.dateShort(e.date)),
                trailing: Text(
                  '${e.income ? '+' : '-'}${Fmt.rupiah(e.amount)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: e.income ? fin.income : fin.expense,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Text(
            Fmt.rupiah(value),
            style: tt.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

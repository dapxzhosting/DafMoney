import 'package:daf_money/core/models/entry_type.dart';
import 'package:daf_money/features/bills/bills_calendar_page.dart';
import 'package:daf_money/features/recurring/domain/recurring_entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('jadwal berulang masuk ke bulan yang dilihat', () {
    final entry = RecurringEntry(
      id: 'r',
      type: EntryType.expense,
      amount: 55000,
      categoryId: 'hiburan',
      note: 'Spotify',
      frequency: Frequency.monthly,
      startDate: DateTime(2026, 10, 5),
      nextDate: DateTime(2026, 12, 5),
      anchorDay: 5,
      active: true,
    );
    final dec = billEventsForMonth(
      month: DateTime(2026, 12),
      recurring: [entry],
      debts: const [],
      categoryName: (_) => 'Hiburan',
    );
    final feb = billEventsForMonth(
      month: DateTime(2027, 2),
      recurring: [entry],
      debts: const [],
      categoryName: (_) => 'Hiburan',
    );
    expect(dec.single.date, DateTime(2026, 12, 5));
    expect(feb.single.date, DateTime(2027, 2, 5));
  });
}

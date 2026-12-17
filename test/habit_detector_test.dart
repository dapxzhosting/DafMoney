import 'package:daf_money/core/models/entry_type.dart';
import 'package:daf_money/features/recurring/domain/recurring_entry.dart';
import 'package:daf_money/features/smart/domain/habit_detector.dart';
import 'package:daf_money/features/transactions/domain/money_transaction.dart';
import 'package:flutter_test/flutter_test.dart';

MoneyTransaction _tx(DateTime date) => MoneyTransaction(
  id: date.toIso8601String(),
  type: EntryType.expense,
  amount: 55000,
  categoryId: 'hiburan',
  note: 'Spotify',
  date: date,
  createdAt: date,
);

void main() {
  test('mendeteksi transaksi bulanan', () {
    final result = detectRoutines(
      history: [for (var m = 9; m <= 11; m++) _tx(DateTime(2026, m, 5))],
      existing: const [],
      dismissed: const {},
      today: DateTime(2026, 11, 20),
    );
    expect(result.single.frequency, Frequency.monthly);
    expect(result.single.nextDate, DateTime(2026, 12, 5));
  });

  test('tidak mengingatkan bila hari ini sudah dicatat', () {
    final history = [for (var d = 1; d <= 30; d++) _tx(DateTime(2026, 11, d))];
    expect(detectMissed(history: history, day: DateTime(2026, 11, 30)), isNull);
    expect(
      detectMissed(history: history, day: DateTime(2026, 12, 1)),
      isNotNull,
    );
  });
}

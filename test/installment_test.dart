import 'package:daf_money/features/debts/domain/debt.dart';
import 'package:flutter_test/flutter_test.dart';

Debt _debt(String note, int amount, int paid) => Debt(
  id: 'd',
  person: 'Paylater',
  kind: DebtKind.owe,
  amount: amount,
  paid: paid,
  note: note,
  date: DateTime(2026, 12, 25),
  dueDate: DateTime(2026, 12, 25),
);

void main() {
  test('catatan cicilan terbaca dan bisa disusun ulang', () {
    const inst = Installment(12, 500000, '');
    final note = inst.compose('HP baru');
    final parsed = Installment.parse(note)!;
    expect(parsed.tenor, 12);
    expect(parsed.monthly, 500000);
    expect(parsed.extra, 'HP baru');
  });

  test('catatan biasa bukan cicilan', () {
    expect(Installment.parse('Pinjam untuk servis'), isNull);
  });

  test('progres dan beban bulanan', () {
    final d = _debt('Cicilan 12x 500000/bln', 6000000, 1500000);
    expect(d.paidInstallments, 3);
    expect(installmentsDue([d]), 500000);
    final last = _debt('Cicilan 12x 500000/bln', 6000000, 5800000);
    expect(installmentsDue([last]), 200000);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:arthiq/models/models.dart';
import 'package:arthiq/services/csv_import.dart';
import 'package:arthiq/state/app_state.dart';
import 'package:arthiq/utils/format.dart';

void main() {
  test('last working day skips weekends', () {
    expect(AppState.lastWorkingDay(DateTime(2026, 12, 10)), DateTime(2026, 12, 31)); // Thu
    expect(AppState.lastWorkingDay(DateTime(2026, 11, 3)), DateTime(2026, 11, 30)); // Mon
    expect(AppState.lastWorkingDay(DateTime(2027, 1, 5)), DateTime(2027, 1, 29)); // Sun 31 -> Fri
    expect(AppState.lastWorkingDay(DateTime(2026, 2, 1)), DateTime(2026, 2, 27)); // Sat 28 -> Fri
  });

  test('zero never shows as a negative amount', () {
    expect(Fmt.money(-0.001, '₹'), '₹0');
    expect(Fmt.money(0, '₹'), '₹0');
    expect(Fmt.money(-250, '₹'), '-₹250');
  });

  test('csv import keeps signed balance adjustments', () {
    const csv = 'Date,Type,Amount,Account,To Account,Category,Note\n'
        '2026-12-05 09:00,adjust,-125.5,"HDFC","","","Balance adjustment"\n'
        '2026-12-06 09:00,expense,-40,"HDFC","","Food",""\n';
    final rows = CsvImport.parse(csv);
    expect(rows.length, 2);
    expect(rows[0].type, TxType.adjust);
    expect(rows[0].amount, -125.5);
    expect(rows[1].type, TxType.expense);
    expect(rows[1].amount, 40); // spending is stored as a positive amount
  });
}

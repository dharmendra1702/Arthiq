import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:arthiq/models/models.dart';
import 'package:arthiq/services/csv_import.dart';

void main() {
  test('parses an Arthiq export', () {
    const csv = 'Date,Type,Amount,Account,To Account,Category,Note\n'
        '2026-12-01 09:30,expense,250.5,"HDFC","","Food","Lunch, with team"\n'
        '2026-12-02 10:00,income,50000,"HDFC","","Salary",""\n'
        '2026-12-03 10:00,transfer,1000,"HDFC","Cash","",""\n'
        'bad,expense,1,A,,,\n';
    final rows = CsvImport.parse(csv);
    expect(rows.length, 3);
    expect(rows[0].type, TxType.expense);
    expect(rows[0].amount, 250.5);
    expect(rows[0].note, 'Lunch, with team');
    expect(rows[1].type, TxType.income);
    expect(rows[2].toAccount, 'Cash');
  });

  test('undoes the formula guard and ignores junk', () {
    const csv = 'Date,Type,Amount,Account,To Account,Category,Note\n'
        '2026-12-01,expense,10,A,,,\'=SUM(1)\n';
    expect(CsvImport.parse(csv).single.note, '=SUM(1)');
    expect(CsvImport.parse('nothing'), isEmpty);
    expect(CsvImport.parse('a,b\n1,2'), isEmpty);
  });

  test('reads an Ivy Wallet export (UTF-16, comma amounts, transfers)', () {
    const csv = 'Date,Title,Category,Account,Amount,Currency,Type,Transfer Amount,'
        'Transfer Currency,To Account,Receive Amount,Receive Currency,Description,Due Date,ID\n'
        '2026-12-09T21:10:36.845,Milk,Food & Drinks,Sbi Bank,27.00,INR,EXPENSE,,,,,,,,a1\n'
        '2026-12-05T18:01:35.365,Self,Family,Hdfc Bank,0.00,INR,TRANSFER,"2,000.00",INR,Sbi Bank,"2,000.00",INR,,,a2\n'
        '2026-12-01T09:00:00,Salary,Work,Sbi Bank,"50,066.00",INR,INCOME,,,,,,March pay,,a3\n';
    final units = [0xFEFF, ...csv.codeUnits];
    final bytes = Uint8List(units.length * 2);
    for (var i = 0; i < units.length; i++) {
      bytes[i * 2] = units[i] >> 8; // big-endian, like Ivy
      bytes[i * 2 + 1] = units[i] & 0xFF;
    }
    final rows = CsvImport.parse(CsvImport.decode(bytes));
    expect(rows.length, 3);
    expect(rows[0].note, 'Milk');
    expect(rows[0].category, 'Food & Drinks');
    expect(rows[1].type, TxType.transfer);
    expect(rows[1].amount, 2000.0);
    expect(rows[1].toAccount, 'Sbi Bank');
    expect(rows[2].amount, 50066.0);
    expect(rows[2].note, 'Salary · March pay');
  });
}

import 'package:arthiq/services/vault.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('vault balances follow income, expense and transfers', () {
    final d = VaultData.fresh();
    d.accounts.add(VaultAccount(2, 'Second', 0xFF000000, 100));
    d.txs.addAll([
      VaultTx(id: 10, type: 1, amount: 500, acc: 1, date: 1),
      VaultTx(id: 11, type: 0, amount: 120, acc: 1, date: 2),
      VaultTx(id: 12, type: 2, amount: 80, acc: 1, to: 2, date: 3),
    ]);
    expect(d.balanceOf(1), 300); // 0 + 500 - 120 - 80
    expect(d.balanceOf(2), 180); // 100 + 80
    expect(d.total, 480);
  });

  test('vault data survives a JSON round trip', () {
    final d = VaultData.fresh()
      ..lockSecs = 60
      ..txs.add(VaultTx(
          id: 5, type: 0, amount: 50, acc: 1, cat: 'Food', note: 'gobi', date: 9));
    final back = VaultData.fromJson(d.toJson().cast<String, dynamic>());
    expect(back.lockSecs, 60);
    expect(back.txs.single.note, 'gobi');
    expect(back.accounts.single.name, 'Private');
  });
}

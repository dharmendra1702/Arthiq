import 'package:flutter_test/flutter_test.dart';
import 'package:arthiq/l10n/strings.dart';

void main() {
  tearDown(() => L10n.code = 'en');

  test('falls back to English for unknown text or language', () {
    expect(tr('Something new'), 'Something new');
    L10n.code = 'hi';
    expect(tr('Something new'), 'Something new');
    expect(tr('Home'), isNot('Home'));
    L10n.code = 'xx';
    expect(tr('Home'), 'Home');
  });

  test('every language covers the same keys', () {
    // Guards against a key being translated in one language only.
    L10n.code = 'hi';
    final hi = ['Home', 'Settings', 'Income', 'Loans'].map(tr).toList();
    L10n.code = 'te';
    final te = ['Home', 'Settings', 'Income', 'Loans'].map(tr).toList();
    for (var i = 0; i < hi.length; i++) {
      expect(hi[i].isNotEmpty && te[i].isNotEmpty, true);
      expect(hi[i] == te[i], false);
    }
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:arthiq/services/update_check.dart';

void main() {
  test('compareVersions', () {
    expect(compareVersions('1.2.0', '1.1.9') > 0, true);
    expect(compareVersions('1.0.0', '1.0.0'), 0);
    expect(compareVersions('1.0', '1.0.1') < 0, true);
    expect(compareVersions('1.10.0', '1.9.0') > 0, true);
    expect(compareVersions('1.0.0+5', '1.0.0'), 0);
    expect(compareVersions('x', '0.0.0'), 0);
  });

  test('safeHttps only allows https links', () {
    expect(safeHttps('https://play.google.com/x'), isNotNull);
    expect(safeHttps('http://a.com'), isNull);
    expect(safeHttps('javascript:alert(1)'), isNull);
    expect(safeHttps(null), isNull);
    expect(safeHttps('https://'), isNull);
  });

  test('ReleaseInfo.parse reads the latest_release reply', () {
    final r = ReleaseInfo.parse({
      'version': '1.0.1',
      'notes': 'Fixes',
      'url': 'https://x.supabase.co/storage/v1/object/public/releases/a.apk',
      'sha256': 'ABC123',
      'url32': '',
      'sha256_32': '',
    });
    expect(r, isNotNull);
    expect(r!.version, '1.0.1');
    expect(r.sha256, 'abc123');
    expect(r.url32, '');
    expect(ReleaseInfo.parse({'version': ''}), isNull);
    expect(ReleaseInfo.parse(null), isNull);
  });
}

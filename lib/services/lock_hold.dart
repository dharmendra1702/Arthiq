/// Wraps system screens Arthiq opens itself (share sheet, file picker, permission
/// prompt, browser) so leaving the app for them does not trigger the app lock.
class LockHold {
  static int _n = 0;
  static bool get active => _n > 0;

  static Future<T> run<T>(Future<T> Function() job) async {
    _n++;
    try {
      return await job();
    } finally {
      // The "app resumed" event can arrive just after the job finishes.
      Future<void>.delayed(const Duration(milliseconds: 900), () => _n--);
    }
  }
}

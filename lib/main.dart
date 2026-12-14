import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'screens/onboarding_screen.dart';
import 'screens/shell.dart';
import 'services/app_lock.dart';
import 'services/lock_hold.dart';
import 'services/screen_secure.dart';
import 'services/auto_backup.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'widgets/common.dart';
import 'widgets/tx.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState()..init(),
      child: const ArthiqApp(),
    ),
  );
}

class ArthiqApp extends StatefulWidget {
  const ArthiqApp({super.key});

  @override
  State<ArthiqApp> createState() => _ArthiqAppState();
}

class _ArthiqAppState extends State<ArthiqApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Pick up new bank alerts every time the app comes back to the front.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final s = context.read<AppState>();
    if (s.ready) {
      unawaited(s.scanSms());
      unawaited(AutoBackup.run(s));
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = context.select<AppState, ThemeMode>((s) => s.themeMode);
    final palette = context.select<AppState, AppPalette>((s) => s.palette);
    final ready = context.select<AppState, bool>((s) => s.ready);
    final onboarded = context.select<AppState, bool>((s) => s.onboarded);
    final lang = context.select<AppState, String>((s) => s.language);
    return MaterialApp(
      title: 'Arthiq',
      locale: Locale(lang),
      supportedLocales: const [Locale('en'), Locale('hi'), Locale('te'), Locale('kn')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(palette),
      darkTheme: AppTheme.dark(palette),
      themeMode: mode,
      themeAnimationDuration: const Duration(milliseconds: 450),
      themeAnimationCurve: Curves.easeOutCubic,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 600),
        child: !ready
            ? const _Splash()
            : (onboarded
                ? const LockGate(child: Shell())
                : const OnboardingScreen()),
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      backgroundColor: t.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/brand/mark.png', width: 150)
                .animate()
                .fadeIn(duration: 700.ms)
                .scaleXY(begin: 0.88, curve: Curves.easeOutCubic),
            const SizedBox(height: 10),
            Text('Arthiq', style: AppText.display(34))
                .animate()
                .fadeIn(delay: 250.ms, duration: 600.ms),
            Text('Make your money meaningful.',
                    style: AppText.hand(22, color: t.muted))
                .animate()
                .fadeIn(delay: 450.ms, duration: 700.ms),
          ],
        ),
      ),
    );
  }
}

/// Covers the app with a lock screen when App lock is on: at launch, and when
/// the app returns after more than 20 seconds in the background.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  bool _locked = false;
  bool _authing = false;
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (context.read<AppState>().appLock) {
      ScreenSecure.set(true);
      _locked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_authing || LockHold.active) return; // system prompts pause the app
    if (state == AppLifecycleState.paused) {
      _leftAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final left = _leftAt;
      _leftAt = null;
      final st = context.read<AppState>();
      if (left != null &&
          st.appLock &&
          DateTime.now().difference(left) >= Duration(seconds: st.lockSecs)) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  Future<void> _unlock() async {
    if (_authing) return;
    _authing = true;
    final ok = await AppLock.authenticate('Unlock Arthiq');
    _authing = false;
    if (ok && mounted) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;
    final t = context.t;
    return Scaffold(
      backgroundColor: t.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GoldText('A', style: AppText.display(72, w: FontWeight.w500)),
            const SizedBox(height: 6),
            Text('Arthiq is locked', style: TextStyle(color: t.muted)),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _unlock,
              icon: const Icon(Icons.lock_open_rounded),
              label: const Text('Unlock'),
            ),
          ],
        ),
      ),
    );
  }
}

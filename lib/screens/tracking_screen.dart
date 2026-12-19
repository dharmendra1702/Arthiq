import 'package:flutter/material.dart' hide Text;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../services/sms_reader.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'pending_screen.dart';
import '../l10n/strings.dart';
import '../widgets/tx.dart';

/// Choose how Arthiq records money: manual only, or SMS + manual.
class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key});

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen>
    with WidgetsBindingObserver {
  bool perm = false;
  bool permanent = false;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshPerm();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPerm();
  }

  Future<void> _refreshPerm() async {
    final granted = await SmsReader.hasPermission();
    final forever = granted ? false : await SmsReader.permanentlyDenied();
    if (mounted) {
      setState(() {
        perm = granted;
        permanent = forever;
      });
    }
  }

  // Prominent disclosure shown before the system permission prompt.
  Future<bool> _disclosure() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: const Text('Read your SMS?'),
        content: const Text(
          'Arthiq reads SMS on this phone to find bank, card and UPI alerts and '
          'turn them into transactions.\n\n'
          '• Messages are analysed on this device only.\n'
          '• Message text is never saved or uploaded - only the amount, '
          'merchant and date are kept.\n'
          '• OTPs, promotions and personal chats are ignored.\n'
          '• You can switch this off any time.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dctx, false),
              child: const Text('Not now')),
          TextButton(
              onPressed: () => Navigator.pop(dctx, true),
              child: Text('Allow', style: TextStyle(color: dctx.t.gold))),
        ],
      ),
    );
    return ok == true;
  }

  Future<int?> _pickLookback() {
    var days = 30;
    return showAuSheet<int>(
      context,
      title: 'Import past messages?',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Arthiq can look back through existing alerts so your history is not empty. They land in a review list first.',
              style: TextStyle(color: ctx.t.muted, height: 1.4),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in const [
                  [0, 'Only new'],
                  [7, 'Last 7 days'],
                  [30, 'Last 30 days'],
                  [90, 'Last 90 days'],
                ])
                  AuChip(
                    label: o[1] as String,
                    selected: days == o[0],
                    onTap: () => setS(() => days = o[0] as int),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            GoldButton(
              label: 'Start tracking',
              icon: Icons.sms_rounded,
              onTap: () => Navigator.pop(ctx, days),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _enableSms() async {
    final s = context.read<AppState>();
    if (!SmsReader.supported) {
      toast(
          context,
          kSmsEnabled
              ? 'SMS tracking works on Android only'
              : 'This build has no SMS access. Install the SMS build to use it.');
      return;
    }
    if (!await SmsReader.hasPermission()) {
      if (!mounted) return;
      if (!await _disclosure()) return;
      final ok = await SmsReader.requestPermission();
      await _refreshPerm();
      if (!ok) {
        if (mounted) await _denied();
        return;
      }
    }
    if (!mounted) return;
    final days = await _pickLookback();
    if (days == null || !mounted) return;
    setState(() => busy = true);
    final n = await s.enableSms(lookbackDays: days);
    if (!mounted) return;
    setState(() => busy = false);
    toast(
        context,
        n == 0
            ? 'SMS tracking is on'
            : (n == 1 ? 'Found 1 transaction to review' : 'Found $n transactions to review'));
  }

  Future<void> _denied() => _troubleshoot();

  /// Shows what is wrong with SMS access on this install, and the exact fix.
  Future<void> _troubleshoot() async {
    final d = await SmsReader.diagnose();
    if (!mounted) return;
    final declared = d?.declared ?? true;
    final granted = d?.granted ?? perm;
    final sdk = d?.sdk ?? 0;
    final String fix;
    if (!kSmsEnabled || !declared) {
      fix = kSmsEnabled
          ? 'This install has no SMS permission. Build Arthiq again without the no-SMS setting, then install it over this one.'
          : 'This build has no SMS access. Install the SMS build to use it.';
    } else if (granted) {
      fix = 'Everything is in place. Go back and tap Scan now.';
    } else if (sdk >= 33) {
      fix =
          'Android 13 and newer blocks SMS for apps installed from a file. Open app settings, tap the three dots at the top right, choose Allow restricted settings, then open Permissions and allow SMS.';
    } else {
      fix = 'Open app settings, choose Permissions and allow SMS.';
    }
    Widget check(bool ok, String label) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
                  size: 20, color: ok ? context.t.gold : Pal.warn),
              const SizedBox(width: 10),
              Expanded(child: Text(label)),
            ],
          ),
        );
    await showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: const Text('SMS tracking checks'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              check(kSmsEnabled, 'This build can read SMS'),
              check(declared, 'SMS permission is in the app'),
              check(granted, 'SMS permission is allowed'),
              const SizedBox(height: 6),
              Text(fix, style: TextStyle(color: context.t.muted, height: 1.45)),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dctx),
              child: const Text('Close')),
          if (kSmsEnabled && declared && !granted)
            TextButton(
              onPressed: () {
                Navigator.pop(dctx);
                SmsReader.openSettings();
              },
              child: Text('Open app settings',
                  style: TextStyle(color: dctx.t.gold)),
            ),
        ],
      ),
    );
    await _refreshPerm();
  }

  Future<void> _scanNow(AppState s) async {
    final n = await s.scanSms();
    if (!mounted) return;
    toast(
        context,
        n == 0
            ? 'Nothing new found'
            : (n == 1 ? 'Found 1 new transaction' : 'Found $n new transactions'));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;

    Widget row(IconData icon, String title, String sub,
            {VoidCallback? onTap, Widget? trailing}) =>
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(
              children: [
                Icon(icon, color: t.gold, size: 22),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 15)),
                      const SizedBox(height: 2),
                      Text(sub,
                          style: TextStyle(color: t.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
          ),
        );

    final lastScan = s.lastScanAt == 0
        ? 'Not scanned yet'
        : 'Last scan ${DateFormat('d MMM, HH:mm', L10n.code).format(DateTime.fromMillisecondsSinceEpoch(s.lastScanAt))} · ${s.lastScanFound} new';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text('Tracking', style: AppText.display(24)),
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 48),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 18),
                child: Text(
                  'How should Arthiq record your money? You can switch any time and your data stays put.',
                  style: TextStyle(color: t.muted, height: 1.45),
                ),
              ),
              _ModeCard(
                selected: s.trackMode == 'manual',
                icon: Icons.edit_note_rounded,
                title: 'Manual only',
                body:
                    'You add every transaction yourself. No permissions needed.',
                onTap: () => s.setTrackMode('manual'),
              ),
              const SizedBox(height: 12),
              _ModeCard(
                selected: s.smsOn,
                icon: Icons.sms_rounded,
                title: 'SMS + manual',
                badge: kSmsEnabled ? 'Android' : 'SMS build',
                body: kSmsEnabled
                    ? 'Arthiq reads bank, card and UPI alerts on this phone and turns them into transactions. You can still add anything by hand.'
                    : 'This build cannot read messages. Install the SMS build of Arthiq to turn this on.',
                onTap: s.smsOn ? null : _enableSms,
              ),
              if (kSmsEnabled && !perm)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _troubleshoot,
                    child: Text('SMS not turning on?',
                        style: TextStyle(color: t.gold)),
                  ),
                ),
              AnimatedSize(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: !s.smsOn
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!perm)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: AuCard(
                                  borderColor:
                                      Pal.warn.withValues(alpha: 0.6),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.warning_amber_rounded,
                                          color: Pal.warn),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                            'SMS permission is off, so tracking is paused.',
                                            style: TextStyle(
                                                color: t.text, height: 1.35)),
                                      ),
                                      TextButton(
                                        onPressed: _troubleshoot,
                                        child: Text('Settings',
                                            style: TextStyle(color: t.gold)),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            AuCard(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 8),
                              child: Column(
                                children: [
                                  SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text('Add automatically',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w600)),
                                    subtitle: Text(
                                      'Skip the review when the account is recognised. Anything uncertain still waits for you.',
                                      style: TextStyle(
                                          color: t.muted,
                                          fontSize: 12.5,
                                          height: 1.35),
                                    ),
                                    value: s.smsAuto,
                                    onChanged: s.setSmsAuto,
                                  ),
                                  Divider(color: t.line, height: 1),
                                  row(
                                    Icons.fact_check_rounded,
                                    'Review detected',
                                    s.pending.isEmpty
                                        ? 'All caught up'
                                        : '${s.pending.length} waiting for you',
                                    onTap: () => Navigator.of(context).push(
                                        MaterialPageRoute(
                                            builder: (_) =>
                                                const PendingScreen())),
                                    trailing: Icon(Icons.chevron_right_rounded,
                                        color: t.muted),
                                  ),
                                  Divider(color: t.line, height: 1),
                                  row(
                                    Icons.refresh_rounded,
                                    'Scan now',
                                    lastScan,
                                    onTap: perm && !s.scanning
                                        ? () => _scanNow(s)
                                        : null,
                                    trailing: s.scanning
                                        ? SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2.2,
                                                color: t.gold))
                                        : null,
                                  ),
                                  Divider(color: t.line, height: 1),
                                  row(
                                    Icons.psychology_alt_rounded,
                                    'Learned merchants',
                                    s.rules.isEmpty
                                        ? 'Arthiq learns from the categories you pick'
                                        : '${s.rules.length} remembered',
                                    trailing: s.rules.isEmpty
                                        ? null
                                        : TextButton(
                                            onPressed: s.resetLearning,
                                            child: Text('Reset',
                                                style: TextStyle(
                                                    color: t.muted)),
                                          ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            AuCard(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.lock_rounded,
                                      color: t.gold, size: 20),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Private by design. Messages are read and parsed on this phone, then discarded. Only the amount, merchant and date are saved. OTPs, promotions and personal chats are ignored, and nothing is uploaded.',
                                      style: TextStyle(
                                          color: t.muted,
                                          fontSize: 12.5,
                                          height: 1.45),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
          if (busy)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.35),
                child: Center(child: CircularProgressIndicator(color: t.gold)),
              ),
            ),
        ],
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
    this.badge,
  });
  final bool selected;
  final IconData icon;
  final String title;
  final String body;
  final String? badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return PressScale(
      onTap: onTap ?? () {},
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: selected ? t.gold.withValues(alpha: 0.08) : t.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
              color: selected ? t.gold : t.line, width: selected ? 1.6 : 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: t.gold.withValues(alpha: selected ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Icon(icon, color: t.gold),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16.5)),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: t.surface2,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(badge!,
                              style: TextStyle(
                                  color: t.muted,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(body,
                      style:
                          TextStyle(color: t.muted, fontSize: 13, height: 1.4)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? t.gold : Colors.transparent,
                border: Border.all(color: selected ? t.gold : t.line, width: 1.6),
              ),
              child: selected
                  ? Icon(Icons.check_rounded, size: 16, color: t.onGold)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

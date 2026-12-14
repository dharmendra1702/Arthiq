import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../config.dart';
import '../services/app_lock.dart';
import '../services/backup.dart';
import '../services/csv_import.dart';
import '../services/lock_hold.dart';
import 'update_dialog.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'drive_backup_screen.dart';
import 'privacy_screen.dart';
import 'tracking_screen.dart';
import '../widgets/tx.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController name =
      TextEditingController(text: context.read<AppState>().userName);
  bool busy = false;
  String version = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => version = info.version);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _open(String url) async {
    try {
      final ok = await LockHold.run(() => launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication));
      if (!ok && mounted) toast(context, 'Could not open the link');
    } catch (_) {
      if (mounted) toast(context, 'Could not open the link');
    }
  }

  /// With App lock on, files that leave the app (or wipe it) need the phone's lock first.
  Future<bool> _unlocked() async {
    final s = context.read<AppState>();
    if (!s.appLock) return true;
    final ok = await AppLock.authenticate('Confirm it is you');
    if (!ok && mounted) toast(context, 'Locked. Could not confirm it is you');
    return ok;
  }

  Future<void> _toggleLock(AppState s, bool on) async {
    if (!on) {
      if (await AppLock.authenticate('Turn off App lock')) await s.setAppLock(false);
      return;
    }
    if (!await AppLock.available()) {
      if (mounted) {
        toast(context, 'Set a screen lock or fingerprint in your phone settings first');
      }
      return;
    }
    if (await AppLock.authenticate('Turn on App lock')) await s.setAppLock(true);
  }

  Future<void> _checkUpdates() => showUpdateDialog(context);

  Future<void> _report() async {
    final v = version.isEmpty ? '' : ' $version';
    final subject = Uri.encodeComponent('$kAppName$v - problem report');
    final body = Uri.encodeComponent(
        'What went wrong?\n\n\n\n---\nApp: $kAppName$v');
    try {
      final ok = await LockHold.run(() => launchUrl(
          Uri.parse('mailto:$kSupportEmail?subject=$subject&body=$body')));
      if (!ok && mounted) toast(context, 'No email app found. Write to $kSupportEmail');
    } catch (_) {
      if (mounted) toast(context, 'No email app found. Write to $kSupportEmail');
    }
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() => busy = true);
    try {
      await job();
    } on BackupException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (e) {
      if (mounted) toast(context, 'Something went wrong: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String?> _askPass({required bool confirm}) {
    final a = TextEditingController();
    final b = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(confirm ? 'Set a passphrase' : 'Enter passphrase'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (confirm)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  'Your backup is encrypted with this. If you lose it, the backup cannot be recovered.',
                  style: TextStyle(color: dctx.t.muted, fontSize: 13),
                ),
              ),
            TextField(
              controller: a,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(hintText: tr('Passphrase')),
            ),
            if (confirm) ...[
              const SizedBox(height: 10),
              TextField(
                controller: b,
                obscureText: true,
                decoration: InputDecoration(hintText: tr('Repeat passphrase')),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dctx),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              if (confirm && a.text.length < 6) {
                toast(dctx, 'Use at least 6 characters');
                return;
              }
              if (confirm && a.text != b.text) {
                toast(dctx, 'Passphrases do not match');
                return;
              }
              Navigator.pop(dctx, a.text);
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(dctx, true),
              child: Text(action, style: const TextStyle(color: Pal.expense))),
        ],
      ),
    );
    return ok == true;
  }

  /// Shares the file, then deletes it so plain-text copies do not linger
  /// in the cache folder.
  Future<void> _share(File f, String subject) async {
    try {
      await LockHold.run(() =>
          Share.shareXFiles([XFile(f.path)], subject: subject));
    } finally {
      try {
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  Future<void> _importCsv() async {
    final s = context.read<AppState>();
    if (!await _unlocked()) return;
    final file = await LockHold.run(() => FilePicker.pickFile());
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > 20 * 1024 * 1024) {
      if (mounted) toast(context, 'That file is too large');
      return;
    }
    await _run(() async {
      final n = await s.importCsv(CsvImport.decode(bytes));
      if (mounted) {
        toast(context,
            n == 0 ? 'Nothing new to import' : 'Imported $n transactions');
      }
    });
  }

  Future<void> _restore() async {
    final s = context.read<AppState>();
    if (!await _unlocked()) return;
    final file = await LockHold.run(() => FilePicker.pickFile());
    if (file == null) return;
    final Uint8List bytes = await file.readAsBytes();

    String? pass;
    if (BackupService.isEncrypted(bytes)) {
      pass = await _askPass(confirm: false);
      if (pass == null) return;
    }
    if (!mounted) return;
    final ok = await _confirm(
      'Replace current data?',
      'Everything in Arthiq will be replaced with the contents of this backup.',
      'Restore',
    );
    if (!ok) return;
    await _run(() async {
      await BackupService.restore(s, bytes, pass);
      if (mounted) toast(context, 'Backup restored');
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    const currencies = ['₹', '\$', '€', '£', '¥', 'AED ', 'S\$', '฿'];

    Widget group(String title, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                child: Text(tr(title).toUpperCase(),
                    style: TextStyle(
                        color: t.muted,
                        fontSize: 11.5,
                        letterSpacing: 1.6,
                        fontWeight: FontWeight.w700)),
              ),
              AuCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: children),
              ),
            ],
          ),
        );

    Widget action(IconData icon, String label, String sub, VoidCallback tap,
            {Color? color, bool external = false}) =>
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: busy ? null : tap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Icon(icon, color: color ?? t.gold, size: 22),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                              color: color)),
                      Text(sub,
                          style: TextStyle(color: t.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
                if (external)
                  Icon(Icons.open_in_new_rounded, color: t.gold, size: 20),
              ],
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text('Settings', style: AppText.display(24)),
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
            children: [
              group('Tracking', [
                action(
                  Icons.sms_rounded,
                  'Transaction tracking',
                  s.trackMode == 'sms'
                      ? (s.pending.isEmpty
                          ? 'SMS + manual'
                          : 'SMS + manual · ${s.pending.length} to review')
                      : s.trackMode == 'manual'
                          ? 'Manual only'
                          : 'Not set yet - tap to choose',
                  () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const TrackingScreen())),
                ),
              ]),
              group('Profile', [
                TextField(
                  controller: name,
                  textCapitalization: TextCapitalization.words,
                  onChanged: s.setName,
                  decoration: InputDecoration(hintText: tr('Your name')),
                ),
              ]),
              group('Currency', [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in currencies)
                      AuChip(
                        label: c.trim(),
                        selected: s.currency == c,
                        onTap: () => s.setCurrency(c),
                      ),
                  ],
                ),
              ]),
              group('Language', [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in L10n.names.entries)
                    AuChip(
                      label: e.value,
                      selected: s.language == e.key,
                      onTap: () => s.setLanguage(e.key),
                    ),
                ]),
                const SizedBox(height: 8),
                Text(
                    'The whole app changes to this language.',
                    style: TextStyle(color: t.muted, fontSize: 12)),
              ]),
              group('Appearance', [
                SizedBox(
                  height: 112,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final p in AppPalette.values)
                        _PaletteCard(
                          palette: p,
                          dark: Theme.of(context).brightness == Brightness.dark,
                          selected: s.palette == p,
                          onTap: () => s.setPalette(p),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AuChip(
                      label: 'System',
                      icon: Icons.brightness_auto_rounded,
                      selected: s.themeMode == ThemeMode.system,
                      onTap: () => s.setTheme(ThemeMode.system),
                    ),
                    AuChip(
                      label: 'Dark',
                      icon: Icons.dark_mode_rounded,
                      selected: s.themeMode == ThemeMode.dark,
                      onTap: () => s.setTheme(ThemeMode.dark),
                    ),
                    AuChip(
                      label: 'Light',
                      icon: Icons.light_mode_rounded,
                      selected: s.themeMode == ThemeMode.light,
                      onTap: () => s.setTheme(ThemeMode.light),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Hide balances',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('Mask amounts across the app',
                      style: TextStyle(color: t.muted, fontSize: 12.5)),
                  value: s.hideBalance,
                  onChanged: s.setHide,
                ),
              ]),
              group('Money', [
                Text('MONTH STARTS ON DAY',
                    style: TextStyle(
                        color: t.muted,
                        fontSize: 11,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final d in const [1, 5, 10, 15, 20, 25, 28])
                    AuChip(
                      label: '$d',
                      selected: s.startDay == d,
                      onTap: () => s.setStartDay(d),
                    ),
                ]),
                const SizedBox(height: 6),
                Text('Budgets and monthly totals follow your pay cycle.',
                    style: TextStyle(color: t.muted, fontSize: 12)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Hide income',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('Mask income amounts everywhere',
                      style: TextStyle(color: t.muted, fontSize: 12.5)),
                  value: s.hideIncome,
                  onChanged: s.setHideIncome,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Transfers as income and expense',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('Count transfers in your monthly totals',
                      style: TextStyle(color: t.muted, fontSize: 12.5)),
                  value: s.transfersAsFlow,
                  onChanged: s.setTransfersAsFlow,
                ),
              ]),
              group('Security', [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('App lock',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                      'Ask for fingerprint, face or phone PIN when opening',
                      style: TextStyle(color: t.muted, fontSize: 12.5)),
                  value: s.appLock,
                  onChanged: (v) => _toggleLock(s, v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Amounts on home-screen widget',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                      'Off by default. Anyone who sees your home screen could read them',
                      style: TextStyle(color: t.muted, fontSize: 12.5)),
                  value: s.widgetAmounts,
                  onChanged: s.setWidgetAmounts,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Ask before deleting',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                      'Confirm before a transaction or asset is removed',
                      style: TextStyle(color: t.muted, fontSize: 12.5)),
                  value: s.confirmDelete,
                  onChanged: s.setConfirmDelete,
                ),
                if (s.appLock) ...[
                  const SizedBox(height: 4),
                  Text('LOCK AFTER',
                      style: TextStyle(
                          color: t.muted,
                          fontSize: 11,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final o in const [
                      [0, 'Right away'],
                      [20, '20 sec'],
                      [60, '1 min'],
                      [300, '5 min'],
                    ])
                      ChoiceChip(
                        label: Text(o[1] as String),
                        selected: s.lockSecs == o[0],
                        onSelected: (_) => s.setLockSecs(o[0] as int),
                      ),
                  ]),
                  const SizedBox(height: 6),
                  Text(
                      'While locked, Arthiq is hidden from recent apps and screenshots are blocked. Exports, backups, restore and erase also ask for your lock.',
                      style: TextStyle(color: t.muted, fontSize: 12)),
                ],
              ]),
              group('Your data', [
                action(Icons.table_chart_rounded, 'Export CSV',
                    'Open in Excel or Google Sheets', () async {
                          if (!await _unlocked()) return;
                          await _run(() async {
                          await _share(
                              await BackupService.exportCsv(s), 'Arthiq transactions');
                        });
                        }),
                action(Icons.data_object_rounded, 'Export JSON',
                    'Full readable copy of everything', () async {
                          if (!await _unlocked()) return;
                          await _run(() async {
                          await _share(
                              await BackupService.exportJson(s), 'Arthiq data');
                        });
                        }),
                action(Icons.lock_rounded, 'Encrypted backup',
                    'AES-256, protected by your passphrase', () async {
                  if (!await _unlocked()) return;
                  final pass = await _askPass(confirm: true);
                  if (pass == null) return;
                  await _run(() async {
                    await _share(await BackupService.encryptedBackup(s, pass),
                        'Arthiq backup');
                  });
                }),
                action(Icons.file_download_rounded, 'Import CSV',
                    'Add transactions from an Arthiq or similar CSV',
                    _importCsv),
                action(Icons.cloud_sync_rounded, 'Google Drive backup',
                    'Manual, or automatic daily, weekly or monthly',
                    () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const DriveBackupScreen()))),
                action(Icons.restore_rounded, 'Restore backup',
                    'From an .arthiq or .json file', _restore),
                action(Icons.delete_forever_rounded, 'Erase all data',
                    'Wipe everything and start fresh', () async {
                  if (!await _unlocked()) return;
                  final ok = await _confirm(
                    'Erase everything?',
                    'All accounts, transactions, budgets and goals will be deleted. Export a backup first if unsure.',
                    'Erase',
                  );
                  if (ok) await _run(s.eraseAll);
                }, color: Pal.expense),
              ]),
              group('About', [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.asset('assets/icon/arthiq_icon.png',
                          width: 54, height: 54),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(kAppName, style: AppText.display(21)),
                          const SizedBox(height: 3),
                          Text(
                              version.isEmpty
                                  ? kTagline
                                  : 'Version $version · $kTagline',
                              style:
                                  TextStyle(color: t.muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                action(Icons.shield_outlined, 'Privacy policy',
                    'What stays on your phone and what is sent',
                    () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const PrivacyScreen()))),
                action(Icons.system_update_rounded, 'Check for updates',
                    'Downloads and installs the new version inside the app', _checkUpdates),
                action(Icons.mail_outline_rounded, 'Report a problem',
                    'Email us what went wrong', _report),
                action(Icons.verified_outlined, 'Dharma Web Services',
                    'Visit our website', () => _open(kWebsiteUrl),
                    external: true),
                action(Icons.apps_rounded, 'More apps by DWS',
                    'Discover other apps from our studio',
                    () => _open(kAppsUrl),
                    external: true),
              ]),
              Center(
                child: Text('Your money data stays on this phone',
                    style: TextStyle(color: t.muted, fontSize: 12.5)),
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


/// A small live preview of a colour theme.
class _PaletteCard extends StatelessWidget {
  const _PaletteCard({
    required this.palette,
    required this.dark,
    required this.selected,
    required this.onTap,
  });
  final AppPalette palette;
  final bool dark;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = palette.tokens(dark);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        width: 118,
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: k.bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? k.gold : k.line,
            width: selected ? 2 : 1,
          ),
          boxShadow: selected
              ? [BoxShadow(color: k.gold.withValues(alpha: 0.35), blurRadius: 16)]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 34,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [k.heroA, k.heroB]),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.only(left: 8),
              child: Container(
                width: 22,
                height: 6,
                decoration: BoxDecoration(
                  gradient: k.grad,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(children: [
              for (final c in [k.surface2, k.gold, k.gold2])
                Container(
                  width: 14,
                  height: 14,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                ),
            ]),
            const Spacer(),
            Text(palette.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: k.text, fontSize: 11.5, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

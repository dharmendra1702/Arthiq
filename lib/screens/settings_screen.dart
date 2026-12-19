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
import '../widgets/backup_card.dart';
import 'appearance_screen.dart';
import 'language_screen.dart';
import 'privacy_screen.dart';
import 'tracking_screen.dart';
import '../widgets/segmented.dart';
import '../widgets/tx.dart';
import '../widgets/vault_restore.dart';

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
    Uint8List? vault;
    await _run(() async {
      vault = await BackupService.restore(s, bytes, pass);
      if (mounted) toast(context, 'Backup restored');
    });
    if (vault != null && mounted) await offerVaultRestore(context, vault!);
  }

  Future<void> _editName(AppState s) => showAuSheet<void>(
        context,
        title: 'Your name',
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              onChanged: s.setName,
              onSubmitted: (_) => Navigator.of(ctx).pop(),
              decoration: InputDecoration(hintText: tr('Your name')),
            ),
            const SizedBox(height: 12),
            GoldButton(
                label: tr('Done'),
                icon: Icons.check_rounded,
                onTap: () => Navigator.of(ctx).pop()),
          ],
        ),
      );

  Future<void> _pickLockAfter(AppState s) => showAuSheet<void>(
        context,
        title: 'Lock after',
        builder: (ctx) {
          final st = ctx.watch<AppState>();
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AuSegmented<int>(
              options: const [
                (0, 'Right away'),
                (20, '20 sec'),
                (60, '1 min'),
                (300, '5 min'),
              ],
              value: st.lockSecs,
              onChanged: s.setLockSecs,
            ),
            const SizedBox(height: 14),
            Text(
                'While locked, Arthiq is hidden from recent apps and screenshots are blocked. Exports, backups, restore and erase also ask for your lock.',
                style: TextStyle(color: ctx.t.muted, fontSize: 13, height: 1.45)),
          ]);
        },
      );

  String _lockLabel(int secs) => switch (secs) {
        0 => 'Right away',
        20 => '20 sec',
        60 => '1 min',
        300 => '5 min',
        _ => '$secs sec',
      };

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;

    void go(Widget page) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

    Widget card(List<Widget> rows) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: AuCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(children: [
              for (var i = 0; i < rows.length; i++) ...[
                rows[i],
                if (i != rows.length - 1)
                  Divider(height: 1, thickness: 1, color: t.line),
              ],
            ]),
          ),
        );

    Widget lead(IconData icon, Color? color) => Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
              color: (color ?? t.gold).withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color ?? t.gold, size: 21),
        );

    Widget titles(String title, String? sub, Color? color) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 15.5, color: color)),
              if (sub != null && sub.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(sub,
                    style: TextStyle(color: t.muted, fontSize: 12.5, height: 1.3)),
              ],
            ],
          ),
        );

    Widget row(IconData icon, String title, String? sub, VoidCallback tap,
            {Color? color, bool external = false, bool chevron = true}) =>
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: busy ? null : tap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(children: [
              lead(icon, color),
              const SizedBox(width: 14),
              titles(title, sub, color),
              if (external)
                Icon(Icons.open_in_new_rounded, color: t.muted, size: 19)
              else if (chevron)
                Icon(Icons.chevron_right_rounded, color: t.muted),
            ]),
          ),
        );

    Widget toggle(IconData icon, String title, String sub, bool value,
            ValueChanged<bool> onChanged) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            lead(icon, null),
            const SizedBox(width: 14),
            titles(title, sub, null),
            Switch(value: value, onChanged: busy ? null : onChanged),
          ]),
        );

    final modeLabel = switch (s.themeMode) {
      ThemeMode.system => 'System',
      ThemeMode.light => 'Light',
      ThemeMode.dark => 'Dark',
    };
    final trackSub = s.trackMode == 'sms'
        ? (s.pending.isEmpty
            ? 'SMS + manual'
            : '${tr('SMS + manual')} · ${s.pending.length} ${tr('to review')}')
        : s.trackMode == 'manual'
            ? 'Manual only'
            : 'Not set yet - tap to choose';

    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text('Settings', style: AppText.display(26)),
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: BackupCard(),
              ),
              card([
                if (kSmsEnabled)
                  row(Icons.sms_rounded, 'Transaction tracking', trackSub,
                      () => go(const TrackingScreen())),
                toggle(
                    Icons.fingerprint_rounded,
                    'App lock',
                    'Ask for fingerprint, face or phone PIN when opening',
                    s.appLock,
                    (v) => _toggleLock(s, v)),
                if (s.appLock)
                  row(Icons.timer_outlined, 'Lock after', _lockLabel(s.lockSecs),
                      () => _pickLockAfter(s)),
              ]),
              card([
                row(Icons.palette_outlined, 'Appearance',
                    '${tr(s.palette.label)} · ${tr(modeLabel)}',
                    () => go(const AppearanceScreen())),
                row(Icons.translate_rounded, 'Language',
                    L10n.names[s.language] ?? 'English',
                    () => go(const LanguageScreen())),
                row(Icons.person_outline_rounded, 'Your name',
                    s.userName.isEmpty ? tr('Add your name') : s.userName,
                    () => _editName(s)),
              ]),
              card([
                toggle(Icons.visibility_off_outlined, 'Hide balances',
                    'Mask amounts across the app', s.hideBalance, s.setHide),
                toggle(Icons.trending_up_rounded, 'Hide income',
                    'Mask income amounts everywhere', s.hideIncome, s.setHideIncome),
                toggle(
                    Icons.widgets_outlined,
                    'Amounts on home-screen widget',
                    'Off by default. Anyone who sees your home screen could read them',
                    s.widgetAmounts,
                    s.setWidgetAmounts),
                toggle(
                    Icons.delete_outline_rounded,
                    'Ask before deleting',
                    'Confirm before a transaction or asset is removed',
                    s.confirmDelete,
                    s.setConfirmDelete),
              ]),
              card([
                row(Icons.table_chart_rounded, 'Export CSV',
                    'Open in Excel or Google Sheets', () async {
                  if (!await _unlocked()) return;
                  await _run(() async {
                    await _share(
                        await BackupService.exportCsv(s), 'Arthiq transactions');
                  });
                }),
                row(Icons.data_object_rounded, 'Export JSON',
                    'Full readable copy of everything', () async {
                  if (!await _unlocked()) return;
                  await _run(() async {
                    await _share(
                        await BackupService.exportJson(s), 'Arthiq data');
                  });
                }),
                row(Icons.lock_rounded, 'Encrypted backup',
                    'AES-256, protected by your passphrase', () async {
                  if (!await _unlocked()) return;
                  final pass = await _askPass(confirm: true);
                  if (pass == null) return;
                  await _run(() async {
                    await _share(await BackupService.encryptedBackup(s, pass),
                        'Arthiq backup');
                  });
                }),
                row(Icons.file_download_rounded, 'Import CSV',
                    'Add transactions from an Arthiq or similar CSV', _importCsv),
                row(Icons.restore_rounded, 'Restore backup',
                    'From an .arthiq or .json file', _restore),
                row(Icons.delete_forever_rounded, 'Erase all data',
                    'Wipe everything and start fresh', () async {
                  if (!await _unlocked()) return;
                  final ok = await _confirm(
                    'Erase everything?',
                    'All accounts, transactions, budgets and goals will be deleted. Export a backup first if unsure.',
                    'Erase',
                  );
                  if (ok) await _run(s.eraseAll);
                }, color: Pal.expense, chevron: false),
              ]),
              card([
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.asset('assets/icon/arthiq_icon.png',
                          width: 52, height: 52),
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
                                  ? tr(kTagline)
                                  : '${tr('Version')} $version · ${tr(kTagline)}',
                              style: TextStyle(color: t.muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ]),
                ),
                row(Icons.shield_outlined, 'Privacy policy',
                    'What stays on your phone and what is sent',
                    () => go(const PrivacyScreen())),
                row(Icons.system_update_rounded, 'Check for updates',
                    'Downloads and installs the new version inside the app',
                    _checkUpdates),
                row(Icons.mail_outline_rounded, 'Report a problem',
                    'Email us what went wrong', _report),
                row(Icons.verified_outlined, 'Dharma Web Services',
                    'Visit our website', () => _open(kWebsiteUrl),
                    external: true),
                row(Icons.apps_rounded, 'More apps by DWS',
                    'Discover other apps from our studio', () => _open(kAppsUrl),
                    external: true),
              ]),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'Your data stays on this phone. Backups go to a private folder in your own Google Drive.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: t.muted, fontSize: 12.5, height: 1.45),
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

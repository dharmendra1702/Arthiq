import 'package:flutter/material.dart' hide Text;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../services/app_lock.dart';
import '../services/auto_backup.dart';
import '../services/backup.dart';
import '../services/drive_backup.dart';
import '../services/lock_hold.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/tx.dart';
import '../widgets/vault_restore.dart';

/// Back up to your own Google Drive and restore from it, by hand or on a
/// daily, weekly or monthly schedule.
class DriveBackupScreen extends StatefulWidget {
  const DriveBackupScreen({super.key});

  @override
  State<DriveBackupScreen> createState() => _DriveBackupScreenState();
}

class _DriveBackupScreenState extends State<DriveBackupScreen> {
  BackupFreq freq = BackupFreq.off;
  bool wifi = true;
  DateTime? last;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final f = await AutoBackup.freq();
    final w = await AutoBackup.wifiOnly();
    final l = await AutoBackup.lastBackup();
    final e = await AutoBackup.lastError();
    if (!mounted) return;
    setState(() {
      freq = f;
      wifi = w;
      last = l;
      error = e;
    });
  }

  Future<bool> _unlocked() async {
    final s = context.read<AppState>();
    if (!s.appLock) return true;
    final ok = await AppLock.authenticate('Confirm it is you');
    if (!ok && mounted) toast(context, 'Locked. Could not confirm it is you');
    return ok;
  }

  Future<void> _backUpNow() async {
    final s = context.read<AppState>();
    if (!await _unlocked()) return;
    setState(() => busy = true);
    final err = await LockHold.run(() => AutoBackup.run(s, force: true));
    await _load();
    if (!mounted) return;
    setState(() => busy = false);
    toast(context, err ?? 'Backed up to Google Drive');
  }

  Future<void> _restore() async {
    final s = context.read<AppState>();
    if (!await _unlocked()) return;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text('Replace current data?'),
        content: Text(
            'Everything in Arthiq will be replaced with your latest backup from Google Drive.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dctx, false),
              child: Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(dctx, true),
              child: Text('Restore',
                  style: const TextStyle(color: Pal.expense))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      final (file, bytes) =
          await LockHold.run(() => DriveBackup().fetchLatest());
      final vault = await BackupService.restore(s, bytes, null);
      if (mounted) {
        final when = file.modified == null
            ? ''
            : ' (${DateFormat('d MMM y', L10n.code).format(file.modified!.toLocal())})';
        toast(context, '${tr('Backup restored')}$when');
      }
      if (vault != null && mounted) await offerVaultRestore(context, vault);
    } on DriveException catch (e) {
      if (mounted) toast(context, e.message);
    } on BackupException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, 'Could not restore the backup');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _label(BackupFreq f) => switch (f) {
        BackupFreq.off => 'Off',
        BackupFreq.daily => 'Daily',
        BackupFreq.weekly => 'Weekly',
        BackupFreq.monthly => 'Monthly',
      };

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lastText = last == null
        ? tr('No backup yet')
        : '${tr('Last backup')}: ${DateFormat('d MMM y, h:mm a', L10n.code).format(last!)}';
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text('Google Drive backup', style: AppText.display(24)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
        children: [
          AuCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.cloud_done_rounded, color: t.gold, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text('Back up to your own Google Drive',
                          style: AppText.display(20))),
                ]),
                const SizedBox(height: 10),
                Text(
                    'Your backup is saved in a hidden folder of your Google Drive, only Arthiq can open it. It is not sent to us. Your private vault is included, still encrypted, and needs your vault PIN to restore.',
                    style: TextStyle(color: t.muted, height: 1.45)),
                const SizedBox(height: 14),
                Text(lastText,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(tr(error!), style: TextStyle(color: Pal.expense, height: 1.4)),
                ],
                const SizedBox(height: 16),
                GoldButton(
                  label: busy ? tr('Working…') : tr('Back up now'),
                  icon: Icons.cloud_upload_rounded,
                  onTap: busy ? () {} : _backUpNow,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AuCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Automatic backup', style: AppText.display(20)),
                const SizedBox(height: 6),
                Text(
                    'Arthiq backs up when you open it and a backup is due.',
                    style: TextStyle(color: t.muted, height: 1.4, fontSize: 13.5)),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final f in BackupFreq.values)
                      AuChip(
                        label: _label(f),
                        selected: freq == f,
                        onTap: () async {
                          setState(() => freq = f);
                          await AutoBackup.setFreq(f);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: t.gold,
                  title: Text('Back up over Wi-Fi only'),
                  subtitle: Text('Mobile data is never used unless you turn this off',
                      style: TextStyle(color: t.muted, fontSize: 12.5)),
                  value: wifi,
                  onChanged: (v) async {
                    setState(() => wifi = v);
                    await AutoBackup.setWifiOnly(v);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AuCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Restore', style: AppText.display(20)),
                const SizedBox(height: 6),
                Text(
                    'New phone or reinstalled Arthiq? Sign in with the same Google account and restore your latest backup.',
                    style: TextStyle(color: t.muted, height: 1.4, fontSize: 13.5)),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: busy ? null : _restore,
                  icon: Icon(Icons.cloud_download_rounded, color: t.gold),
                  label: Text('Restore from Google Drive'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

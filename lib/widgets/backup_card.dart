import 'package:flutter/material.dart' hide Text;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../screens/drive_backup_screen.dart';
import '../services/app_lock.dart';
import '../services/auto_backup.dart';
import '../services/lock_hold.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'segmented.dart';
import 'tx.dart';

/// Google Drive backup at the top of Settings: schedule, Wi-Fi only and
/// "Back up now" in one card. Restore and details live one tap away.
class BackupCard extends StatefulWidget {
  const BackupCard({super.key});

  @override
  State<BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends State<BackupCard> {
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

  Future<void> _backUpNow() async {
    final s = context.read<AppState>();
    if (s.appLock) {
      final ok = await AppLock.authenticate('Confirm it is you');
      if (!ok) {
        if (mounted) toast(context, 'Locked. Could not confirm it is you');
        return;
      }
    }
    setState(() => busy = true);
    final err = await LockHold.run(() => AutoBackup.run(s, force: true));
    await _load();
    if (!mounted) return;
    setState(() => busy = false);
    toast(context, err ?? 'Backed up to Google Drive');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final sub = last == null
        ? tr('No backup yet')
        : '${tr('Last backup')}: ${DateFormat('d MMM y, h:mm a', L10n.code).format(last!)}';
    return AuCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const DriveBackupScreen()))
                .then((_) => _load()),
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                    color: t.gold.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14)),
                child: Icon(Icons.cloud_done_rounded, color: t.gold, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Google Drive backup',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16.5)),
                    const SizedBox(height: 2),
                    Text(sub, style: TextStyle(color: t.muted, fontSize: 13)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: t.muted),
            ]),
          ),
          const SizedBox(height: 16),
          AuSegmented<BackupFreq>(
            options: const [
              (BackupFreq.off, 'Off'),
              (BackupFreq.daily, 'Daily'),
              (BackupFreq.weekly, 'Weekly'),
              (BackupFreq.monthly, 'Monthly'),
            ],
            value: freq,
            onChanged: (f) async {
              setState(() => freq = f);
              await AutoBackup.setFreq(f);
            },
          ),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: Text('Back up over Wi-Fi only',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            Switch(
              value: wifi,
              onChanged: (v) async {
                setState(() => wifi = v);
                await AutoBackup.setWifiOnly(v);
              },
            ),
          ]),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(tr(error!),
                  style: const TextStyle(color: Pal.expense, height: 1.4, fontSize: 13)),
            ),
          const SizedBox(height: 4),
          GoldButton(
            label: busy ? tr('Working…') : tr('Back up now'),
            icon: Icons.cloud_upload_rounded,
            onTap: busy ? () {} : _backUpNow,
          ),
        ],
      ),
    );
  }
}

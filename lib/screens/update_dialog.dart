import 'package:flutter/material.dart' hide Text;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/lock_hold.dart';
import '../services/screen_secure.dart';
import '../services/update_check.dart';
import '../theme/app_theme.dart';
import '../widgets/tx.dart';

/// "Check for updates": looks for a newer Arthiq, downloads it inside the app
/// and opens Android's installer. Android always asks for one tap on Install,
/// and the first time it asks you to allow installs from Arthiq.
Future<void> showUpdateDialog(BuildContext context, {PendingUpdate? known}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpdateDialog(known: known),
  );
}

enum _Step { checking, upToDate, available, downloading, error }

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({this.known});

  /// Set when the app found this update by itself on opening.
  final PendingUpdate? known;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  _Step step = _Step.checking;
  String current = '';
  String message = '';
  String detail = '';
  bool installFailed = false;
  ReleaseInfo? release;
  (String, String)? file;
  double progress = 0;

  @override
  void initState() {
    super.initState();
    final k = widget.known;
    if (k != null) {
      release = k.release;
      file = k.file;
      current = k.current;
      step = _Step.available;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  Future<void> _check() async {
    setState(() {
      step = _Step.checking;
      detail = '';
      installFailed = false;
    });
    try {
      current = (await PackageInfo.fromPlatform()).version;
      if (!Updater.configured) {
        _fail('Updates are not set up for this build');
        return;
      }
      final r = await Updater.latest();
      if (!mounted) return;
      if (r == null || compareVersions(r.version, current) <= 0) {
        setState(() => step = _Step.upToDate);
        return;
      }
      final f = await Updater.fileFor(r);
      if (!mounted) return;
      if (f == null) {
        _fail('This update has no file for your phone yet');
        return;
      }
      setState(() {
        release = r;
        file = f;
        step = _Step.available;
      });
    } catch (_) {
      _fail('Could not check. Try again when online');
    }
  }

  Future<void> _openInBrowser() async {
    final f = file;
    if (f == null) return;
    await LockHold.run(() =>
        launchUrl(Uri.parse(f.$1), mode: LaunchMode.externalApplication));
  }

  void _fail(String m) {
    if (!mounted) return;
    setState(() {
      message = m;
      step = _Step.error;
    });
  }

  Future<void> _install() async {
    final f = file;
    if (f == null) return;
    setState(() {
      step = _Step.downloading;
      progress = 0;
    });
    try {
      final path = await Updater.download(f.$1, f.$2, (p) {
        if (mounted) setState(() => progress = p);
      });
      if (!mounted) return;
      final r = await LockHold.run(() => ScreenSecure.installApk(path));
      if (!mounted) return;
      if (r == 'ok') {
        Navigator.of(context).pop();
      } else if (r == 'permission') {
        setState(() {
          message =
              'Allow installs from Arthiq on the screen that opened, go back, then tap Update again.';
          step = _Step.available;
        });
      } else {
        installFailed = true;
        detail = r.startsWith('error:') ? r.substring(6).trim() : '';
        _fail('Could not open the installer');
      }
    } catch (e) {
      _fail(e is FormatException && e.message == 'checksum'
          ? 'The download did not match. Try again.'
          : 'Download failed. Check your internet and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final r = release;
    Widget body;
    switch (step) {
      case _Step.checking:
        body = Row(children: [
          SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: t.gold)),
          const SizedBox(width: 14),
          Text('Checking for updates…'),
        ]);
      case _Step.upToDate:
        body = Row(children: [
          Icon(Icons.check_circle_rounded, color: Pal.income),
          const SizedBox(width: 12),
          Expanded(child: Text('You are up to date. Arthiq $current is the latest version.')),
        ]);
      case _Step.available:
        body = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Arthiq ${r?.version ?? ''} is out. You have $current.',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            if ((r?.notes ?? '').isNotEmpty) ...[
              const SizedBox(height: 12),
              Text("What's new",
                  style: TextStyle(
                      color: t.muted, fontWeight: FontWeight.w600, fontSize: 12.5)),
              const SizedBox(height: 4),
              Flexible(
                child: SingleChildScrollView(
                    child: Text(r!.notes,
                        style: TextStyle(color: t.muted, height: 1.4))),
              ),
            ],
            const SizedBox(height: 12),
            Text(
                'Installed this already and still see it? That file was built with an older version number.',
                style: TextStyle(color: t.muted, fontSize: 12, height: 1.35)),
            if (message.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(message, style: TextStyle(color: t.gold, height: 1.4)),
            ],
          ],
        );
      case _Step.downloading:
        body = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Downloading the update…'),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress > 0 ? progress : null,
                minHeight: 8,
                color: t.gold,
                backgroundColor: t.line,
              ),
            ),
            const SizedBox(height: 8),
            Text('${(progress * 100).round()}%',
                style: TextStyle(color: t.muted)),
          ],
        );
      case _Step.error:
        body = Row(children: [
          Icon(Icons.error_outline_rounded, color: Pal.expense),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(message),
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(detail,
                      style: TextStyle(
                          fontSize: 12, height: 1.35, color: t.muted)),
                ],
              ],
            ),
          ),
        ]);
    }
    return AlertDialog(
      backgroundColor: t.surface,
      title: Text(step == _Step.available || step == _Step.downloading
          ? 'Update available'
          : 'Check for updates'),
      content: AnimatedSize(
        duration: const Duration(milliseconds: 250),
        child: body,
      ),
      actions: [
        if (step == _Step.error && installFailed && file != null)
          TextButton(onPressed: _openInBrowser, child: Text('Download in browser')),
        if (step == _Step.error)
          TextButton(onPressed: _check, child: Text('Try again')),
        if (step != _Step.downloading)
          TextButton(
              onPressed: () {
                // "Later" on a pop-up the app opened by itself: not again for this version.
                final k = widget.known;
                if (k != null && step == _Step.available) {
                  UpdatePrompt.skip(k.release.version);
                }
                Navigator.of(context).pop();
              },
              child: Text(step == _Step.available ? 'Later' : 'Close')),
        if (step == _Step.available)
          TextButton(onPressed: _install, child: Text('Update')),
      ],
    );
  }
}

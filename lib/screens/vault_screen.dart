import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';
import '../l10n/strings.dart';
import '../services/app_lock.dart';
import '../services/lock_hold.dart';
import '../services/screen_secure.dart';
import '../services/vault.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/tx.dart';

/// Opens the private vault. There is no button for this anywhere: the app
/// calls it when the logo on Home is tapped five times.
Future<void> openVault(BuildContext context) {
  return Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: true,
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, __, ___) => const _VaultFlow(),
    transitionsBuilder: (_, a, __, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
      child: child,
    ),
  ));
}

enum _Stage { loading, setup, unlock, home }

class _VaultFlow extends StatefulWidget {
  const _VaultFlow();
  @override
  State<_VaultFlow> createState() => _VaultFlowState();
}

class _VaultFlowState extends State<_VaultFlow> with WidgetsBindingObserver {
  _Stage stage = _Stage.loading;
  DateTime? _leftAt;
  late final bool _lockWasOn;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lockWasOn = context.read<AppState>().appLock;
    ScreenSecure.set(true); // no screenshots or recents preview inside the vault
    _start();
  }

  Future<void> _start() async {
    final has = await VaultService.exists();
    if (!mounted) return;
    setState(() => stage = has ? _Stage.unlock : _Stage.setup);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    VaultService.lock();
    ScreenSecure.set(_lockWasOn);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (LockHold.active) return; // share sheet / file picker opened by the vault
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _leftAt ??= DateTime.now();
      if (stage == _Stage.home && (VaultService.data?.lockSecs ?? 0) == 0) {
        _close();
      }
    } else if (state == AppLifecycleState.resumed) {
      final left = _leftAt;
      _leftAt = null;
      if (left != null && stage == _Stage.home) {
        final grace = VaultService.data?.lockSecs ?? 0;
        if (DateTime.now().difference(left).inSeconds >= grace) _close();
      }
    }
  }

  /// Locks the vault and returns to the normal app.
  void _close() {
    VaultService.lock();
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return PopScope(
      canPop: stage != _Stage.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: t.bg,
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: switch (stage) {
              _Stage.loading => const SizedBox.shrink(key: ValueKey('l')),
              _Stage.setup => _SetupPin(
                  key: const ValueKey('s'),
                  onDone: () => setState(() => stage = _Stage.home),
                  onBack: () => Navigator.of(context).pop(),
                ),
              _Stage.unlock => _UnlockPin(
                  key: const ValueKey('u'),
                  onDone: () => setState(() => stage = _Stage.home),
                  onBack: () => Navigator.of(context).pop(),
                ),
              _Stage.home => _VaultHome(key: const ValueKey('h'), onLock: _close),
            },
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── PIN entry ─────────────────────────

class _PinPad extends StatefulWidget {
  const _PinPad({
    required this.title,
    required this.subtitle,
    required this.onSubmit,
    this.onBack,
    this.error,
    this.busy = false,
    this.submitLabel = 'Continue',
    this.onBio,
  });
  final String title;
  final String subtitle;
  final String? error;
  final bool busy;
  final String submitLabel;
  final VoidCallback? onBack;
  final VoidCallback? onBio;
  final Future<void> Function(String pin) onSubmit;

  @override
  State<_PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<_PinPad> {
  String pin = '';

  void _key(String k) {
    if (widget.busy) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (k == '<') {
        if (pin.isNotEmpty) pin = pin.substring(0, pin.length - 1);
      } else if (pin.length < VaultService.maxPinLength) {
        pin += k;
      }
    });
  }

  Future<void> _go() async {
    if (pin.length < VaultService.minPinLength || widget.busy) return;
    final p = pin;
    setState(() => pin = '');
    await widget.onSubmit(p);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    const rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['<', '0', 'ok'],
    ];
    final ready = pin.length >= VaultService.minPinLength && !widget.busy;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: widget.onBack == null
                ? const SizedBox(height: 48)
                : IconButton(
                    onPressed: widget.onBack,
                    icon: const Icon(Icons.arrow_back_rounded)),
          ),
          const Spacer(),
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              gradient: t.grad,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(Icons.lock_rounded, color: t.onGold, size: 30),
          ),
          const SizedBox(height: 18),
          Text(widget.title, style: AppText.display(26)),
          const SizedBox(height: 8),
          Text(widget.subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: t.muted, height: 1.4, fontSize: 13.5)),
          const SizedBox(height: 22),
          SizedBox(
            height: 22,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < pin.length; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    width: 12,
                    height: 12,
                    decoration:
                        BoxDecoration(color: t.gold, shape: BoxShape.circle),
                  ),
                if (pin.isEmpty)
                  Text('Enter ${VaultService.minPinLength}+ digits',
                      style: TextStyle(color: t.muted, fontSize: 13)),
              ],
            ),
          ),
          SizedBox(
            height: 28,
            child: widget.error == null
                ? null
                : Center(
                    child: Text(widget.error!,
                        style: const TextStyle(
                            color: Pal.expense, fontWeight: FontWeight.w600)),
                  ),
          ),
          const Spacer(),
          for (final r in rows)
            Row(
              children: [
                for (final k in r)
                  Expanded(
                    child: PressScale(
                      onTap: () => k == 'ok' ? _go() : _key(k),
                      child: SizedBox(
                        height: 62,
                        child: Center(
                          child: k == '<'
                              ? const Icon(Icons.backspace_outlined, size: 22)
                              : k == 'ok'
                                  ? widget.busy
                                      ? SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2.4, color: t.gold))
                                      : Icon(Icons.check_circle_rounded,
                                          size: 34,
                                          color: ready ? t.gold : t.line)
                                  : Text(k,
                                      style: AppText.display(28,
                                          w: FontWeight.w500)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          if (widget.onBio != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: TextButton.icon(
                onPressed: widget.busy ? null : widget.onBio,
                icon: Icon(Icons.fingerprint_rounded, size: 28, color: t.gold),
                label: Text(tr('Use fingerprint'),
                    style: TextStyle(
                        color: t.gold, fontWeight: FontWeight.w700)),
              ),
            ),
          const SizedBox(height: 14),
        ],
      ),
    );
  }
}

class _SetupPin extends StatefulWidget {
  const _SetupPin({super.key, required this.onDone, required this.onBack});
  final VoidCallback onDone;
  final VoidCallback onBack;
  @override
  State<_SetupPin> createState() => _SetupPinState();
}

class _SetupPinState extends State<_SetupPin> {
  String? first;
  String? error;
  bool busy = false;

  Future<void> _submit(String pin) async {
    if (first == null) {
      setState(() {
        first = pin;
        error = null;
      });
      return;
    }
    if (pin != first) {
      HapticFeedback.heavyImpact();
      setState(() {
        first = null;
        error = 'The PINs did not match. Start again.';
      });
      return;
    }
    setState(() => busy = true);
    await VaultService.create(pin);
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    return _PinPad(
      title: first == null ? 'Create vault PIN' : 'Confirm your PIN',
      subtitle: first == null
          ? 'Private accounts and transactions live here, locked behind this PIN.\n\nIf you forget it, the vault cannot be opened. There is no reset.'
          : 'Enter the same PIN once more.',
      error: error,
      busy: busy,
      submitLabel: first == null ? 'Continue' : 'Create vault',
      onBack: widget.onBack,
      onSubmit: _submit,
    );
  }
}

class _UnlockPin extends StatefulWidget {
  const _UnlockPin({super.key, required this.onDone, required this.onBack});
  final VoidCallback onDone;
  final VoidCallback onBack;
  @override
  State<_UnlockPin> createState() => _UnlockPinState();
}

class _UnlockPinState extends State<_UnlockPin> {
  String? error;
  bool busy = false;
  int fails = 0;
  bool bio = false;

  @override
  void initState() {
    super.initState();
    _checkBio();
  }

  Future<void> _checkBio() async {
    final on = await VaultService.bioEnabled() && await AppLock.hasBiometrics();
    if (!mounted) return;
    setState(() => bio = on);
    if (on) {
      // Ask for the fingerprint straight away, like a normal lock screen.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (mounted) await _bio();
    }
  }

  Future<void> _bio() async {
    final ok = await LockHold.run(
        () => AppLock.authenticateBiometric(tr('Open private vault')));
    if (!ok || !mounted) return;
    setState(() => busy = true);
    final opened = await VaultService.unlockWithBio();
    if (!mounted) return;
    if (opened) {
      widget.onDone();
    } else {
      setState(() {
        busy = false;
        bio = false;
        error = tr('Fingerprint unlock expired. Enter your PIN.');
      });
      await VaultService.disableBio();
    }
  }

  Future<void> _submit(String pin) async {
    setState(() {
      busy = true;
      error = null;
    });
    final ok = await VaultService.unlock(pin);
    if (!mounted) return;
    if (ok) {
      widget.onDone();
      return;
    }
    fails++;
    HapticFeedback.heavyImpact();
    // A growing pause after wrong tries slows down guessing.
    if (fails >= 3) {
      final wait = (fails - 2) * 5;
      setState(() => error = 'Wrong PIN. Wait ${wait}s…');
      await Future<void>.delayed(Duration(seconds: wait));
    }
    if (mounted) {
      setState(() {
        busy = false;
        error = 'Wrong PIN';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PinPad(
      title: tr('Enter PIN'),
      subtitle: tr('Your private space.'),
      error: error,
      busy: busy,
      onBio: bio ? _bio : null,
      onBack: widget.onBack,
      onSubmit: _submit,
    );
  }
}

// ───────────────────────── vault home ─────────────────────────

class _VaultHome extends StatefulWidget {
  const _VaultHome({super.key, required this.onLock});
  final VoidCallback onLock;
  @override
  State<_VaultHome> createState() => _VaultHomeState();
}

class _VaultHomeState extends State<_VaultHome> {
  int? accFilter;

  VaultData get d => VaultService.data!;
  void refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    if (!VaultService.unlocked) return const SizedBox.shrink();
    final t = context.t;
    final cur = context.read<AppState>().currency;
    final list = d.txs
        .where((x) =>
            accFilter == null || x.acc == accFilter || x.to == accFilter)
        .toList();
    final total = accFilter == null ? d.total : d.balanceOf(accFilter!);

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                      color: t.surface2, borderRadius: BorderRadius.circular(14)),
                  child: Icon(Icons.shield_rounded, color: t.gold, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Private vault', style: AppText.hand(32, color: t.text)),
                ),
                IconButton(
                  tooltip: tr('Settings'),
                  onPressed: () async {
                    await Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => _VaultSettings(onLock: widget.onLock)));
                    if (mounted) refresh();
                  },
                  icon: const Icon(Icons.tune_rounded),
                ),
                IconButton(
                  tooltip: tr('Lock now'),
                  onPressed: widget.onLock,
                  icon: Icon(Icons.lock_rounded, color: t.gold),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: t.heroGrad,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(accFilter == null ? 'PRIVATE BALANCE' : 'ACCOUNT BALANCE',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontSize: 11.5,
                          letterSpacing: 1.6,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  AnimatedAmount(
                    value: total,
                    format: (v) => Fmt.money(v, cur),
                    style: AppText.display(40, color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  Text('Only visible here. Not in totals, charts, search or exports.',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: AuChip(
                      label: 'All',
                      selected: accFilter == null,
                      onTap: () => setState(() => accFilter = null),
                    ),
                  ),
                  for (final a in d.accounts)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AuChip(
                        label: '${a.name}  ${Fmt.money(d.balanceOf(a.id), cur, compact: true)}',
                        color: Color(a.color),
                        selected: accFilter == a.id,
                        onTap: () => setState(() => accFilter = a.id),
                      ),
                    ),
                ],
              ),
            ),
            const SectionHeader('Activity'),
            if (list.isEmpty)
              const EmptyState(
                icon: Icons.lock_outline_rounded,
                title: 'Nothing here yet',
                subtitle: 'Tap Add to record a private transaction.',
              )
            else
              for (final x in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _VaultTile(
                    tx: x,
                    onTap: () async {
                      await showVaultTx(context, edit: x);
                      if (mounted) refresh();
                    },
                  ),
                ),
          ],
        ),
        Positioned(
          right: 20,
          bottom: 22,
          child: PressScale(
            onTap: () async {
              await showVaultTx(context);
              if (mounted) refresh();
            },
            child: Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              decoration: BoxDecoration(
                gradient: t.grad,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                      color: t.gold.withValues(alpha: 0.3),
                      blurRadius: 18,
                      offset: const Offset(0, 8)),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, color: t.onGold),
                  const SizedBox(width: 6),
                  Text('Add',
                      style: TextStyle(
                          color: t.onGold,
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _VaultTile extends StatelessWidget {
  const _VaultTile({required this.tx, required this.onTap});
  final VaultTx tx;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final cur = context.read<AppState>().currency;
    final d = VaultService.data!;
    final isIn = tx.type == 1;
    final isTr = tx.type == 2;
    final color = isTr ? t.hi : (isIn ? Pal.income : Pal.expense);
    String accName(int? id) {
      for (final a in d.accounts) {
        if (a.id == id) return a.name;
      }
      return '';
    }

    final title = tx.note.isNotEmpty
        ? tx.note
        : (isTr ? 'Transfer' : (tx.cat.isEmpty ? 'Private' : tx.cat));
    final sub = isTr
        ? '${accName(tx.acc)} → ${accName(tx.to)} · ${Fmt.day(DateTime.fromMillisecondsSinceEpoch(tx.date))}'
        : '${tx.cat.isEmpty ? accName(tx.acc) : '${tx.cat} · ${accName(tx.acc)}'} · ${Fmt.day(DateTime.fromMillisecondsSinceEpoch(tx.date))}';
    return AuCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      radius: 20,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(
                isTr
                    ? Icons.swap_horiz_rounded
                    : (isIn ? Icons.south_west_rounded : Icons.north_east_rounded),
                color: color,
                size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 15)),
                const SizedBox(height: 3),
                Text(sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.muted, fontSize: 12.5)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text('${isTr ? '' : (isIn ? '+' : '-')}${Fmt.money(tx.amount, cur)}',
              style: AppText.display(17, color: color)),
        ],
      ),
    );
  }
}

// ───────────────────────── add / edit a private transaction ─────────────────────────

Future<void> showVaultTx(BuildContext context, {VaultTx? edit}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: _VaultTxSheet(edit: edit),
    ),
  );
}

class _VaultTxSheet extends StatefulWidget {
  const _VaultTxSheet({this.edit});
  final VaultTx? edit;
  @override
  State<_VaultTxSheet> createState() => _VaultTxSheetState();
}

class _VaultTxSheetState extends State<_VaultTxSheet> {
  int type = 0;
  final amount = TextEditingController();
  final note = TextEditingController();
  int? acc;
  int? to;
  String cat = '';
  DateTime date = DateTime.now();

  VaultData get d => VaultService.data!;

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      type = e.type;
      amount.text = e.amount == e.amount.roundToDouble()
          ? e.amount.toInt().toString()
          : e.amount.toString();
      note.text = e.note;
      acc = e.acc;
      to = e.to;
      cat = e.cat;
      date = DateTime.fromMillisecondsSinceEpoch(e.date);
    } else {
      acc = d.accounts.first.id;
      cat = d.cats.first;
    }
    note.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  List<ReasonHint> _hints() {
    final q = note.text.trim().toLowerCase();
    final seen = <String, List<Object>>{};
    for (final x in d.txs) {
      if (x.type != type) continue;
      if (type != 2 && x.cat != cat) continue;
      final n = x.note.trim();
      if (n.isEmpty) continue;
      final k = n.toLowerCase();
      if (q.isNotEmpty && !k.contains(q)) continue;
      final e = seen[k];
      if (e == null) {
        seen[k] = [n, x.amount, 1, x.date];
      } else {
        e[2] = (e[2] as int) + 1;
      }
    }
    final list = seen.values.toList()
      ..sort((a, b) {
        final c = (b[2] as int).compareTo(a[2] as int);
        return c != 0 ? c : (b[3] as int).compareTo(a[3] as int);
      });
    return [
      for (final e in list.take(8))
        ReasonHint(e[0] as String, e[1] as double, e[2] as int)
    ];
  }

  Future<void> _save() async {
    final amt = double.tryParse(amount.text.trim()) ?? 0;
    if (amt <= 0) {
      toast(context, 'Enter an amount first');
      return;
    }
    if (type == 2 && (to == null || to == acc)) {
      toast(context, 'Pick two different accounts (add another in vault settings)');
      return;
    }
    final nav = Navigator.of(context);
    final e = widget.edit;
    if (e == null) {
      d.txs.insert(
          0,
          VaultTx(
            id: VaultService.newId(),
            type: type,
            amount: amt,
            acc: acc!,
            to: type == 2 ? to : null,
            cat: type == 2 ? '' : cat,
            note: note.text.trim(),
            date: date.millisecondsSinceEpoch,
          ));
    } else {
      e
        ..type = type
        ..amount = amt
        ..acc = acc!
        ..to = type == 2 ? to : null
        ..cat = type == 2 ? '' : cat
        ..note = note.text.trim()
        ..date = date.millisecondsSinceEpoch;
    }
    d.txs.sort((a, b) => b.date.compareTo(a.date));
    await VaultService.save();
    nav.pop();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this entry?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final nav = Navigator.of(context);
    d.txs.removeWhere((x) => x.id == widget.edit!.id);
    await VaultService.save();
    nav.pop();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      final now = DateTime.now();
      setState(() => date =
          DateTime(picked.year, picked.month, picked.day, now.hour, now.minute));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final hints = _hints();
    const labels = ['Expense', 'Income', 'Transfer'];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: t.line, borderRadius: BorderRadius.circular(4)),
            ),
          ),
          const SizedBox(height: 16),
          Text(widget.edit == null ? 'New private entry' : 'Edit private entry',
              style: AppText.display(24)),
          const SizedBox(height: 16),
          Row(
            children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: i < 2 ? 8 : 0),
                    child: AuChip(
                      label: labels[i],
                      selected: type == i,
                      onTap: () => setState(() {
                        type = i;
                        if (i == 2 && to == null) {
                          to = d.accounts
                              .where((a) => a.id != acc)
                              .map((a) => a.id)
                              .firstOrNull;
                        }
                      }),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d{0,9}(\.\d{0,2})?')),
            ],
            style: AppText.display(30),
            decoration: InputDecoration(
              hintText: tr('0'),
              prefixText: '${context.read<AppState>().currency} ',
            ),
          ),
          const SizedBox(height: 16),
          Text(type == 2 ? 'FROM' : 'ACCOUNT',
              style: TextStyle(
                  color: t.muted, fontSize: 11.5, letterSpacing: 1.4,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final a in d.accounts)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: AuChip(
                      label: a.name,
                      color: Color(a.color),
                      selected: acc == a.id,
                      onTap: () => setState(() => acc = a.id),
                    ),
                  ),
              ],
            ),
          ),
          if (type == 2) ...[
            const SizedBox(height: 14),
            Text('TO',
                style: TextStyle(
                    color: t.muted, fontSize: 11.5, letterSpacing: 1.4,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final a in d.accounts.where((a) => a.id != acc))
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AuChip(
                        label: a.name,
                        color: Color(a.color),
                        selected: to == a.id,
                        onTap: () => setState(() => to = a.id),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (type != 2) ...[
            const SizedBox(height: 14),
            Text('CATEGORY',
                style: TextStyle(
                    color: t.muted, fontSize: 11.5, letterSpacing: 1.4,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final c in d.cats)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AuChip(
                        label: c,
                        selected: cat == c,
                        onTap: () => setState(() => cat = c),
                      ),
                    ),
                  AuChip(
                    label: 'New',
                    icon: Icons.add_rounded,
                    selected: false,
                    onTap: () async {
                      final name = await _askText(context, 'New category', '');
                      if (name == null || name.isEmpty) return;
                      if (!d.cats.contains(name)) d.cats.add(name);
                      await VaultService.save();
                      setState(() => cat = name);
                    },
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          PressScale(
            onTap: _pickDate,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              decoration: BoxDecoration(
                  color: t.surface2, borderRadius: BorderRadius.circular(16)),
              child: Row(
                children: [
                  Icon(Icons.event_rounded, size: 18, color: t.gold),
                  const SizedBox(width: 10),
                  Text(Fmt.day(date),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: tr('Reason (optional)'),
              prefixIcon: Icon(Icons.notes_rounded),
            ),
          ),
          if (hints.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Used before',
                style: AppText.hand(19, color: t.muted, w: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final h in hints)
                  PressScale(
                    onTap: () {
                      note.text = h.note;
                      note.selection =
                          TextSelection.collapsed(offset: note.text.length);
                      amount.text = h.amount == h.amount.roundToDouble()
                          ? h.amount.toInt().toString()
                          : h.amount.toStringAsFixed(2);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: t.surface2,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: t.line),
                      ),
                      child: Text(
                          '${h.note}  ${Fmt.money(h.amount, context.read<AppState>().currency)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 13.5)),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 22),
          GoldButton(
              label: widget.edit == null ? 'Save' : 'Save changes',
              icon: Icons.check_rounded,
              onTap: _save),
          if (widget.edit != null) ...[
            const SizedBox(height: 12),
            PressScale(
              onTap: _delete,
              child: Container(
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Pal.expense.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text('Delete entry',
                    style: TextStyle(
                        color: Pal.expense, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Future<String?> _askText(BuildContext context, String title, String initial,
    {bool number = false}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : TextInputType.text,
        textCapitalization:
            number ? TextCapitalization.none : TextCapitalization.words,
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Save')),
      ],
    ),
  );
}

// ───────────────────────── vault settings (only reachable inside the vault) ─────────────────────────

class _VaultSettings extends StatefulWidget {
  const _VaultSettings({required this.onLock});
  final VoidCallback onLock;
  @override
  State<_VaultSettings> createState() => _VaultSettingsState();
}

class _VaultSettingsState extends State<_VaultSettings> {
  VaultData get d => VaultService.data!;
  bool bio = false;
  bool bioAvailable = false;

  @override
  void initState() {
    super.initState();
    _loadBio();
  }

  Future<void> _loadBio() async {
    final on = await VaultService.bioEnabled();
    final av = await AppLock.hasBiometrics();
    if (mounted) setState(() {
      bio = on;
      bioAvailable = av;
    });
  }

  Future<void> _toggleBio(bool v) async {
    if (v) {
      final ok = await LockHold.run(
          () => AppLock.authenticateBiometric(tr('Turn on fingerprint unlock')));
      if (!ok) return;
      final done = await VaultService.enableBio();
      if (!mounted) return;
      if (!done) {
        toast(context, tr('Fingerprint unlock is not available on this phone'));
        return;
      }
    } else {
      await VaultService.disableBio();
    }
    if (mounted) setState(() => bio = v);
  }

  Future<String?> _askPin(String title, {String hint = 'Vault PIN'}) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: VaultService.maxPinLength,
          decoration: InputDecoration(hintText: tr(hint), counterText: ''),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: const Text('OK')),
        ],
      ),
    );
  }

  Future<void> _changePin() async {
    final cur = await _askPin('Current PIN');
    if (cur == null) return;
    if (!await VaultService.verify(cur)) {
      if (mounted) toast(context, 'That is not the current PIN');
      return;
    }
    final a = await _askPin('New PIN', hint: '${VaultService.minPinLength}-${VaultService.maxPinLength} digits');
    if (a == null) return;
    if (a.length < VaultService.minPinLength) {
      if (mounted) toast(context, 'Use at least ${VaultService.minPinLength} digits');
      return;
    }
    final b = await _askPin('Repeat new PIN');
    if (b != a) {
      if (mounted) toast(context, 'The PINs did not match');
      return;
    }
    await VaultService.changePin(a);
    if (mounted) toast(context, 'PIN changed');
  }

  Future<void> _backup() async {
    final bytes = await VaultService.exportBytes();
    if (bytes == null) return;
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/vault-backup.bin');
    await f.writeAsBytes(bytes, flush: true);
    try {
      await LockHold.run(() => Share.shareXFiles([XFile(f.path)],
          subject: 'Encrypted backup'));
    } finally {
      if (await f.exists()) await f.delete();
    }
  }

  Future<void> _restore() async {
    final file = await LockHold.run(() => FilePicker.pickFile());
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > 50 * 1024 * 1024) {
      if (mounted) toast(context, 'That file is too large');
      return;
    }
    final pin = await _askPin('PIN of that backup');
    if (pin == null) return;
    try {
      await VaultService.restoreBytes(bytes, pin);
      if (mounted) {
        setState(() {});
        toast(context, 'Vault restored');
      }
    } on VaultException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _erase() async {
    final pin = await _askPin('Enter PIN to erase the vault');
    if (pin == null) return;
    if (!await VaultService.verify(pin)) {
      if (mounted) toast(context, 'Wrong PIN');
      return;
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Erase the vault?'),
        content: const Text(
            'Every private account and transaction is deleted for good. This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Erase')),
        ],
      ),
    );
    if (ok != true) return;
    await VaultService.erase();
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
  }

  Future<void> _editAccount([VaultAccount? a]) async {
    final name = await _askText(context, a == null ? 'New private account' : 'Rename account', a?.name ?? '');
    if (name == null || name.isEmpty || !mounted) return;
    double opening = a?.initial ?? 0;
    if (a == null) {
      final o = await _askText(context, 'Opening balance (optional)', '', number: true);
      opening = double.tryParse(o ?? '') ?? 0;
    }
    if (a == null) {
      d.accounts.add(VaultAccount(VaultService.newId(), name,
          Pal.swatches[d.accounts.length % Pal.swatches.length], opening));
    } else {
      a.name = name;
    }
    await VaultService.save();
    if (mounted) setState(() {});
  }

  Future<void> _deleteAccount(VaultAccount a) async {
    if (d.accounts.length <= 1) {
      toast(context, 'Keep at least one account');
      return;
    }
    final used = d.txs.any((x) => x.acc == a.id || x.to == a.id);
    if (used) {
      toast(context, 'This account has entries. Delete or move them first.');
      return;
    }
    d.accounts.removeWhere((x) => x.id == a.id);
    await VaultService.save();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    if (!VaultService.unlocked) return const Scaffold(body: SizedBox.shrink());
    final cur = context.read<AppState>().currency;
    Widget row(IconData i, String title, String sub, VoidCallback onTap,
            {Color? color}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AuCard(
            onTap: onTap,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Icon(i, color: color ?? t.gold),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: color)),
                      const SizedBox(height: 2),
                      Text(sub, style: TextStyle(color: t.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

    const locks = {0: 'Right away', 60: '1 minute', 300: '5 minutes'};
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text('Vault settings', style: AppText.display(22)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 40),
        children: [
          AuCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Lock the vault',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('How soon it locks after you leave the app.',
                    style: TextStyle(color: t.muted, fontSize: 12.5)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in locks.entries)
                      AuChip(
                        label: e.value,
                        selected: d.lockSecs == e.key,
                        onTap: () async {
                          d.lockSecs = e.key;
                          await VaultService.save();
                          if (mounted) setState(() {});
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (bioAvailable)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AuCard(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: SwitchListTile(
                  secondary: Icon(Icons.fingerprint_rounded, color: t.gold),
                  title: Text(tr('Unlock with fingerprint'),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                      tr('Your PIN still works. Turning this off or erasing the vault removes it.'),
                      style: TextStyle(color: t.muted, fontSize: 12.5)),
                  value: bio,
                  onChanged: _toggleBio,
                ),
              ),
            ),
          row(Icons.password_rounded, 'Change PIN',
              '${VaultService.minPinLength}-${VaultService.maxPinLength} digits', _changePin),
          const SectionHeader('Private accounts'),
          for (final a in d.accounts)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AuCard(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                            color: Color(a.color), shape: BoxShape.circle)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                          '${a.name}  ·  ${Fmt.money(d.balanceOf(a.id), cur)}',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    IconButton(
                        onPressed: () => _editAccount(a),
                        icon: const Icon(Icons.edit_outlined, size: 20)),
                    IconButton(
                        onPressed: () => _deleteAccount(a),
                        icon: const Icon(Icons.delete_outline_rounded, size: 20)),
                  ],
                ),
              ),
            ),
          row(Icons.add_card_rounded, 'Add private account', 'A separate pot inside the vault', () => _editAccount()),
          const SectionHeader('Backup'),
          row(Icons.ios_share_rounded, 'Back up vault',
              'Saves an encrypted file. It needs your PIN to open.', _backup),
          row(Icons.restore_rounded, 'Restore vault from backup',
              'Replaces everything in the vault', _restore),
          const SectionHeader('Danger zone'),
          row(Icons.delete_forever_rounded, 'Erase vault',
              'Deletes every private account and entry', _erase,
              color: Pal.expense),
        ],
      ),
    );
  }
}

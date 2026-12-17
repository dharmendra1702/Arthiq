import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/segmented.dart';
import '../widgets/tx.dart';

const _currencyNames = {
  '₹': 'Indian rupee',
  '\$': 'US dollar',
  '€': 'Euro',
  '£': 'Pound sterling',
  '¥': 'Yen',
  'AED ': 'UAE dirham',
  'S\$': 'Singapore dollar',
  '฿': 'Thai baht',
};

/// Mode, colour theme, a live preview, currency and the day the month starts.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final dark = Theme.of(context).brightness == Brightness.dark;

    Widget label(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
          child: Text(text, style: TextStyle(color: t.muted, fontSize: 13.5)),
        );

    Widget swatch(AppPalette p) {
      final k = p.tokens(dark);
      final on = s.palette == p;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => s.setPalette(p),
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                width: 58,
                height: 58,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: on ? k.heroA : Colors.transparent, width: 2.2),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(color: k.heroA, shape: BoxShape.circle),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: on ? 1 : 0,
                    child: const Icon(Icons.check_rounded,
                        color: Colors.white, size: 24),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(p.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                      color: on ? t.text : t.muted)),
            ],
          ),
        ),
      );
    }

    Widget preview(bool isDark) {
      final k = s.palette.tokens(isDark);
      final shown = s.themeMode == ThemeMode.system
          ? false
          : (s.themeMode == ThemeMode.dark) == isDark;
      return Expanded(
        child: GestureDetector(
          onTap: () => s.setTheme(isDark ? ThemeMode.dark : ThemeMode.light),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: k.bg,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                  color: shown ? k.heroA : k.line, width: shown ? 2 : 1),
            ),
            child: Column(
              children: [
                Container(
                  height: 78,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [k.heroA, k.heroB]),
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 64,
                    height: 6,
                    decoration: BoxDecoration(
                        color: k.muted.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(3)),
                  ),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < 3; i++)
                  Container(
                    height: 22,
                    margin: const EdgeInsets.only(bottom: 6),
                    decoration: BoxDecoration(
                        color: k.surface, borderRadius: BorderRadius.circular(8)),
                  ),
                const SizedBox(height: 2),
                Text(isDark ? 'Dark' : 'Light',
                    style: TextStyle(
                        color: k.text,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5)),
              ],
            ),
          ),
        ),
      );
    }

    Widget row(String title, String value, VoidCallback onTap, {bool last = false}) =>
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 17),
            decoration: BoxDecoration(
              border: last
                  ? null
                  : Border(bottom: BorderSide(color: t.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 16)),
                ),
                Text(value, style: TextStyle(color: t.muted, fontSize: 15)),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, color: t.muted, size: 20),
              ],
            ),
          ),
        );

    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text('Appearance', style: AppText.display(24)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 48),
        children: [
          label('Mode'),
          AuSegmented<ThemeMode>(
            options: const [
              (ThemeMode.system, 'System'),
              (ThemeMode.light, 'Light'),
              (ThemeMode.dark, 'Dark'),
            ],
            value: s.themeMode,
            onChanged: s.setTheme,
          ),
          label('Theme'),
          Row(children: [for (final p in AppPalette.values) swatch(p)]),
          label('Preview'),
          Row(children: [
            preview(false),
            const SizedBox(width: 12),
            preview(true),
          ]),
          const SizedBox(height: 20),
          AuCard(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(children: [
              row('Currency',
                  '${s.currency.trim()} ${tr(_currencyNames[s.currency] ?? '')}'.trim(),
                  () => _pickCurrency(context)),
              row('Month starts on', '${tr('Day')} ${s.startDay}',
                  () => _pickDay(context),
                  last: true),
            ]),
          ),
          const SizedBox(height: 16),
          AuCard(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Every theme has a light and a dark version, and follows your phone when you choose System.',
              style: TextStyle(color: t.muted, height: 1.45, fontSize: 14.5),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickCurrency(BuildContext context) => showAuSheet<void>(
        context,
        title: 'Currency',
        builder: (ctx) {
          final s = ctx.watch<AppState>();
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in _currencyNames.entries)
              AuChip(
                label: '${e.key.trim()}  ${tr(e.value)}',
                selected: s.currency == e.key,
                onTap: () {
                  s.setCurrency(e.key);
                  Navigator.of(ctx).pop();
                },
              ),
          ]);
        },
      );

  Future<void> _pickDay(BuildContext context) => showAuSheet<void>(
        context,
        title: 'Month starts on',
        builder: (ctx) {
          final s = ctx.watch<AppState>();
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final d in const [1, 5, 10, 15, 20, 25, 28])
                AuChip(
                  label: '${tr('Day')} $d',
                  selected: s.startDay == d,
                  onTap: () {
                    s.setStartDay(d);
                    Navigator.of(ctx).pop();
                  },
                ),
            ]),
            const SizedBox(height: 12),
            Text('Budgets and monthly totals follow your pay cycle.',
                style: TextStyle(color: ctx.t.muted, fontSize: 13)),
          ]);
        },
      );
}

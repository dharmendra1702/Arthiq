import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/tx.dart';

/// Pick the language of the whole app. Each row shows the language in its own
/// script and how a common word looks in it.
class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text('Language', style: AppText.display(24)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 48),
        children: [
          for (final e in L10n.names.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _LanguageRow(
                name: e.value,
                sample: L10n.sample(e.key, 'Income'),
                selected: s.language == e.key,
                onTap: () {
                  HapticFeedback.selectionClick();
                  s.setLanguage(e.key);
                },
              ),
            ),
          const SizedBox(height: 6),
          Text('The whole app changes to this language.',
              style: TextStyle(color: t.muted, fontSize: 13.5)),
        ],
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({
    required this.name,
    required this.sample,
    required this.selected,
    required this.onTap,
  });
  final String name;
  final String sample;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    // Names and samples are shown as written, never run through translation.
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
              color: selected ? t.gold : t.line, width: selected ? 2 : 1),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(name,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 19)),
            ),
            Text(sample, style: TextStyle(color: t.muted, fontSize: 15)),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: selected
                  ? Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Icon(Icons.check_rounded, color: t.gold, size: 22),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

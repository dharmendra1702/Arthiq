import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'tx.dart';

/// A pill with a highlight that slides to the chosen option (System / Light /
/// Dark, Daily / Weekly / Monthly...). Labels are translated by [Text].
class AuSegmented<T> extends StatelessWidget {
  const AuSegmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  /// Value and label for each segment, in order.
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final n = options.length;
    final index = options.indexWhere((o) => o.$1 == value);
    final at = index < 0 ? 0 : index;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
          color: t.surface2, borderRadius: BorderRadius.circular(18)),
      child: Stack(
        children: [
          if (index >= 0)
            Positioned.fill(
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: Alignment(n == 1 ? 0 : -1 + 2 * at / (n - 1), 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / n,
                  child: Container(
                    height: 42,
                    decoration: BoxDecoration(
                      color: t.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: t.gold.withValues(alpha: 0.45)),
                    ),
                  ),
                ),
              ),
            ),
          Row(
            children: [
              for (final o in options)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (o.$1 == value) return;
                      HapticFeedback.selectionClick();
                      onChanged(o.$1);
                    },
                    child: SizedBox(
                      height: 42,
                      child: Center(
                        child: Text(
                          o.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: o.$1 == value ? t.text : t.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/widgets.dart' as w show Text;

import '../l10n/strings.dart';

export '../l10n/strings.dart' show tr;

/// Drop-in replacement for Flutter's [Text]. Every piece of text in Arthiq goes
/// through here, so the chosen language is applied in one place and nothing is
/// left in English by accident. Text that has no translation (a name the person
/// typed, a number) is shown as it is.
class Text extends StatelessWidget {
  const Text(
    this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  });

  final String data;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;
  final Color? selectionColor;

  @override
  Widget build(BuildContext context) {
    // Reading the locale makes this text rebuild when the language changes,
    // even if the widget itself is const.
    Localizations.maybeLocaleOf(context);
    return w.Text(
        tr(data),
        style: style,
        strutStyle: strutStyle,
        textAlign: textAlign,
        textDirection: textDirection,
        softWrap: softWrap,
        overflow: overflow,
        textScaler: textScaler,
        maxLines: maxLines,
        semanticsLabel: semanticsLabel,
        textWidthBasis: textWidthBasis,
        textHeightBehavior: textHeightBehavior,
        selectionColor: selectionColor,
      );
  }
}

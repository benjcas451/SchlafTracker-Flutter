import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/mh_theme.dart';

/// Die Liniensymbole der App, Namen wie im Design Guide
/// (`native/icons/svg/<name>.svg`). Jedes hier genannte Symbol liegt unter
/// `assets/icons/`; ein Test hält beide Seiten gleich.
abstract final class MhSymbole {
  static const String alert = 'alert';
  static const String back = 'back';
  static const String calendar = 'calendar';
  static const String chart = 'chart';
  static const String check = 'check';
  static const String chevronDown = 'chevron-down';
  static const String chevronRight = 'chevron-right';
  static const String chevronUp = 'chevron-up';
  static const String clock = 'clock';
  static const String close = 'close';
  static const String cloud = 'cloud';
  static const String cloudOff = 'cloud-off';
  static const String download = 'download';
  static const String edit = 'edit';
  static const String eye = 'eye';
  static const String eyeOff = 'eye-off';
  static const String file = 'file';
  static const String info = 'info';
  static const String list = 'list';
  static const String minus = 'minus';
  static const String plus = 'plus';
  static const String refresh = 'refresh';
  static const String sleep = 'sleep';
  static const String sliders = 'sliders';
  static const String sun = 'sun';
  static const String trash = 'trash';
  static const String undo = 'undo';
  static const String upload = 'upload';

  static const List<String> alle = <String>[
    alert,
    back,
    calendar,
    chart,
    check,
    chevronDown,
    chevronRight,
    chevronUp,
    clock,
    close,
    cloud,
    cloudOff,
    download,
    edit,
    eye,
    eyeOff,
    file,
    info,
    list,
    minus,
    plus,
    refresh,
    sleep,
    sliders,
    sun,
    trash,
    undo,
    upload,
  ];

  static String pfad(String name) => 'assets/icons/$name.svg';
}

/// Liniensymbol (24er-Raster, Strich 1,5), eingefärbt über das Theme: Ohne
/// [farbe] gilt die Farbe des umgebenden Knopfes, sonst die Textfarbe.
///
/// Ohne [beschreibung] ist das Symbol Schmuck und für Vorleseprogramme
/// unsichtbar.
class MhSymbol extends StatelessWidget {
  const MhSymbol(
    this.name, {
    super.key,
    this.groesse = Mh.symbol,
    this.farbe,
    this.beschreibung,
  });

  final String name;

  /// Größe bei normaler Schrift. Mit größerer Schrift wächst das Symbol mit,
  /// höchstens auf das 1,5-Fache (wie in den Schwester-Apps).
  final double groesse;
  final Color? farbe;
  final String? beschreibung;

  static const double _groessterFaktor = 1.5;

  @override
  Widget build(BuildContext context) {
    final Color ton = farbe ?? IconTheme.of(context).color ?? context.mh.text;
    final double mass =
        groesse *
        MediaQuery.textScalerOf(context).scale(1).clamp(1, _groessterFaktor);
    return SvgPicture.asset(
      MhSymbole.pfad(name),
      width: mass,
      height: mass,
      colorFilter: ColorFilter.mode(ton, BlendMode.srcIn),
      semanticsLabel: beschreibung,
      excludeFromSemantics: beschreibung == null,
      // Bis das Symbol geladen ist, bleibt sein Platz frei.
      placeholderBuilder: (_) => SizedBox.square(dimension: mass),
    );
  }
}

/// Symbol-Knopf: 48 × 48 Tippfläche, ohne Rahmen. Die [beschreibung] ist
/// Pflicht; Vorleseprogramme lesen sie vor, und sie erscheint als Hinweis.
class MhSymbolKnopf extends StatelessWidget {
  const MhSymbolKnopf(
    this.symbol, {
    super.key,
    required this.beschreibung,
    required this.onPressed,
    this.farbe,
    this.rahmen = false,
  });

  final String symbol;
  final String beschreibung;
  final VoidCallback? onPressed;
  final Color? farbe;

  /// Mit Haarlinie wie ein Nebenknopf (Minus und Plus am Zähler).
  final bool rahmen;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    return IconButton(
      onPressed: onPressed,
      tooltip: beschreibung,
      icon: MhSymbol(symbol),
      style: IconButton.styleFrom(
        foregroundColor: farbe ?? f.textSecondary,
        disabledForegroundColor: f.textDisabled,
        minimumSize: const Size.square(Mh.touch),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Mh.radiusMd),
          side: rahmen
              ? BorderSide(color: onPressed == null ? f.border : f.borderStrong)
              : BorderSide.none,
        ),
      ),
    );
  }
}

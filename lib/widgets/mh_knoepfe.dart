import 'package:material_ui/material_ui.dart';

import '../theme/mh_theme.dart';
import 'mh_symbol.dart';

/// Maße eines Knopfes: sichtbare Mindesthöhe und Innenabstand. Die Tippfläche
/// ist immer mindestens [Mh.touch] hoch.
enum MhKnopfGroesse {
  /// 36 hoch (sichtbar), für Nebenaktionen in Zeilen.
  klein(Mh.knopfKlein, Mh.abstand3),

  /// 48 hoch.
  normal(Mh.touch, Mh.abstand4),

  /// 60 hoch: der große Knopf der Startseite.
  gross(60, Mh.abstand5);

  const MhKnopfGroesse(this.hoehe, this.innen);

  final double hoehe;
  final double innen;
}

ButtonStyle _masse(MhKnopfGroesse groesse, bool voll) => ButtonStyle(
  minimumSize: WidgetStatePropertyAll<Size>(
    Size(voll ? double.infinity : 0, groesse.hoehe),
  ),
  padding: WidgetStatePropertyAll<EdgeInsets>(
    EdgeInsets.symmetric(horizontal: groesse.innen, vertical: Mh.abstand2),
  ),
  tapTargetSize: MaterialTapTargetSize.padded,
  visualDensity: VisualDensity.standard,
);

/// Symbol und Text eines Knopfes. Der Text bricht um, statt abgeschnitten zu
/// werden (große Schrift).
class _KnopfInhalt extends StatelessWidget {
  const _KnopfInhalt(this.text, this.symbol, this.groesse);

  final String text;
  final String? symbol;
  final MhKnopfGroesse groesse;

  @override
  Widget build(BuildContext context) {
    final Text beschriftung = Text(
      text,
      textAlign: TextAlign.center,
      style: groesse == MhKnopfGroesse.gross
          ? MhTypo.knopf.copyWith(fontSize: 17)
          : null,
    );
    final String? s = symbol;
    if (s == null) return beschriftung;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        MhSymbol(
          s,
          groesse: groesse == MhKnopfGroesse.klein ? Mh.symbolKlein : Mh.symbol,
        ),
        const SizedBox(width: Mh.abstand2),
        Flexible(child: beschriftung),
      ],
    );
  }
}

/// Die eine Hauptaktion einer Ansicht: Fläche in `primary`.
class MhHauptKnopf extends StatelessWidget {
  const MhHauptKnopf(
    this.text, {
    super.key,
    required this.onPressed,
    this.symbol,
    this.groesse = MhKnopfGroesse.normal,
    this.voll = false,
  });

  final String text;

  /// `null` sperrt den Knopf.
  final VoidCallback? onPressed;
  final String? symbol;
  final MhKnopfGroesse groesse;

  /// Volle Breite.
  final bool voll;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: _masse(groesse, voll),
    child: _KnopfInhalt(text, symbol, groesse),
  );
}

/// Nebenaktion: durchsichtig mit Haarlinie.
class MhNebenKnopf extends StatelessWidget {
  const MhNebenKnopf(
    this.text, {
    super.key,
    required this.onPressed,
    this.symbol,
    this.groesse = MhKnopfGroesse.normal,
    this.voll = false,
  });

  final String text;
  final VoidCallback? onPressed;
  final String? symbol;
  final MhKnopfGroesse groesse;
  final bool voll;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    return OutlinedButton(
      onPressed: onPressed,
      style: _masse(groesse, voll).copyWith(
        side: WidgetStatePropertyAll<BorderSide>(
          BorderSide(color: onPressed == null ? f.border : f.borderStrong),
        ),
      ),
      child: _KnopfInhalt(text, symbol, groesse),
    );
  }
}

/// Leise Aktion: nur Schrift in der Linkfarbe.
class MhTextKnopf extends StatelessWidget {
  const MhTextKnopf(
    this.text, {
    super.key,
    required this.onPressed,
    this.symbol,
    this.groesse = MhKnopfGroesse.normal,
    this.farbe,
  });

  final String text;
  final VoidCallback? onPressed;
  final String? symbol;
  final MhKnopfGroesse groesse;
  final Color? farbe;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: _masse(groesse, false).copyWith(
      padding: const WidgetStatePropertyAll<EdgeInsets>(
        EdgeInsets.symmetric(horizontal: Mh.abstand3, vertical: Mh.abstand2),
      ),
      foregroundColor: farbe == null
          ? null
          : WidgetStateProperty.resolveWith(
              (Set<WidgetState> lage) => lage.contains(WidgetState.disabled)
                  ? context.mh.textDisabled
                  : farbe,
            ),
    ),
    child: _KnopfInhalt(text, symbol, groesse),
  );
}

/// Löschen und Rückgängig: nur rote Schrift.
class MhLoeschenKnopf extends StatelessWidget {
  const MhLoeschenKnopf(
    this.text, {
    super.key,
    required this.onPressed,
    this.symbol,
    this.groesse = MhKnopfGroesse.normal,
  });

  final String text;
  final VoidCallback? onPressed;
  final String? symbol;
  final MhKnopfGroesse groesse;

  @override
  Widget build(BuildContext context) => MhTextKnopf(
    text,
    onPressed: onPressed,
    symbol: symbol,
    groesse: groesse,
    farbe: context.mh.danger,
  );
}

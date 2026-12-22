import 'package:material_ui/material_ui.dart';

import '../theme/mh_theme.dart';
import 'mh_symbol.dart';

/// Kopf einer Ansicht wie in den Schwester-Apps: oben „‹ Zurück“ und die
/// Symbol-Knöpfe, darunter der Titel (H1, linksbündig). Ohne Zurück-Ziel
/// stehen die Symbole neben dem Titel; bei großer Schrift rücken sie in eine
/// eigene Zeile darüber, damit der Titel Platz hat.
///
/// Gehört an den Anfang einer Spalte innerhalb von `SafeArea`.
class MhKopf extends StatelessWidget {
  const MhKopf({
    super.key,
    required this.titel,
    this.onZurueck,
    this.zurueckText = 'Zurück',
    this.untertitel,
    this.symbole = const <Widget>[],
  });

  final String titel;

  /// Gesetzt: Die Ansicht ist eine Unterseite und zeigt „‹ Zurück“.
  final VoidCallback? onZurueck;
  final String zurueckText;
  final String? untertitel;

  /// Symbol-Knöpfe rechts (Aktualisieren, Einstellungen).
  final List<Widget> symbole;

  /// Ab dieser Schriftgröße stehen die Symbole über dem Titel.
  static const double _grosseSchrift = 1.3;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final bool gross =
        MediaQuery.textScalerOf(context).scale(1) > _grosseSchrift;
    final bool symbolzeile = onZurueck != null || (gross && symbole.isNotEmpty);

    final Widget ueberschrift = Semantics(
      header: true,
      // Der Titel wächst mit, aber nicht über das Anderthalbfache: Er ist
      // schon groß, und so bleibt er auf schmalen Geräten lesbar.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.5,
        child: Text(titel, style: MhTypo.h1.copyWith(color: f.textStrong)),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Mh.rand),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (symbolzeile)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                children: <Widget>[
                  if (onZurueck != null)
                    Flexible(child: MhZurueck(zurueckText, onZurueck!)),
                  const Spacer(),
                  ...symbole,
                ],
              ),
            )
          else
            const SizedBox(height: Mh.abstand2),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Mh.touch),
            child: Row(
              children: <Widget>[
                Expanded(child: ueberschrift),
                if (!symbolzeile) ...symbole,
              ],
            ),
          ),
          if (untertitel != null)
            Text(
              untertitel!,
              style: MhTypo.small.copyWith(color: f.textSecondary),
            ),
          const SizedBox(height: Mh.abstand3),
        ],
      ),
    );
  }
}

/// „‹ Zurück“ als Link in Minze.
class MhZurueck extends StatelessWidget {
  const MhZurueck(this.text, this.onPressed, {super.key});

  final String text;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      minimumSize: const Size(0, Mh.touch),
      padding: const EdgeInsets.only(right: Mh.abstand2),
      tapTargetSize: MaterialTapTargetSize.padded,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const MhSymbol(MhSymbole.back),
        const SizedBox(width: 2),
        Flexible(child: Text(text)),
      ],
    ),
  );
}

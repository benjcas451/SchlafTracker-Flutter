import 'package:material_ui/material_ui.dart';

import '../theme/mh_theme.dart';
import 'mh_symbol.dart';

/// Zähler mit Minus und Plus, zum Beispiel für die Unterbrechungen eines
/// Schlafs. Minus ist bei [min] gesperrt, Plus bei [max]; ohne [onAenderung]
/// sind beide gesperrt (es läuft gerade ein Speichern).
///
/// Reicht der Platz nicht (große Schrift), rücken Minus, Zahl und Plus unter
/// den Namen.
class MhZaehler extends StatelessWidget {
  const MhZaehler({
    super.key,
    required this.name,
    required this.wert,
    required this.onAenderung,
    this.min = 0,
    this.max = 20,
    this.rahmen = true,
  });

  final String name;
  final int wert;

  /// Bekommt den Schritt: 1 (Plus) oder -1 (Minus).
  final ValueChanged<int>? onAenderung;
  final int min;
  final int max;

  /// Eigene Fläche mit Haarlinie (Startseite); ohne für Formulare.
  final bool rahmen;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final ValueChanged<int>? tun = onAenderung;

    final Widget bedienung = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        MhSymbolKnopf(
          MhSymbole.minus,
          beschreibung: '$name: eine weniger',
          onPressed: tun == null || wert <= min ? null : () => tun(-1),
          farbe: f.textStrong,
          rahmen: true,
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44),
          child: Semantics(
            label: name,
            value: '$wert',
            child: ExcludeSemantics(
              child: Text(
                '$wert',
                textAlign: TextAlign.center,
                style: MhTypo.h2.copyWith(
                  color: f.textStrong,
                  fontFeatures: mhTabellenziffern,
                ),
              ),
            ),
          ),
        ),
        MhSymbolKnopf(
          MhSymbole.plus,
          beschreibung: '$name: eine mehr',
          onPressed: tun == null || wert >= max ? null : () => tun(1),
          farbe: f.primary,
          rahmen: true,
        ),
      ],
    );

    final Widget zeile = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Mh.abstand2,
            children: <Widget>[
              ExcludeSemantics(
                child: Text(
                  name,
                  style: MhTypo.bodyMittel.copyWith(color: f.textStrong),
                ),
              ),
              bedienung,
            ],
          ),
        ),
      ),
    );

    if (!rahmen) return zeile;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: f.surface,
        border: Border.all(color: f.border),
        borderRadius: BorderRadius.circular(Mh.radiusMd),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: Mh.abstand4,
          end: Mh.abstand1,
          top: Mh.abstand1,
          bottom: Mh.abstand1,
        ),
        child: zeile,
      ),
    );
  }
}

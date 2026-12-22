import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../widgets/mh.dart';

/// Reiter „Verlauf“ der Startseite.
///
/// **Platzhalter:** Die Diagramme (7 T, 30 T, 6 M, 1 J) baut ein späterer
/// Schritt an dieser Stelle. Angebunden ist schon alles, was er braucht:
///
/// * Die Startseite zeigt dieses Widget im Reiter „Verlauf“, unter Kopf und
///   Umschalter, mit dem ganzen restlichen Platz (`Expanded`). Es scrollt
///   selbst.
/// * [AppState] kommt über `provider`: `state.verlauf(zeitraum)` liefert die
///   gelesene Antwort nach dem Verlauf-Vertrag oder wirft `SchlafFehler` mit
///   einem Text zum Anzeigen; `state.verlaufIstBeispiel` sagt, ob es
///   Beispieldaten sind (Betriebsart „Lokal“).
/// * Farben der Reihen: `context.mh.daten('data-3')`.
/// * [neuLaden] zählt hoch, wenn im Kopf „Aktualisieren“ getippt wird,
///   während dieser Reiter offen ist.
class VerlaufScreen extends StatelessWidget {
  const VerlaufScreen({super.key, this.neuLaden = 0});

  /// Ändert sich mit jedem Tipp auf „Aktualisieren“.
  final int neuLaden;

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final MhFarben f = context.mh;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Mh.rand,
        Mh.abstand2,
        Mh.rand,
        Mh.abstand8,
      ),
      children: <Widget>[
        if (state.verlaufIstBeispiel)
          const MhHinweis(
            'In der Betriebsart „Lokal“ zeigt der Verlauf Beispieldaten. '
            'Echte Diagramme rechnet ein Server.',
          ),
        const SizedBox(height: Mh.abstand8),
        Center(
          child: MhSymbol(MhSymbole.chart, groesse: 32, farbe: f.textTertiary),
        ),
        const MhLeer('Die Diagramme des Verlaufs sind noch in Arbeit.'),
      ],
    );
  }
}

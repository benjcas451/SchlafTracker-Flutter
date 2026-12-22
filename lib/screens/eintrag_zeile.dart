import 'package:material_ui/material_ui.dart';

import '../models/eintrag.dart';
import '../util/berlin_zeit.dart';
import '../util/dauer_text.dart';
import '../widgets/mh.dart';

/// Ein Schlaf in der Liste „Letzte Einträge“: Tag und Zeitspanne, Nacht oder
/// Tag mit Dauer, Zähler als Marken, Notiz. Rechts der Stift zum Bearbeiten;
/// am neuesten beendeten Eintrag darunter „Schläft weiter“.
class EintragZeile extends StatelessWidget {
  const EintragZeile({
    super.key,
    required this.eintrag,
    required this.onBearbeiten,
    this.onWeiter,
    this.zeigtWeiter = false,
    this.minutenBisher,
  });

  final Eintrag eintrag;
  final VoidCallback? onBearbeiten;

  /// „Schläft weiter“ steht nur am neuesten beendeten Eintrag.
  final bool zeigtWeiter;
  final VoidCallback? onWeiter;

  /// Läuft der Schlaf: die Minuten bis jetzt, damit die Dauer mitläuft.
  final int? minutenBisher;

  /// `Mo., 21.12. · 20:05–06:40`, beim laufenden Schlaf `… · 20:05–läuft`.
  static String zeitspanne(Eintrag e) {
    final DateTime? ende = e.ende;
    return '${berlinTagKurz(e.beginn)} · ${berlinUhrzeit(e.beginn)}–'
        '${ende == null ? 'läuft' : berlinUhrzeit(ende)}';
  }

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final Eintrag e = eintrag;
    final int minuten = e.laeuft
        ? (minutenBisher ?? e.dauerMinuten)
        : e.dauerMinuten;
    final String? notiz = e.notiz;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Mh.abstand3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  zeitspanne(e),
                  style: MhTypo.bodyMittel.copyWith(
                    color: f.textStrong,
                    fontFeatures: mhTabellenziffern,
                  ),
                ),
                Text(
                  '${e.art.anzeige} · ${dauerText(minuten)}'
                  '${e.laeuft ? ' bisher' : ''}',
                  style: MhTypo.small.copyWith(color: f.textSecondary),
                ),
                if (e.unterbrechungen > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final Grund g in Grund.values)
                          if (e.zaehler(g) > 0)
                            MhMarke('${e.zaehler(g)}× ${g.anzeige}'),
                      ],
                    ),
                  ),
                if (notiz != null)
                  Padding(
                    padding: const EdgeInsets.only(top: Mh.abstand1),
                    child: Text(
                      notiz,
                      style: MhTypo.small.copyWith(color: f.text),
                    ),
                  ),
                if (zeigtWeiter)
                  Padding(
                    padding: const EdgeInsets.only(top: Mh.abstand1),
                    child: MhNebenKnopf(
                      'Schläft weiter',
                      groesse: MhKnopfGroesse.klein,
                      onPressed: onWeiter,
                    ),
                  ),
              ],
            ),
          ),
          MhSymbolKnopf(
            MhSymbole.edit,
            beschreibung: 'Bearbeiten',
            onPressed: onBearbeiten,
          ),
        ],
      ),
    );
  }
}

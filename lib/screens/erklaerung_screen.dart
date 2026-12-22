import 'package:material_ui/material_ui.dart';

import '../texte/erklaerung.dart';
import '../widgets/mh.dart';

/// Erklärtext der Einstellungen („Aufbau API“, „Aufbau Datenbank“): eine
/// scrollbare Seite, deren Text sich markieren und kopieren lässt. Beispiele
/// und Befehle stehen in einer Schrift fester Breite.
class ErklaerungScreen extends StatelessWidget {
  const ErklaerungScreen({
    super.key,
    required this.titel,
    required this.abschnitte,
  });

  final String titel;
  final List<ErklaerAbschnitt> abschnitte;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Mh.breiteApp),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                MhKopf(
                  titel: titel,
                  onZurueck: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: SelectionArea(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        Mh.rand,
                        0,
                        Mh.rand,
                        Mh.abstand8,
                      ),
                      children: <Widget>[
                        for (final ErklaerAbschnitt a
                            in abschnitte) ...<Widget>[
                          if (a.titel != null)
                            Padding(
                              padding: const EdgeInsets.only(
                                top: Mh.abstand6,
                                bottom: Mh.abstand2,
                              ),
                              child: Semantics(
                                header: true,
                                child: Text(
                                  a.titel!,
                                  style: MhTypo.h3.copyWith(
                                    color: f.textStrong,
                                  ),
                                ),
                              ),
                            ),
                          for (final ErklaerAbsatz p in a.absaetze)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: Mh.abstand3,
                              ),
                              child: p.istCode
                                  ? _Code(p.text)
                                  : Text(
                                      p.text,
                                      style: MhTypo.small.copyWith(
                                        color: f.text,
                                      ),
                                    ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Beispiel oder Befehl: feste Breite auf leicht abgesetztem Grund. Die
/// Zeilen brechen nicht um, damit Spalten untereinander bleiben; was nicht
/// passt, lässt sich zur Seite schieben.
class _Code extends StatelessWidget {
  const _Code(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: f.surfaceSubtle,
        border: Border.all(color: f.border),
        borderRadius: BorderRadius.circular(Mh.radiusMd),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(Mh.abstand3),
        child: Text(
          text,
          softWrap: false,
          style: MhTypo.mono.copyWith(color: f.text),
        ),
      ),
    );
  }
}

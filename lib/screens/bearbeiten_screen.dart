import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/eintrag.dart';
import '../services/regeln.dart';
import '../state/app_state.dart';
import '../util/berlin_zeit.dart';
import '../widgets/mh.dart';
import 'app_uhr.dart';

/// Wählt einen Tag. [start] und [letzter] sind Kalendertage (Berliner Zeit).
typedef DatumWahl = Future<DateTime?> Function(
  BuildContext context,
  DateTime start,
  DateTime letzter,
);

/// Wählt eine Uhrzeit.
typedef ZeitWahl = Future<TimeOfDay?> Function(
  BuildContext context,
  TimeOfDay start,
);

Future<DateTime?> _datumDialog(
  BuildContext context,
  DateTime start,
  DateTime letzter,
) => showDatePicker(
  context: context,
  initialDate: start,
  firstDate: DateTime(2000),
  lastDate: letzter,
);

Future<TimeOfDay?> _zeitDialog(BuildContext context, TimeOfDay start) =>
    showTimePicker(
      context: context,
      initialTime: start,
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );

const List<String> _wochentage = <String>[
  'Mo',
  'Di',
  'Mi',
  'Do',
  'Fr',
  'Sa',
  'So',
];

String _zwei(int wert) => wert.toString().padLeft(2, '0');

/// `Di., 01.12.2026` für eine Berliner Ortszeit.
String datumText(DateTime ort) =>
    '${_wochentage[ort.weekday - 1]}., ${_zwei(ort.day)}.${_zwei(ort.month)}.'
    '${ort.year}';

/// `20:05` für eine Berliner Ortszeit.
String uhrzeitText(DateTime ort) => '${_zwei(ort.hour)}:${_zwei(ort.minute)}';

/// „Schlaf nachtragen“ (ohne [eintrag]) und „Schlaf bearbeiten“: Beginn und
/// Ende mit Datum und Uhrzeit in Berliner Zeit, drei Zähler, Notiz; beim
/// Bearbeiten auch Löschen mit Rückfrage.
///
/// Beim laufenden Schlaf bleibt das Ende leer. Lehnt der Server (oder die
/// lokale Datenbank) ab, steht dessen Text im Dialog, zum Beispiel bei einer
/// Überschneidung. Schließt mit der Meldung für die Startseite
/// („Gespeichert“, „Gelöscht“) oder mit `null` (abgebrochen, nichts geändert).
class BearbeitenScreen extends StatefulWidget {
  const BearbeitenScreen({
    super.key,
    this.eintrag,
    this.datumWaehlen = _datumDialog,
    this.zeitWaehlen = _zeitDialog,
  });

  /// `null`: neuer Eintrag („Nachtragen“).
  final Eintrag? eintrag;

  /// Ersetzbar für Tests; sonst die Dialoge der Plattform.
  final DatumWahl datumWaehlen;
  final ZeitWahl zeitWaehlen;

  static const String zeitumstellung =
      'Diese Uhrzeit gibt es wegen der Zeitumstellung nicht eindeutig. '
      'Bitte eine andere Uhrzeit wählen.';

  @override
  State<BearbeitenScreen> createState() => _BearbeitenScreenState();
}

class _BearbeitenScreenState extends State<BearbeitenScreen> {
  /// Berliner Ortszeiten (Felder Jahr bis Minute tragen die Wanduhr).
  late DateTime _beginn;
  DateTime? _ende;
  late final Map<Grund, int> _zaehler;
  late final TextEditingController _notiz;
  String? _fehler;
  bool _beschaeftigt = false;

  Eintrag? get _alt => widget.eintrag;
  bool get _laeuft => _alt?.laeuft ?? false;

  DateTime get _jetztOrt => nachBerlin(aufMinute(AppUhr.von(context).jetzt));

  @override
  void initState() {
    super.initState();
    final Eintrag? e = _alt;
    final DateTime jetzt = _jetztOrt;
    if (e == null) {
      // Wie auf der Webseite: die letzte Stunde als Vorschlag.
      _beginn = jetzt.subtract(const Duration(hours: 1));
      _ende = jetzt;
    } else {
      _beginn = nachBerlin(e.beginn);
      _ende = e.ende == null ? null : nachBerlin(e.ende!);
    }
    _zaehler = <Grund, int>{
      for (final Grund g in Grund.values) g: e?.zaehler(g) ?? 0,
    };
    _notiz = TextEditingController(text: e?.notiz ?? '');
  }

  @override
  void dispose() {
    _notiz.dispose();
    super.dispose();
  }

  // ── Datum und Uhrzeit ──────────────────────────────────────────────────────

  Future<void> _datum({required bool ende}) async {
    final DateTime jetzt = _jetztOrt;
    final DateTime heute = DateTime(jetzt.year, jetzt.month, jetzt.day);
    final DateTime bisher = (ende ? _ende : _beginn) ?? jetzt;
    DateTime start = DateTime(bisher.year, bisher.month, bisher.day);
    if (start.isAfter(heute)) start = heute;
    final DateTime? tag = await widget.datumWaehlen(context, start, heute);
    if (tag == null || !mounted) return;
    _setze(
      ende: ende,
      wert: DateTime.utc(
        tag.year,
        tag.month,
        tag.day,
        bisher.hour,
        bisher.minute,
      ),
    );
  }

  Future<void> _uhrzeit({required bool ende}) async {
    final DateTime bisher = (ende ? _ende : _beginn) ?? _jetztOrt;
    final TimeOfDay? zeit = await widget.zeitWaehlen(
      context,
      TimeOfDay(hour: bisher.hour, minute: bisher.minute),
    );
    if (zeit == null || !mounted) return;
    _setze(
      ende: ende,
      wert: DateTime.utc(
        bisher.year,
        bisher.month,
        bisher.day,
        zeit.hour,
        zeit.minute,
      ),
    );
  }

  void _setze({required bool ende, required DateTime? wert}) => setState(() {
    if (ende) {
      _ende = wert;
    } else if (wert != null) {
      _beginn = wert;
    }
    _fehler = null;
  });

  // ── Speichern und Löschen ──────────────────────────────────────────────────

  Future<void> _speichern() async {
    final AppState state = context.read<AppState>();
    final Eintrag? alt = _alt;

    final DateTime? beginn = berlinNachUtc(_beginn, bisher: alt?.beginn);
    if (beginn == null) {
      return _zeige('Beginn: ${BearbeitenScreen.zeitumstellung}');
    }
    final DateTime? endeOrt = _ende;
    DateTime? ende;
    if (endeOrt != null) {
      ende = berlinNachUtc(endeOrt, bisher: alt?.ende);
      if (ende == null) {
        return _zeige('Ende: ${BearbeitenScreen.zeitumstellung}');
      }
    } else if (!_laeuft) {
      return _zeige('Bitte das Ende eintragen.');
    }
    final String text = _notiz.text.trim();
    final String? notiz = text.isEmpty ? null : text;

    setState(() {
      _beschaeftigt = true;
      _fehler = null;
    });
    final String? fehler;
    if (alt == null) {
      fehler = await state.nachtragen(
        EintragEingabe(
          beginn: beginn,
          ende: ende!,
          unterbrStillen: _zaehler[Grund.stillen],
          unterbrWindel: _zaehler[Grund.windel],
          unterbrSonstiges: _zaehler[Grund.sonstiges],
          notiz: notiz,
        ),
      );
    } else {
      // Nur was sich geändert hat, geht an den Server.
      int? geaendert(Grund g) =>
          _zaehler[g] == alt.zaehler(g) ? null : _zaehler[g];
      final EintragAenderung aenderung = EintragAenderung(
        beginn: beginn == alt.beginn ? null : beginn,
        ende: ende == alt.ende ? null : Wert<DateTime?>(ende),
        unterbrStillen: geaendert(Grund.stillen),
        unterbrWindel: geaendert(Grund.windel),
        unterbrSonstiges: geaendert(Grund.sonstiges),
        notiz: notiz == alt.notiz ? null : Wert<String?>(notiz),
      );
      if (aenderung.istLeer) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final bool nurEnde =
          alt.laeuft &&
          ende != null &&
          aenderung.beginn == null &&
          aenderung.unterbrStillen == null &&
          aenderung.unterbrWindel == null &&
          aenderung.unterbrSonstiges == null &&
          aenderung.notiz == null;
      // Nur das Ende des laufenden Schlafs: Das ist „Aufgewacht“ mit Uhrzeit
      // und lässt sich auch ohne Verbindung merken.
      fehler = nurEnde
          ? await state.endeEintragen(ende)
          : await state.bearbeiten(alt.id, aenderung);
    }
    if (!mounted) return;
    if (fehler == null) {
      Navigator.of(context).pop('Gespeichert');
    } else {
      setState(() {
        _beschaeftigt = false;
        _fehler = fehler;
      });
    }
  }

  void _zeige(String fehler) => setState(() => _fehler = fehler);

  Future<void> _loeschen() async {
    final Eintrag? alt = _alt;
    if (alt == null) return;
    final AppState state = context.read<AppState>();
    final bool ja = await mhRueckfrage(
      context,
      titel: 'Eintrag löschen',
      text: 'Diesen Eintrag wirklich löschen?',
      bestaetigen: 'Löschen',
      loeschen: true,
    );
    if (!ja || !mounted) return;
    setState(() {
      _beschaeftigt = true;
      _fehler = null;
    });
    final String? fehler = await state.loeschen(alt.id);
    if (!mounted) return;
    if (fehler == null) {
      Navigator.of(context).pop('Gelöscht');
    } else {
      setState(() {
        _beschaeftigt = false;
        _fehler = fehler;
      });
    }
  }

  // ── Aufbau ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final bool neu = _alt == null;
    final DateTime? ende = _ende;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Mh.breiteApp),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                MhKopf(
                  titel: neu ? 'Schlaf nachtragen' : 'Schlaf bearbeiten',
                  zurueckText: 'Abbrechen',
                  onZurueck: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      Mh.rand,
                      0,
                      Mh.rand,
                      Mh.abstand8,
                    ),
                    children: <Widget>[
                      MhFeld(
                        label: 'Beginn',
                        hinweis: 'Berliner Zeit',
                        child: _ZeitWahl(
                          name: 'Beginn',
                          wert: _beginn,
                          onDatum: () => _datum(ende: false),
                          onUhrzeit: () => _uhrzeit(ende: false),
                        ),
                      ),
                      const SizedBox(height: Mh.abstand5),
                      MhFeld(
                        label: 'Ende',
                        hinweis: _laeuft
                            ? 'Leer lassen, solange der Schlaf noch läuft.'
                            : null,
                        child: ende == null
                            ? Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: MhNebenKnopf(
                                  'Ende eintragen',
                                  symbol: MhSymbole.clock,
                                  onPressed: () =>
                                      _setze(ende: true, wert: _jetztOrt),
                                ),
                              )
                            : _ZeitWahl(
                                name: 'Ende',
                                wert: ende,
                                onDatum: () => _datum(ende: true),
                                onUhrzeit: () => _uhrzeit(ende: true),
                                onLeeren: _laeuft
                                    ? () => _setze(ende: true, wert: null)
                                    : null,
                              ),
                      ),
                      const MhGruppenLabel('Unterbrechungen'),
                      for (final Grund g in Grund.values)
                        MhZaehler(
                          name: g.anzeige,
                          wert: _zaehler[g] ?? 0,
                          max: zaehlerMax,
                          rahmen: false,
                          onAenderung: (int schritt) => setState(
                            () => _zaehler[g] = ((_zaehler[g] ?? 0) + schritt)
                                .clamp(0, zaehlerMax),
                          ),
                        ),
                      const SizedBox(height: Mh.abstand4),
                      MhTextFeld(
                        key: const Key('notiz'),
                        label: 'Notiz',
                        zusatz: 'freiwillig',
                        controller: _notiz,
                        maxLaenge: notizMax,
                        zeilen: 4,
                        eingabeAktion: TextInputAction.done,
                      ),
                      if (_fehler != null) ...<Widget>[
                        const SizedBox(height: Mh.abstand3),
                        MhHinweis(
                          _fehler!,
                          key: const Key('dialogfehler'),
                          art: MhHinweisArt.fehler,
                        ),
                      ],
                      const SizedBox(height: Mh.abstand5),
                      MhHauptKnopf(
                        'Speichern',
                        voll: true,
                        onPressed: _beschaeftigt ? null : _speichern,
                      ),
                      const SizedBox(height: Mh.abstand2),
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: neu
                              ? WrapAlignment.end
                              : WrapAlignment.spaceBetween,
                          children: <Widget>[
                            if (!neu)
                              MhLoeschenKnopf(
                                'Löschen',
                                symbol: MhSymbole.trash,
                                onPressed: _beschaeftigt ? null : _loeschen,
                              ),
                            MhTextKnopf(
                              'Abbrechen',
                              farbe: f.textStrong,
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),
                    ],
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

/// Datum und Uhrzeit als zwei Knöpfe, die die Auswahl der Plattform öffnen.
class _ZeitWahl extends StatelessWidget {
  const _ZeitWahl({
    required this.name,
    required this.wert,
    required this.onDatum,
    required this.onUhrzeit,
    this.onLeeren,
  });

  /// „Beginn“ oder „Ende“, für die Vorlesetexte.
  final String name;
  final DateTime wert;
  final VoidCallback onDatum;
  final VoidCallback onUhrzeit;
  final VoidCallback? onLeeren;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Mh.abstand2,
    runSpacing: Mh.abstand1,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: <Widget>[
      Semantics(
        label: '$name, Datum',
        child: MhNebenKnopf(
          datumText(wert),
          key: Key('$name-datum'),
          symbol: MhSymbole.calendar,
          onPressed: onDatum,
        ),
      ),
      Semantics(
        label: '$name, Uhrzeit',
        child: MhNebenKnopf(
          uhrzeitText(wert),
          key: Key('$name-uhrzeit'),
          symbol: MhSymbole.clock,
          onPressed: onUhrzeit,
        ),
      ),
      if (onLeeren != null)
        MhSymbolKnopf(
          MhSymbole.close,
          beschreibung: '$name leeren',
          onPressed: onLeeren,
        ),
    ],
  );
}

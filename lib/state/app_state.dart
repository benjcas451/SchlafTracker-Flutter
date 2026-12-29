import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show AppLifecycleState;

import 'package:flutter/foundation.dart';

import '../models/eintrag.dart';
import '../services/fehler.dart';
import '../services/lokal_service.dart';
import '../services/offline_service.dart';
import '../services/regeln.dart';
import '../services/schlaf_service.dart';
import '../services/service_factory.dart';
import '../services/verlauf_ablauf.dart';
import '../settings/app_settings.dart';
import '../util/dauer_text.dart';

/// Was die Startseite zeigt.
enum Zustand {
  /// Noch kein Stand geladen (erster Start, oder das Laden schlug fehl).
  unbekannt,

  /// Es läuft kein Schlaf: „Wach seit …“ und der Knopf „Schläft jetzt“.
  wach,

  /// Es läuft ein Schlaf: „Schläft seit …“, „Aufgewacht“ und die drei Zähler.
  schlaeft,

  /// Der Schlaf läuft seit über 24 Stunden: Hinweis mit „Ende eintragen“ und
  /// „Eintrag löschen“ statt „Aufgewacht“.
  ueberfaellig,
}

enum RueckgaengigArt { start, stop }

/// Der letzte Tipp auf „Schläft jetzt“ oder „Aufgewacht“, der sich
/// zurücknehmen lässt.
class Rueckgaengig {
  const Rueckgaengig(this.art, this.id);

  final RueckgaengigArt art;

  /// Der betroffene Eintrag.
  final int id;

  /// Text neben dem Knopf „Rückgängig“.
  String get hinweis =>
      art == RueckgaengigArt.start ? 'Schlaf begonnen' : 'Schlaf beendet';
}

/// Baut den Dienst zu den Einstellungen; in Tests ein nachgestellter.
typedef DienstBauer = SchlafService Function(
  AppSettings einstellungen, {
  required bool mitWarteschlange,
});

/// Zustand der App zwischen Einstellungen, Dienst und Oberfläche.
///
/// Alle Aktionen liefern `null` bei Erfolg, sonst den Fehlertext (beim Server
/// dessen eigener Text). Aktionen der Startseite legen den Text zusätzlich in
/// [fehler] ab; Aktionen aus Dialogen ([nachtragen], [bearbeiten],
/// [loeschen], [endeEintragen], [sicherungEinlesen]) geben ihn nur zurück,
/// damit der Dialog ihn selbst zeigen kann.
///
/// Der Dienst wird aus den Einstellungen gebaut und bei jeder Änderung, die
/// ihn betrifft, ersetzt; der Stand wird dann neu geladen.
class AppState extends ChangeNotifier {
  AppState(
    this.einstellungen, {
    DienstBauer? dienstBauen,
    DateTime Function()? jetzt,
    this.wiederholung = const Duration(seconds: 30),
  }) : _jetzt = jetzt ?? DateTime.now,
       _dienstBauen =
           dienstBauen ??
           ((AppSettings e, {required bool mitWarteschlange}) =>
               ServiceFactory.erzeugen(
                 e,
                 mitWarteschlange: mitWarteschlange,
                 jetzt: jetzt,
               )) {
    einstellungen.addListener(_einstellungenGeaendert);
  }

  /// So viele Einträge kommen je Seite der Liste.
  static const int seite = 30;

  final AppSettings einstellungen;

  /// Solange Tipps auf die Verbindung warten, versucht die App in diesem
  /// Abstand, sie nachzureichen. `null` schaltet das ab.
  final Duration? wiederholung;

  final DateTime Function() _jetzt;
  final DienstBauer _dienstBauen;

  SchlafService? _dienst;
  String _signatur = '';

  /// Zählt Dienstwechsel: Antworten eines alten Dienstes werden verworfen.
  int _generation = 0;

  Status? _status;
  List<Eintrag> _eintraege = const <Eintrag>[];
  bool _weitere = false;
  bool _laedt = false;
  int _offen = 0;
  bool _hauptknopf = false;
  String? _fehler;
  String? _meldung;
  bool _anmeldungNoetig = false;
  Rueckgaengig? _rueckgaengig;
  bool _entsorgt = false;
  Future<void> _kette = Future<void>.value();
  Timer? _zeitgeber;

  // ── Stand ──────────────────────────────────────────────────────────────────

  /// Letzter Stand (`action=status`); `null`, solange nichts geladen ist.
  Status? get status => _status;

  bool get geladen => _status != null;

  /// Einträge, neueste zuerst.
  List<Eintrag> get eintraege => _eintraege;

  /// Es gibt ältere Einträge ([aeltereAnzeigen]).
  bool get weitere => _weitere;

  /// Der Stand wird gerade geladen ([laden]).
  bool get laedt => _laedt;

  /// Es läuft eine Aktion oder ein Ladevorgang; Knöpfe solange sperren.
  bool get beschaeftigt => _offen > 0;

  DateTime get _uhr => _jetzt().toUtc();

  Zustand get zustand {
    final Status? s = _status;
    if (s == null) return Zustand.unbekannt;
    final Eintrag? e = s.eintrag;
    if (e == null) return Zustand.wach;
    // Die Uhr läuft weiter, auch wenn der Stand schon etwas älter ist.
    return e.ueberfaellig || istUeberfaellig(e.beginn, null, _uhr)
        ? Zustand.ueberfaellig
        : Zustand.schlaeft;
  }

  /// Der laufende Schlaf oder `null`.
  Eintrag? get laufender => _status?.eintrag;

  /// Ende des letzten Schlafs; `null`, wenn einer läuft oder es keinen gibt.
  DateTime? get wachSeit => _status?.wachSeit;

  Heute get heute => _status?.heute ?? Heute.leer;

  /// Minuten des laufenden Schlafs bis jetzt, höchstens 1440; sonst 0.
  /// Rechnet mit der Uhr, für die mitlaufende Anzeige „seit …“.
  int get schlafMinuten {
    final Eintrag? e = laufender;
    if (e == null) return 0;
    return math.min(maxDauer.inMinutes, minutenZwischen(e.beginn, _uhr));
  }

  /// Minuten seit [wachSeit] bis jetzt; `null`, wenn es kein „seit“ gibt.
  int? get wachMinuten {
    final DateTime? seit = wachSeit;
    return seit == null ? null : minutenZwischen(seit, _uhr);
  }

  /// Der neueste Eintrag, wenn er beendet ist und keiner läuft: An ihm steht
  /// „Schläft weiter“.
  Eintrag? get weiterschlafbar {
    final Status? s = _status;
    if (s == null || s.laeuft || _eintraege.isEmpty) return null;
    final Eintrag neuester = _eintraege.first;
    return neuester.ende == null ? null : neuester;
  }

  /// Der Tipp, der sich zurücknehmen lässt, oder `null`.
  Rueckgaengig? get rueckgaengig => _rueckgaengig;

  // ── Hinweise ───────────────────────────────────────────────────────────────

  /// Fehlertext zum Anzeigen (Laden und Aktionen der Startseite).
  String? get fehler => _fehler;

  /// Hinweis zum Anzeigen: „Aufgewacht nach …“, neu geladener Stand nach
  /// einem 409, verworfene Tipps aus der Warteschlange.
  String? get meldung => _meldung;

  /// 401 (oder unvollständige Einstellungen): Die Oberfläche bietet
  /// „Einstellungen öffnen“ an. Erlischt mit dem nächsten gelungenen Laden.
  bool get anmeldungNoetig => _anmeldungNoetig;

  bool get istLokal => einstellungen.istLokal;

  /// Der letzte Versuch scheiterte an der Verbindung (nur Server-Modus).
  bool get offline {
    final SchlafService? d = _dienst;
    return d is OfflineService && d.offline;
  }

  /// Zahl der Tipps, die auf die Verbindung warten: Hinweis „wartet auf
  /// Verbindung“.
  int get wartend {
    final SchlafService? d = _dienst;
    return d is OfflineService ? d.wartend : 0;
  }

  /// Im lokalen Modus zeigt der Verlauf mitgelieferte Beispieldaten.
  bool get verlaufIstBeispiel => istLokal;

  void fehlerGelesen() {
    if (_fehler == null) return;
    _fehler = null;
    _melde();
  }

  void meldungGelesen() {
    if (_meldung == null) return;
    _meldung = null;
    _melde();
  }

  void rueckgaengigVerwerfen() {
    if (_rueckgaengig == null) return;
    _rueckgaengig = null;
    _melde();
  }

  /// Fertig, sobald alle begonnenen Aktionen und Ladevorgänge durch sind.
  Future<void> get bereit async {
    Future<void> stand;
    do {
      stand = _kette;
      await stand;
    } while (!identical(stand, _kette));
  }

  // ── Dienst ─────────────────────────────────────────────────────────────────

  /// Der Dienst zu den aktuellen Einstellungen; entsteht beim ersten Zugriff.
  SchlafService get dienst {
    final SchlafService? bekannt = _dienst;
    if (bekannt != null) return bekannt;
    final SchlafService neu = _dienstBauen(
      einstellungen,
      mitWarteschlange: true,
    );
    if (neu is OfflineService) neu.addListener(_dienstMeldet);
    _signatur = einstellungen.signatur;
    return _dienst = neu;
  }

  void _dienstFreigeben() {
    final SchlafService? alt = _dienst;
    _dienst = null;
    _zeitgeber?.cancel();
    _zeitgeber = null;
    if (alt == null) return;
    if (alt is OfflineService) alt.removeListener(_dienstMeldet);
    alt.dispose();
  }

  void _einstellungenGeaendert() {
    if (_dienst == null || einstellungen.signatur == _signatur) return;
    // Andere Verbindung oder Betriebsart: Der alte Stand gilt nicht mehr.
    _generation++;
    _dienstFreigeben();
    _status = null;
    _eintraege = const <Eintrag>[];
    _weitere = false;
    _fehler = null;
    _meldung = null;
    _anmeldungNoetig = false;
    _rueckgaengig = null;
    _melde();
    unawaited(laden());
  }

  void _dienstMeldet() {
    _nachDienst();
    _melde();
  }

  /// Holt Meldungen der Warteschlange ab und hält den Zeitgeber für den
  /// erneuten Versuch am Laufen, solange etwas wartet.
  void _nachDienst() {
    final SchlafService? d = _dienst;
    if (d is! OfflineService) return;
    final List<String> neu = d.meldungenAbholen();
    if (neu.isNotEmpty) {
      _meldung = <String>[?_meldung, ...neu].join('\n');
    }
    final Duration? abstand = wiederholung;
    if (d.wartend > 0 && abstand != null && !_entsorgt) {
      _zeitgeber ??= Timer.periodic(abstand, (_) {
        // Kein Stau: Läuft noch etwas, wartet der nächste Versuch.
        if (_offen == 0) unawaited(_still());
      });
    } else {
      _zeitgeber?.cancel();
      _zeitgeber = null;
    }
  }

  void _melde() {
    if (!_entsorgt) notifyListeners();
  }

  /// Aktionen laufen nacheinander, damit schnelle Tipps sich nicht überholen.
  Future<T?> _nacheinander<T>(Future<T?> Function() tun) {
    _offen++;
    final Future<T?> lauf = _kette.then((_) async {
      try {
        return _entsorgt ? null : await tun();
      } finally {
        _offen--;
        _nachDienst();
        _melde();
      }
    });
    _kette = lauf.then<void>((_) {}, onError: (Object _) {});
    return lauf;
  }

  String _merke(SchlafFehler fehler, {required bool anzeigen}) {
    if (fehler.anmeldungNoetig) _anmeldungNoetig = true;
    if (anzeigen) _fehler = fehler.text;
    return fehler.text;
  }

  // ── Laden ──────────────────────────────────────────────────────────────────

  /// Holt Stand und Liste neu. Beim Öffnen der App und nach „Erneut versuchen“.
  Future<void> laden() => _nacheinander<void>(() async {
    _laedt = true;
    _fehler = null;
    _melde();
    try {
      await _standLaden();
    } finally {
      _laedt = false;
    }
  });

  /// Beim Zurückkehren in die App: Das andere Gerät kann getippt haben.
  Future<void> zurueckInApp() => laden();

  /// Für `WidgetsBindingObserver.didChangeAppLifecycleState`.
  void lebenszyklus(AppLifecycleState lage) {
    if (lage == AppLifecycleState.resumed) unawaited(zurueckInApp());
  }

  /// Holt Stand und Liste neu, ohne Ladeanzeige, und liefert `null` oder den
  /// Fehlertext: für die Uhr, die über das Handy nach dem Stand fragt.
  Future<String?> auffrischen() => _nacheinander<String>(() async {
    _fehler = null;
    await _standLaden();
    return _fehler;
  });

  /// Erneuter Versuch im Hintergrund, solange Tipps warten.
  Future<void> _still() =>
      _nacheinander<void>(() => _standLaden(fehlerBehalten: true));

  /// Lädt Status und Liste. [fehlerBehalten]: Ein schon gezeigter Fehler
  /// bleibt stehen, auch wenn das Laden gelingt oder selbst scheitert.
  Future<void> _standLaden({bool fehlerBehalten = false}) async {
    if (_entsorgt) return;
    final int generation = _generation;
    final SchlafService d = dienst;
    try {
      final Status status = await d.status();
      // Aufgeklappte ältere Einträge bleiben nach dem Neuladen sichtbar.
      final Liste liste = await d.liste(
        limit: _eintraege.length.clamp(seite, 200),
      );
      if (generation != _generation) return;
      _status = status;
      _eintraege = liste.eintraege;
      _weitere = liste.weitere;
      _anmeldungNoetig = false;
      _rueckgaengigAbgleichen();
    } on SchlafFehler catch (fehler) {
      if (generation != _generation) return;
      _merke(fehler, anzeigen: !fehlerBehalten || _fehler == null);
    }
  }

  /// Nach dem Laden: Gibt es den Eintrag noch, den „Rückgängig“ meint? Ein
  /// gemerkter Start hat nach dem Nachreichen die `id` des Servers; ein
  /// verworfener ist weg.
  void _rueckgaengigAbgleichen() {
    final Rueckgaengig? r = _rueckgaengig;
    if (r == null) return;
    final SchlafService? d = _dienst;
    final int id = d is OfflineService ? d.echteId(r.id) : r.id;
    final bool gibtEs = r.art == RueckgaengigArt.start
        ? _status?.eintrag?.id == id
        : _eintraege.any((Eintrag e) => e.id == id && e.ende != null);
    _rueckgaengig = gibtEs ? Rueckgaengig(r.art, id) : null;
  }

  // ── Aktionen der Startseite ────────────────────────────────────────────────

  /// Führt eine Aktion der Startseite aus und lädt danach neu. Ein 409 heißt
  /// meist, dass das andere Gerät schon getippt hat: Dann wird der Stand neu
  /// geladen und als [meldung] gesagt, statt nur einen Fehler zu zeigen.
  Future<String?> _startseite(
    Future<void> Function(SchlafService d) tun, {
    bool neuLaden = true,
  }) => _nacheinander<String>(() async {
    _fehler = null;
    try {
      await tun(dienst);
      if (neuLaden) await _standLaden();
      return null;
    } on SchlafFehler catch (fehler) {
      if (fehler.istKonflikt) {
        _meldung = '${fehler.text} Der Stand wurde neu geladen.';
        await _standLaden();
        return null;
      }
      final String text = _merke(fehler, anzeigen: true);
      await _standLaden(fehlerBehalten: true);
      return text;
    }
  });

  /// „Schläft jetzt“ und „Aufgewacht“ zählen nicht doppelt, solange der
  /// erste Tipp noch läuft.
  Future<String?> _haupt(Future<void> Function(SchlafService d) tun) async {
    if (_hauptknopf) return null;
    _hauptknopf = true;
    try {
      return await _startseite(tun);
    } finally {
      _hauptknopf = false;
    }
  }

  /// „Schläft jetzt“: beginnt einen Schlaf. Danach lässt er sich mit
  /// [rueckgaengigMachen] wieder löschen.
  Future<String?> schlaeftJetzt() => _haupt((SchlafService d) async {
    final Eintrag e = await d.start();
    _rueckgaengig = Rueckgaengig(RueckgaengigArt.start, e.id);
  });

  /// „Aufgewacht“: beendet den laufenden Schlaf. Danach lässt er sich mit
  /// [rueckgaengigMachen] wieder öffnen.
  Future<String?> aufgewacht() => _haupt((SchlafService d) async {
    final Eintrag e = await d.stop();
    _rueckgaengig = Rueckgaengig(RueckgaengigArt.stop, e.id);
    _meldung = 'Aufgewacht nach ${dauerText(e.dauerMinuten)}';
  });

  /// Zähler am laufenden Schlaf: [schritt] 1 (plus) oder -1 (minus). Jeder
  /// Tipp speichert sofort; mehrere schnelle Tipps zählen alle.
  Future<String?> zaehler(Grund grund, int schritt) {
    if (laufender == null) return Future<String?>.value();
    return _startseite((SchlafService d) async {
      final Eintrag e = await d.unterbrechung(grund, schritt);
      final Status? s = _status;
      if (s != null && s.eintrag != null) {
        _status = Status(
          laeuft: true,
          eintrag: e,
          wachSeit: s.wachSeit,
          heute: s.heute,
        );
      }
      _eintraege = <Eintrag>[
        for (final Eintrag alt in _eintraege) alt.id == e.id ? e : alt,
      ];
    }, neuLaden: false);
  }

  /// „Rückgängig“: nach „Schläft jetzt“ den eben begonnenen Eintrag löschen,
  /// nach „Aufgewacht“ ihn wieder öffnen (`ende: null`).
  Future<String?> rueckgaengigMachen() {
    final Rueckgaengig? r = _rueckgaengig;
    if (r == null) return Future<String?>.value();
    return zuruecknehmen(r);
  }

  /// Nimmt genau diesen Tipp zurück, auch wenn [rueckgaengig] inzwischen
  /// einen anderen oder keinen mehr nennt. So trifft „Rückgängig“ auf der Uhr
  /// den Tipp, den sie selbst gezeigt hat.
  Future<String?> zuruecknehmen(Rueckgaengig r) {
    _rueckgaengig = null;
    return _startseite((SchlafService d) async {
      if (r.art == RueckgaengigArt.start) {
        await d.delete(r.id);
        _meldung = 'Zurückgenommen';
      } else {
        await d.update(r.id, const EintragAenderung.wiederOeffnen());
        _meldung = 'Schläft weiter';
      }
    });
  }

  /// „Schläft weiter“ am neuesten beendeten Eintrag ([weiterschlafbar]).
  Future<String?> schlaeftWeiter() {
    final Eintrag? e = weiterschlafbar;
    if (e == null) return Future<String?>.value();
    _rueckgaengig = null;
    return _startseite((SchlafService d) async {
      await d.update(e.id, const EintragAenderung.wiederOeffnen());
      _meldung = 'Schläft weiter';
    });
  }

  /// „Ältere anzeigen“: hängt die nächste Seite an die Liste.
  Future<String?> aeltereAnzeigen() {
    if (!_weitere || _eintraege.isEmpty) return Future<String?>.value();
    return _nacheinander<String>(() async {
      final int generation = _generation;
      try {
        final Liste liste = await dienst.liste(
          limit: seite,
          vor: _eintraege.last.id,
        );
        if (generation != _generation) return null;
        final Set<int> bekannt = <int>{
          for (final Eintrag e in _eintraege) e.id,
        };
        _eintraege = <Eintrag>[
          ..._eintraege,
          ...liste.eintraege.where((Eintrag e) => !bekannt.contains(e.id)),
        ];
        _weitere = liste.weitere;
        return null;
      } on SchlafFehler catch (fehler) {
        return _merke(fehler, anzeigen: true);
      }
    });
  }

  // ── Aktionen aus Dialogen ──────────────────────────────────────────────────

  /// Führt eine Aktion aus einem Dialog aus und lädt danach neu. Der
  /// Fehlertext wird nur zurückgegeben; der Dialog zeigt ihn selbst.
  Future<String?> _dialog(Future<void> Function(SchlafService d) tun) {
    _rueckgaengig = null;
    return _nacheinander<String>(() async {
      try {
        await tun(dienst);
        await _standLaden(fehlerBehalten: true);
        return null;
      } on SchlafFehler catch (fehler) {
        final String text = _merke(fehler, anzeigen: false);
        // Hat der Server abgelehnt, kann der gezeigte Stand veraltet sein.
        if (fehler.istAblehnung) await _standLaden(fehlerBehalten: true);
        return text;
      }
    });
  }

  /// Fertigen Schlaf nachtragen.
  Future<String?> nachtragen(EintragEingabe eingabe) =>
      _dialog((SchlafService d) => d.add(eingabe));

  /// Eintrag ändern; nur genannte Felder.
  Future<String?> bearbeiten(int id, EintragAenderung aenderung) =>
      _dialog((SchlafService d) => d.update(id, aenderung));

  /// Eintrag löschen (nach Rückfrage in der Oberfläche).
  Future<String?> loeschen(int id) =>
      _dialog((SchlafService d) => d.delete(id));

  /// Überfälliger Schlaf: das fehlende Ende eintragen.
  Future<String?> endeEintragen(DateTime ende) =>
      _dialog((SchlafService d) => d.stop(ende: ende));

  // ── Verlauf, Verbindung, Sicherung ─────────────────────────────────────────

  /// Lädt den Verlauf für `7t`, `30t`, `6m` oder `1j`.
  ///
  /// Betriebsart „Server“: die Antwort des Servers; sie wird je Verbindung
  /// und Zeitraum gemerkt. Ohne Verbindung kommt dieser letzte Stand mit
  /// seinem Zeitpunkt, oder ein Satz, wenn es keinen gibt. Betriebsart
  /// „Lokal“: die mitgelieferten Beispieldaten, als Beispiel gekennzeichnet.
  ///
  /// Wirft nicht; Fehler stehen als [VerlaufFehler] im Ergebnis.
  Future<VerlaufZustand> verlaufLaden(String zeitraum) async {
    final SchlafService d = dienst;
    if (istLokal) return ladeVerlaufBeispiel(() => d.verlauf(zeitraum));
    final VerlaufZustand zustand = await ladeVerlaufVomServer(
      schluessel: '${einstellungen.warteschlangenKennung}|$zeitraum',
      ablage: VerlaufSpeicher(einstellungen.prefs),
      abruf: () => d.verlauf(zeitraum),
      jetzt: _jetzt,
    );
    if (zustand is VerlaufFehler &&
        zustand.anmeldungNoetig &&
        !_anmeldungNoetig &&
        identical(d, _dienst)) {
      _anmeldungNoetig = true;
      _melde();
    }
    return zustand;
  }

  /// „Verbindung testen“ in den Einstellungen: ruft `status` mit den
  /// aktuellen Einstellungen, ohne Warteschlange. `null` heißt: Es klappt.
  Future<String?> verbindungTesten() async {
    if (istLokal) return null;
    final SchlafService probe = _dienstBauen(
      einstellungen,
      mitWarteschlange: false,
    );
    try {
      await probe.status();
      return null;
    } on SchlafFehler catch (fehler) {
      return fehler.text;
    } finally {
      probe.dispose();
    }
  }

  static const SchlafFehler _nurLokal = SchlafFehler.hinweis(
    'Eine Sicherung gibt es nur in der Betriebsart „Lokal“.',
  );

  LokalSicherung get _sicherung {
    final Object d = dienst;
    if (d is! LokalSicherung) throw _nurLokal;
    return d;
  }

  /// Lokaler Modus: alle Einträge als JSON-Text, zum Ablegen als Datei.
  /// Wirft [SchlafFehler] in der Betriebsart „Server“.
  Future<String> sicherungErstellen() async =>
      _sicherung.sicherungExportieren();

  /// Lokaler Modus: liest eine Sicherung ein und ersetzt damit den Bestand.
  Future<String?> sicherungEinlesen(String text) => _dialog((_) async {
    final int anzahl = await _sicherung.sicherungImportieren(text);
    _meldung =
        'Sicherung eingelesen: $anzahl ${anzahl == 1 ? 'Eintrag' : 'Einträge'}.';
  });

  // ── Ende ───────────────────────────────────────────────────────────────────

  @override
  void dispose() {
    _entsorgt = true;
    einstellungen.removeListener(_einstellungenGeaendert);
    _dienstFreigeben();
    super.dispose();
  }
}

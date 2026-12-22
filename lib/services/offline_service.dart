import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/eintrag.dart';
import '../util/berlin_zeit.dart';
import 'fehler.dart';
import 'regeln.dart';
import 'schlaf_service.dart';
import 'warteschlange.dart';

/// Warteschlange vor dem Server (Betriebsart „Server“).
///
/// * **Tipps ohne Verbindung:** „Schläft jetzt“, „Aufgewacht“, Zähler-Tipps
///   am laufenden Schlaf und das Löschen des eben begonnenen Schlafs werden
///   mit ihrer Uhrzeit gemerkt und später der Reihe nach nachgereicht.
///   Gemerkt wird nur, was den Server nachweislich nicht erreicht hat.
/// * **Erwarteter Stand:** Solange etwas wartet, liefern [status] und [liste]
///   den letzten Stand des Servers plus die gemerkten Tipps.
/// * **Ablehnung:** Lehnt der Server einen Tipp ab (400, 404, 409), wird er
///   verworfen; bei einem abgelehnten Start auch alles, was an diesem Schlaf
///   hing. Dazu gibt es eine Meldung ([meldungenAbholen]); danach gilt der
///   Stand des Servers.
/// * **Alles andere** (Nachtragen, Bearbeiten, Löschen älterer Einträge)
///   geht nur mit Verbindung.
class OfflineService extends ChangeNotifier implements SchlafService {
  OfflineService({
    required this._server,
    required this.kennung,
    required SharedPreferences prefs,
    DateTime Function()? jetzt,
  }) : _prefs = prefs,
       _jetzt = jetzt ?? DateTime.now,
       _schlange = Warteschlange(kennung, prefs);

  static const String standPraefix = 'schlaf.stand.';

  static const String nurMitVerbindung =
      'Das geht nur mit Verbindung zum Server. Bitte später noch einmal versuchen.';

  /// Unterscheidet Verbindungen: Anmeldeart und Adresse.
  final String kennung;

  final SchlafService _server;
  final SharedPreferences _prefs;
  final DateTime Function() _jetzt;
  final Warteschlange _schlange;

  bool _offline = false;
  bool _entsorgt = false;
  final List<String> _meldungen = <String>[];
  Future<void>? _lauf;

  /// Gemerkter Start (negative `id`) → `id` des Eintrags auf dem Server,
  /// sobald er nachgereicht ist. So trifft „Rückgängig“ auch danach.
  final Map<int, int> _echteIds = <int, int>{};

  DateTime get _uhr => _jetzt().toUtc();

  /// Die Schnittstelle hinter der Warteschlange.
  SchlafService get server => _server;

  /// Der letzte Versuch scheiterte an der Verbindung.
  bool get offline => _offline;

  /// Zahl der Tipps, die auf die Verbindung warten.
  int get wartend => _schlange.laenge;

  /// Meldungen über verworfene Tipps; jede wird genau einmal geliefert.
  List<String> meldungenAbholen() {
    final List<String> meldungen = List<String>.of(_meldungen);
    _meldungen.clear();
    return meldungen;
  }

  void _melden() {
    if (!_entsorgt) notifyListeners();
  }

  void _setzeOffline(bool wert) {
    if (_offline == wert) return;
    _offline = wert;
    _melden();
  }

  // ── Letzter Stand des Servers ──────────────────────────────────────────────

  String get _standSchluessel => '$standPraefix$kennung';

  /// Die zuletzt vom Server gelesene erste Seite der Liste, oder `null`.
  Liste? _stand() {
    final String? roh = _prefs.getString(_standSchluessel);
    if (roh == null) return null;
    try {
      final Object? inhalt = jsonDecode(roh);
      return inhalt is Map
          ? Liste.fromJson(inhalt.cast<String, dynamic>())
          : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> _standSchreiben(Liste liste) =>
      _prefs.setString(_standSchluessel, jsonEncode(liste.toJson()));

  /// Trägt die Antwort auf einen Schreibvorgang in den gemerkten Stand ein.
  Future<void> _merken(Eintrag eintrag) async {
    final Liste? stand = _stand();
    if (stand == null) return;
    final List<Eintrag> eintraege = <Eintrag>[
      eintrag,
      ...stand.eintraege.where((Eintrag e) => e.id != eintrag.id),
    ]..sort(_neuesteZuerst);
    await _standSchreiben(Liste(eintraege: eintraege, weitere: stand.weitere));
  }

  Future<void> _vergessen(int id) async {
    final Liste? stand = _stand();
    if (stand == null) return;
    await _standSchreiben(
      Liste(
        eintraege: stand.eintraege.where((Eintrag e) => e.id != id).toList(),
        weitere: stand.weitere,
      ),
    );
  }

  static int _neuesteZuerst(Eintrag a, Eintrag b) {
    final int nachBeginn = b.beginn.compareTo(a.beginn);
    return nachBeginn != 0 ? nachBeginn : b.id.compareTo(a.id);
  }

  // ── Erwarteter Stand: letzter Stand des Servers plus gemerkte Tipps ────────

  static Zeile _zeile(Eintrag e) => Zeile(
    id: e.id,
    beginn: e.beginn,
    ende: e.ende,
    unterbrStillen: e.unterbrStillen,
    unterbrWindel: e.unterbrWindel,
    unterbrSonstiges: e.unterbrSonstiges,
    notiz: e.notiz,
  );

  static int _laufend(List<Zeile> zeilen) =>
      zeilen.indexWhere((Zeile z) => z.ende == null);

  List<Zeile> _erwartet({List<Tipp>? tipps}) {
    final List<Zeile> zeilen = <Zeile>[
      for (final Eintrag e in _stand()?.eintraege ?? const <Eintrag>[])
        _zeile(e),
    ];
    for (final Tipp t in tipps ?? _schlange.tipps) {
      final int laufend = _laufend(zeilen);
      switch (t.art) {
        case TippArt.start:
          zeilen.add(Zeile(id: -t.nr, beginn: t.zeit, ende: null));
        case TippArt.stop:
          if (laufend >= 0) {
            zeilen[laufend] = zeilen[laufend].mit(
              ende: Wert<DateTime?>(t.zeit),
            );
          }
        case TippArt.unterbrechung:
          if (laufend >= 0) {
            final Zeile z = zeilen[laufend];
            final int neu = (z.zaehler(t.grund!) + t.schritt!).clamp(
              0,
              zaehlerMax,
            );
            zeilen[laufend] = z.mitZaehler(t.grund!, neu);
          }
        case TippArt.delete:
          zeilen.removeWhere((Zeile z) => z.id == t.id);
      }
    }
    return zeilen;
  }

  Liste _erwarteteListe(int limit) {
    final DateTime jetzt = _uhr;
    final List<Eintrag> eintraege = <Eintrag>[
      for (final Zeile z in _erwartet()) eintragAusZeile(z, jetzt),
    ]..sort(_neuesteZuerst);
    return Liste(
      eintraege: eintraege.take(limit.clamp(1, 200)).toList(),
      weitere: _stand()?.weitere ?? false,
    );
  }

  // ── Lesen ──────────────────────────────────────────────────────────────────

  @override
  Future<Status> status() async {
    if (!_schlange.istLeer) await nachreichen(fehlerMelden: true);
    if (!_schlange.istLeer) return statusAusZeilen(_erwartet(), _uhr);
    try {
      final Status status = await _server.status();
      _setzeOffline(false);
      return status;
    } on SchlafFehler catch (fehler) {
      if (!fehler.istNetzfehler) rethrow;
      _setzeOffline(true);
      if (_stand() == null) rethrow;
      return statusAusZeilen(_erwartet(), _uhr);
    }
  }

  @override
  Future<Liste> liste({int limit = 30, int? vor}) async {
    // Ältere Seiten kennt nur der Server; gemerkte Tipps betreffen sie nicht.
    if (vor != null) {
      return _vomServer(() => _server.liste(limit: limit, vor: vor));
    }
    if (!_schlange.istLeer) return _erwarteteListe(limit);
    try {
      final Liste liste = await _server.liste(limit: limit);
      _setzeOffline(false);
      await _standSchreiben(liste);
      return liste;
    } on SchlafFehler catch (fehler) {
      if (!fehler.istNetzfehler) rethrow;
      _setzeOffline(true);
      if (_stand() == null) rethrow;
      return _erwarteteListe(limit);
    }
  }

  @override
  Future<String> verlauf(String zeitraum) =>
      _vomServer(() => _server.verlauf(zeitraum));

  Future<T> _vomServer<T>(Future<T> Function() aufruf) async {
    try {
      final T ergebnis = await aufruf();
      _setzeOffline(false);
      return ergebnis;
    } on SchlafFehler catch (fehler) {
      if (fehler.istNetzfehler) _setzeOffline(true);
      rethrow;
    }
  }

  // ── Schreiben ──────────────────────────────────────────────────────────────

  /// Versucht den Aufruf am Server. Liefert `null`, wenn stattdessen gemerkt
  /// werden soll: Es warten schon Tipps (die Reihenfolge muss bleiben), oder
  /// der Server war nachweislich nicht erreichbar.
  Future<T?> _direkt<T extends Object>(Future<T> Function() aufruf) async {
    if (!_schlange.istLeer) await nachreichen(fehlerMelden: true);
    if (!_schlange.istLeer) return null;
    try {
      final T ergebnis = await aufruf();
      _setzeOffline(false);
      return ergebnis;
    } on SchlafFehler catch (fehler) {
      if (!fehler.istNetzfehler) rethrow;
      _setzeOffline(true);
      if (!fehler.nieGesendet) rethrow;
      return null;
    }
  }

  /// Für alles, was sich nicht merken lässt.
  Future<T> _nurMitVerbindung<T extends Object>(
    Future<T> Function() aufruf,
  ) async {
    final T? ergebnis;
    try {
      ergebnis = await _direkt(aufruf);
    } on SchlafFehler catch (fehler) {
      if (!fehler.istNetzfehler) rethrow;
      throw const SchlafFehler.netz(nurMitVerbindung);
    }
    if (ergebnis == null) {
      throw const SchlafFehler.netz(nurMitVerbindung, nieGesendet: true);
    }
    return ergebnis;
  }

  Future<Tipp> _anhaengen(
    TippArt art,
    DateTime zeit, {
    int? gruppe,
    Grund? grund,
    int? schritt,
    int? id,
  }) async {
    final Tipp tipp = await _schlange.anhaengen(
      art,
      zeit,
      gruppe: gruppe,
      grund: grund,
      schritt: schritt,
      id: id,
    );
    _melden();
    return tipp;
  }

  /// Gruppe des Schlafs mit dieser (erwarteten) `id`.
  static int _gruppe(Zeile zeile) => zeile.id < 0 ? -zeile.id : 0;

  @override
  Future<Eintrag> start({DateTime? beginn}) async {
    final DateTime jetzt = _uhr;
    final DateTime zeit = aufMinute(beginn ?? jetzt);
    final Eintrag? vomServer = await _direkt(
      () => _server.start(beginn: beginn),
    );
    if (vomServer != null) {
      await _merken(vomServer);
      return vomServer;
    }
    if (_laufend(_erwartet()) >= 0) {
      throw const SchlafFehler(Fehlertext.laeuftBereits, 409);
    }
    pruefeSpanne(zeit, null, jetzt);
    final Tipp tipp = await _anhaengen(TippArt.start, zeit);
    return eintragAusZeile(
      Zeile(id: -tipp.nr, beginn: zeit, ende: null),
      jetzt,
    );
  }

  @override
  Future<Eintrag> stop({DateTime? ende}) async {
    final DateTime jetzt = _uhr;
    final Eintrag? vomServer = await _direkt(() => _server.stop(ende: ende));
    if (vomServer != null) {
      await _merken(vomServer);
      return vomServer;
    }
    final List<Zeile> zeilen = _erwartet();
    final int laufend = _laufend(zeilen);
    if (laufend < 0) throw const SchlafFehler(Fehlertext.laeuftKeiner, 409);
    final Zeile zeile = zeilen[laufend];
    final DateTime zeit = aufMinute(ende ?? jetzt);
    if (ende == null) {
      if (istUeberfaellig(zeile.beginn, null, jetzt)) {
        throw const SchlafFehler(Fehlertext.ueberfaellig, 400);
      }
      if (!zeit.isAfter(zeile.beginn)) {
        throw const SchlafFehler(Fehlertext.geradeBegonnen, 400);
      }
    }
    pruefeSpanne(zeile.beginn, zeit, jetzt);
    await _anhaengen(TippArt.stop, zeit, gruppe: _gruppe(zeile));
    return eintragAusZeile(zeile.mit(ende: Wert<DateTime?>(zeit)), jetzt);
  }

  @override
  Future<Eintrag> unterbrechung(Grund grund, int schritt, {int? id}) async {
    final int? echteId = id == null ? null : _echteId(id);
    // Mit `id` an einem anderen als dem laufenden Schlaf: nur mit Verbindung.
    if (echteId != null && !_istLaufender(echteId)) {
      final int ziel = _nurEchte(echteId);
      return _nurMitVerbindung(() async {
        final Eintrag e = await _server.unterbrechung(grund, schritt, id: ziel);
        await _merken(e);
        return e;
      });
    }
    final Eintrag? vomServer = await _direkt(
      () => _server.unterbrechung(
        grund,
        schritt,
        id: echteId == null || echteId < 0 ? null : echteId,
      ),
    );
    if (vomServer != null) {
      await _merken(vomServer);
      return vomServer;
    }
    final List<Zeile> zeilen = _erwartet();
    final int laufend = _laufend(zeilen);
    if (laufend < 0) throw const SchlafFehler(Fehlertext.laeuftKeiner, 409);
    final Zeile zeile = zeilen[laufend];
    final int bisher = zeile.zaehler(grund);
    final int neu = zaehlerNachSchritt(bisher, schritt, grund);
    // Minus bei 0 ändert nichts und muss nicht nachgereicht werden.
    if (neu != bisher) {
      await _anhaengen(
        TippArt.unterbrechung,
        _uhr,
        gruppe: _gruppe(zeile),
        grund: grund,
        schritt: schritt,
      );
    }
    return eintragAusZeile(zeile.mitZaehler(grund, neu), _uhr);
  }

  @override
  Future<Eintrag> add(EintragEingabe eingabe) => _nurMitVerbindung(() async {
    final Eintrag e = await _server.add(eingabe);
    await _merken(e);
    return e;
  });

  @override
  Future<Eintrag> update(int id, EintragAenderung aenderung) async {
    final int echteId = _echteId(id);
    // Rückgängig nach „Aufgewacht“, solange der Stopp noch wartet: Der
    // gemerkte Stopp verschwindet, der Schlaf läuft wieder.
    final List<Tipp> tipps = _schlange.tipps;
    if (aenderung.oeffnetNurWieder &&
        tipps.isNotEmpty &&
        tipps.last.art == TippArt.stop) {
      final List<Zeile> davor = _erwartet(
        tipps: tipps.sublist(0, tipps.length - 1),
      );
      final int laufend = _laufend(davor);
      if (laufend >= 0 && davor[laufend].id == echteId) {
        await _schlange.entfernen((Tipp t) => t.nr == tipps.last.nr);
        _melden();
        return eintragAusZeile(davor[laufend], _uhr);
      }
    }
    final int ziel = _nurEchte(echteId);
    return _nurMitVerbindung(() async {
      final Eintrag e = await _server.update(ziel, aenderung);
      await _merken(e);
      return e;
    });
  }

  @override
  Future<void> delete(int id) async {
    final int echteId = _echteId(id);
    if (echteId < 0) {
      // Rückgängig nach „Schläft jetzt“, solange der Start noch wartet: Der
      // gemerkte Start verschwindet samt allem, was an ihm hing.
      await _schlange.entfernen((Tipp t) => t.gruppe == -echteId);
      _melden();
      return;
    }
    final bool? geloescht = await _direkt(() async {
      await _server.delete(echteId);
      return true;
    });
    if (geloescht ?? false) {
      await _vergessen(echteId);
      return;
    }
    // Ohne Verbindung lässt sich nur der eben begonnene Schlaf löschen.
    if (!_istLaufender(echteId)) {
      throw const SchlafFehler.netz(nurMitVerbindung, nieGesendet: true);
    }
    // Zähler-Tipps an diesem Schlaf sind damit hinfällig.
    await _schlange.entfernen(
      (Tipp t) => t.gruppe == 0 && t.art == TippArt.unterbrechung,
    );
    await _anhaengen(TippArt.delete, _uhr, gruppe: 0, id: echteId);
  }

  bool _istLaufender(int id) {
    final List<Zeile> zeilen = _erwartet();
    final int laufend = _laufend(zeilen);
    return laufend >= 0 && zeilen[laufend].id == id;
  }

  /// Die `id` auf dem Server, falls der gemerkte Start schon nachgereicht ist.
  int _echteId(int id) => _echteIds[id] ?? id;

  /// Ein Schlaf, der noch auf die Verbindung wartet, hat keine `id` auf dem
  /// Server und lässt sich dort nicht ansprechen.
  static int _nurEchte(int id) {
    if (id < 0) throw const SchlafFehler.netz(nurMitVerbindung);
    return id;
  }

  // ── Nachreichen ────────────────────────────────────────────────────────────

  /// Sendet die gemerkten Tipps der Reihe nach. Hört beim ersten Netzfehler
  /// auf (der Rest bleibt in seiner Reihenfolge). Abgelehnte Tipps werden
  /// verworfen und gemeldet. Bei anderen Fehlern (401, 500) bleiben die Tipps
  /// stehen; mit [fehlerMelden] wird der Fehler dann geworfen.
  Future<void> nachreichen({bool fehlerMelden = false}) async {
    final Future<void> lauf = _lauf ??= _nachreichen().whenComplete(() {
      _lauf = null;
    });
    try {
      await lauf;
    } on SchlafFehler {
      if (fehlerMelden) rethrow;
    }
  }

  Future<void> _nachreichen() async {
    try {
      while (!_schlange.istLeer) {
        final Tipp tipp = _schlange.tipps.first;
        try {
          await _senden(tipp);
          _offline = false;
        } on SchlafFehler catch (fehler) {
          if (fehler.istNetzfehler) {
            _offline = true;
            return;
          }
          if (!fehler.istAblehnung) rethrow;
          if (!await _schonAngekommen(tipp, fehler)) {
            await _verwerfen(tipp, fehler);
            continue;
          }
        }
        await _schlange.entfernen((Tipp t) => t.nr == tipp.nr);
      }
    } on SchlafFehler catch (fehler) {
      if (!fehler.istNetzfehler) rethrow;
      _offline = true;
    } finally {
      _melden();
    }
  }

  Future<void> _senden(Tipp tipp) async {
    switch (tipp.art) {
      case TippArt.start:
        final Eintrag e = await _server.start(beginn: tipp.zeit);
        _echteIds[-tipp.nr] = e.id;
        await _merken(e);
      case TippArt.stop:
        await _merken(await _server.stop(ende: tipp.zeit));
      case TippArt.unterbrechung:
        await _merken(await _server.unterbrechung(tipp.grund!, tipp.schritt!));
      case TippArt.delete:
        await _server.delete(tipp.id!);
        await _vergessen(tipp.id!);
    }
  }

  /// Ein 409 auf Start oder Stopp kann heißen, dass genau dieser Tipp schon
  /// auf dem Server ist: Die Antwort ging beim letzten Versuch verloren, oder
  /// das andere Gerät hat in derselben Minute getippt. Dann gilt er als
  /// angekommen und nichts wird verworfen.
  Future<bool> _schonAngekommen(Tipp tipp, SchlafFehler fehler) async {
    if (fehler.status != 409) return false;
    if (tipp.art != TippArt.start && tipp.art != TippArt.stop) return false;
    final Status status = await _server.status();
    if (tipp.art == TippArt.start) {
      final Eintrag? laufend = status.eintrag;
      if (laufend == null || laufend.beginn != tipp.zeit) return false;
      _echteIds[-tipp.nr] = laufend.id;
      return true;
    }
    return !status.laeuft && status.wachSeit == tipp.zeit;
  }

  Future<void> _verwerfen(Tipp tipp, SchlafFehler fehler) async {
    final List<Tipp> entfernt = await _schlange.entfernen(
      (Tipp t) =>
          t.nr == tipp.nr || (tipp.art == TippArt.start && t.gruppe == tipp.nr),
    );
    final int weitere = entfernt.length - 1;
    _meldungen.add(
      'Der gemerkte Tipp „${tipp.anzeige}“ von ${berlinUhrzeit(tipp.zeit)} '
      'wurde nicht übernommen: ${fehler.text}'
      '${weitere <= 0
          ? ''
          : weitere == 1
          ? ' Damit entfällt auch 1 weiterer gemerkter Tipp.'
          : ' Damit entfallen auch $weitere weitere gemerkte Tipps.'}',
    );
  }

  // ── Ende ───────────────────────────────────────────────────────────────────

  @override
  void dispose() {
    _entsorgt = true;
    _server.dispose();
    super.dispose();
  }
}

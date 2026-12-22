import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/eintrag.dart';
import '../util/berlin_zeit.dart';

/// Was sich ohne Verbindung merken lässt.
enum TippArt {
  start('Schläft jetzt'),
  stop('Aufgewacht'),
  unterbrechung(''),
  delete('Rückgängig');

  const TippArt(this.anzeige);

  final String anzeige;
}

/// Ein Tipp, der den Server noch nicht erreicht hat, mit seiner Uhrzeit.
class Tipp {
  const Tipp({
    required this.nr,
    required this.art,
    required this.zeit,
    required this.gruppe,
    this.grund,
    this.schritt,
    this.id,
  });

  /// Laufende Nummer, in der Warteschlange eindeutig und aufsteigend. Der
  /// Schlaf eines gemerkten Starts trägt bis zum Senden die `id` `-nr`.
  final int nr;

  final TippArt art;

  /// Zeitpunkt des Tipps (UTC, volle Minute): bei `start` der Beginn, bei
  /// `stop` das Ende.
  final DateTime zeit;

  /// Zu welchem Schlaf der Tipp gehört: die [nr] des gemerkten Starts, oder 0
  /// für den Schlaf, der beim Tippen schon auf dem Server lief. Lehnt der
  /// Server einen Start ab, entfallen alle Tipps seiner Gruppe.
  final int gruppe;

  /// Nur bei `unterbrechung`.
  final Grund? grund;
  final int? schritt;

  /// Nur bei `delete`: die `id` des Eintrags auf dem Server.
  final int? id;

  /// Bezeichnung für Meldungen: „Schläft jetzt“, „Stillen +1“ …
  String get anzeige => art == TippArt.unterbrechung
      ? '${grund?.anzeige ?? ''} ${(schritt ?? 1) > 0 ? '+1' : '−1'}'
      : art.anzeige;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'nr': nr,
    'art': art.name,
    'zeit': utcIso(zeit),
    'gruppe': gruppe,
    'grund': ?grund?.schluessel,
    'schritt': ?schritt,
    'id': ?id,
  };

  /// `null`, wenn der Eintrag nicht lesbar ist.
  static Tipp? fromJson(Map<String, dynamic> json) {
    TippArt? art;
    for (final TippArt a in TippArt.values) {
      if (a.name == json['art']) art = a;
    }
    final Object? nr = json['nr'];
    final DateTime? zeit = DateTime.tryParse('${json['zeit']}');
    final Object? gruppe = json['gruppe'];
    final Object? schritt = json['schritt'];
    final Object? id = json['id'];
    final Grund? grund = Grund.ausSchluessel(json['grund'] as String?);
    if (art == null || nr is! int || zeit == null || gruppe is! int) {
      return null;
    }
    if (art == TippArt.unterbrechung && (grund == null || schritt is! int)) {
      return null;
    }
    if (art == TippArt.delete && id is! int) return null;
    return Tipp(
      nr: nr,
      art: art,
      zeit: zeit.toUtc(),
      gruppe: gruppe,
      grund: grund,
      schritt: schritt is int ? schritt : null,
      id: id is int ? id : null,
    );
  }
}

/// Warteschlange auf dem Gerät. Sie liegt in den `shared_preferences` und
/// überlebt damit einen Neustart. Je Verbindung (Anmeldeart und Adresse) gibt
/// es eine eigene: Ein Wechsel des Servers erbt keine Tipps.
class Warteschlange {
  Warteschlange(this.kennung, this._prefs) {
    _lesen();
  }

  static const String praefix = 'schlaf.warteschlange.';

  final String kennung;
  final SharedPreferences _prefs;

  List<Tipp> _tipps = <Tipp>[];
  int _letzteNr = 0;

  String get _schluessel => '$praefix$kennung';

  /// Die gemerkten Tipps in der Reihenfolge, in der sie getippt wurden.
  List<Tipp> get tipps => List<Tipp>.unmodifiable(_tipps);

  int get laenge => _tipps.length;

  bool get istLeer => _tipps.isEmpty;

  void _lesen() {
    final String? roh = _prefs.getString(_schluessel);
    if (roh == null || roh.isEmpty) return;
    try {
      final Object? inhalt = jsonDecode(roh);
      if (inhalt is! Map) return;
      final Object? letzte = inhalt['letzte_nr'];
      final Object? tipps = inhalt['tipps'];
      _tipps = <Tipp>[
        if (tipps is List)
          for (final Object? t in tipps)
            if (t is Map) ?Tipp.fromJson(t.cast<String, dynamic>()),
      ];
      _letzteNr = letzte is int ? letzte : 0;
      for (final Tipp t in _tipps) {
        if (t.nr > _letzteNr) _letzteNr = t.nr;
      }
    } on FormatException {
      _tipps = <Tipp>[];
    }
  }

  Future<void> _schreiben() => _prefs.setString(
    _schluessel,
    jsonEncode(<String, dynamic>{
      'letzte_nr': _letzteNr,
      'tipps': <Map<String, dynamic>>[for (final Tipp t in _tipps) t.toJson()],
    }),
  );

  /// Hängt einen Tipp an. [gruppe] `null` heißt: Der Tipp eröffnet seine
  /// eigene Gruppe (ein Start).
  Future<Tipp> anhaengen(
    TippArt art,
    DateTime zeit, {
    int? gruppe,
    Grund? grund,
    int? schritt,
    int? id,
  }) async {
    final int nr = ++_letzteNr;
    final Tipp tipp = Tipp(
      nr: nr,
      art: art,
      zeit: aufMinute(zeit),
      gruppe: gruppe ?? nr,
      grund: grund,
      schritt: schritt,
      id: id,
    );
    _tipps = <Tipp>[..._tipps, tipp];
    await _schreiben();
    return tipp;
  }

  /// Nimmt die Tipps heraus, auf die [trifft] zutrifft, und liefert sie.
  Future<List<Tipp>> entfernen(bool Function(Tipp tipp) trifft) async {
    final List<Tipp> entfernt = _tipps.where(trifft).toList();
    if (entfernt.isEmpty) return entfernt;
    _tipps = _tipps.where((Tipp t) => !trifft(t)).toList();
    await _schreiben();
    return entfernt;
  }
}

/// Modelle für die Antworten der Schnittstelle (`api.php`) und für Eingaben.
///
/// Zeiten sind immer Zeitpunkte in UTC (`DateTime.isUtc`); für die Anzeige
/// rechnet `util/berlin_zeit.dart` nach Berliner Zeit um.
library;

import '../util/berlin_zeit.dart';

/// Nacht- oder Tagschlaf; ergibt sich aus dem Beginn (19:00 bis 05:59 = Nacht).
enum Art {
  nacht('nacht', 'Nacht'),
  tag('tag', 'Tag');

  const Art(this.schluessel, this.anzeige);

  final String schluessel;
  final String anzeige;

  static Art ausBeginn(DateTime beginn) =>
      istNachtschlaf(beginn) ? Art.nacht : Art.tag;
}

/// Grund einer Unterbrechung.
enum Grund {
  stillen('stillen', 'unterbr_stillen', 'Stillen'),
  windel('windel', 'unterbr_windel', 'Windel'),
  sonstiges('sonstiges', 'unterbr_sonstiges', 'Sonstiges');

  const Grund(this.schluessel, this.spalte, this.anzeige);

  /// Wert für `grund` in `action=unterbrechung`.
  final String schluessel;

  /// Feldname in Antworten, Eingaben und der Datenbank.
  final String spalte;

  /// Bezeichnung für die Oberfläche und in Fehlertexten.
  final String anzeige;

  static Grund? ausSchluessel(String? schluessel) {
    for (final Grund g in Grund.values) {
      if (g.schluessel == schluessel) return g;
    }
    return null;
  }
}

/// Trägt einen Wert, der auch `null` sein darf. So lässt sich „Feld nicht
/// genannt“ (kein `Wert`) von „Feld auf null setzen“ (`Wert(null)`)
/// unterscheiden.
class Wert<T> {
  const Wert(this.wert);

  final T wert;
}

int? _zahl(Object? roh) {
  if (roh is int) return roh;
  if (roh is num) return roh.toInt();
  if (roh is String) return int.tryParse(roh.trim());
  return null;
}

/// Zeit aus einer Antwort: ISO 8601 mit Versatz oder `Z`.
DateTime? _zeit(Object? roh) {
  if (roh is! String || roh.trim().isEmpty) return null;
  return DateTime.tryParse(roh.trim())?.toUtc();
}

Map<String, dynamic>? _objekt(Object? roh) =>
    roh is Map ? roh.cast<String, dynamic>() : null;

/// Ein Schlaf, wie ihn Server und lokaler Dienst ausgeben.
class Eintrag {
  const Eintrag({
    required this.id,
    required this.beginn,
    required this.ende,
    required this.laeuft,
    required this.ueberfaellig,
    required this.dauerMinuten,
    required this.art,
    this.unterbrStillen = 0,
    this.unterbrWindel = 0,
    this.unterbrSonstiges = 0,
    this.notiz,
  });

  /// Liest einen Eintrag. `id` und `beginn` müssen da sein, alles andere wird
  /// notfalls aus Beginn und Ende abgeleitet. Wirft [FormatException].
  factory Eintrag.fromJson(Map<String, dynamic> json) {
    final int? id = _zahl(json['id']);
    final DateTime? beginn = _zeit(json['beginn']);
    if (id == null || beginn == null) {
      throw const FormatException('Eintrag ohne id oder Beginn');
    }
    final DateTime? ende = _zeit(json['ende']);
    final Object? notiz = json['notiz'];
    return Eintrag(
      id: id,
      beginn: beginn,
      ende: ende,
      laeuft: json['laeuft'] is bool ? json['laeuft'] as bool : ende == null,
      ueberfaellig: json['ueberfaellig'] == true,
      dauerMinuten:
          _zahl(json['dauer_minuten']) ??
          (ende == null ? 0 : ende.difference(beginn).inMinutes),
      art: json['art'] == 'nacht'
          ? Art.nacht
          : json['art'] == 'tag'
          ? Art.tag
          : Art.ausBeginn(beginn),
      unterbrStillen: _zahl(json[Grund.stillen.spalte]) ?? 0,
      unterbrWindel: _zahl(json[Grund.windel.spalte]) ?? 0,
      unterbrSonstiges: _zahl(json[Grund.sonstiges.spalte]) ?? 0,
      notiz: notiz is String && notiz.trim().isNotEmpty ? notiz : null,
    );
  }

  final int id;

  /// Beginn (UTC, volle Minute).
  final DateTime beginn;

  /// Ende (UTC, volle Minute); `null`, solange der Schlaf läuft.
  final DateTime? ende;

  final bool laeuft;

  /// Läuft seit über 24 Stunden; vermutlich fehlt das Ende.
  final bool ueberfaellig;

  /// Dauer bis zum Ende bzw. bis zum Abruf, höchstens 1440.
  final int dauerMinuten;

  final Art art;
  final int unterbrStillen;
  final int unterbrWindel;
  final int unterbrSonstiges;
  final String? notiz;

  int get unterbrechungen => unterbrStillen + unterbrWindel + unterbrSonstiges;

  int zaehler(Grund grund) => switch (grund) {
    Grund.stillen => unterbrStillen,
    Grund.windel => unterbrWindel,
    Grund.sonstiges => unterbrSonstiges,
  };

  /// Kopie mit geänderten Feldern. [ende] und [notiz] als [Wert], damit sie
  /// sich auch auf `null` setzen lassen.
  Eintrag copyWith({
    int? id,
    DateTime? beginn,
    Wert<DateTime?>? ende,
    bool? laeuft,
    bool? ueberfaellig,
    int? dauerMinuten,
    Art? art,
    int? unterbrStillen,
    int? unterbrWindel,
    int? unterbrSonstiges,
    Wert<String?>? notiz,
  }) => Eintrag(
    id: id ?? this.id,
    beginn: beginn ?? this.beginn,
    ende: ende == null ? this.ende : ende.wert,
    laeuft: laeuft ?? this.laeuft,
    ueberfaellig: ueberfaellig ?? this.ueberfaellig,
    dauerMinuten: dauerMinuten ?? this.dauerMinuten,
    art: art ?? this.art,
    unterbrStillen: unterbrStillen ?? this.unterbrStillen,
    unterbrWindel: unterbrWindel ?? this.unterbrWindel,
    unterbrSonstiges: unterbrSonstiges ?? this.unterbrSonstiges,
    notiz: notiz == null ? this.notiz : notiz.wert,
  );

  /// Dieselbe Form, in der der Server einen Eintrag ausgibt.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'beginn': berlinIso(beginn),
    'ende': ende == null ? null : berlinIso(ende!),
    'laeuft': laeuft,
    'ueberfaellig': ueberfaellig,
    'dauer_minuten': dauerMinuten,
    'art': art.schluessel,
    Grund.stillen.spalte: unterbrStillen,
    Grund.windel.spalte: unterbrWindel,
    Grund.sonstiges.spalte: unterbrSonstiges,
    'unterbrechungen': unterbrechungen,
    'notiz': notiz,
  };

  @override
  bool operator ==(Object other) =>
      other is Eintrag &&
      other.id == id &&
      other.beginn == beginn &&
      other.ende == ende &&
      other.laeuft == laeuft &&
      other.ueberfaellig == ueberfaellig &&
      other.dauerMinuten == dauerMinuten &&
      other.art == art &&
      other.unterbrStillen == unterbrStillen &&
      other.unterbrWindel == unterbrWindel &&
      other.unterbrSonstiges == unterbrSonstiges &&
      other.notiz == notiz;

  @override
  int get hashCode => Object.hash(
    id,
    beginn,
    ende,
    laeuft,
    ueberfaellig,
    dauerMinuten,
    art,
    unterbrStillen,
    unterbrWindel,
    unterbrSonstiges,
    notiz,
  );

  @override
  String toString() =>
      'Eintrag($id, ${utcIso(beginn)} bis '
      '${ende == null ? 'offen' : utcIso(ende!)}, $dauerMinuten Min)';
}

/// Aller Schlaf am heutigen Berliner Kalendertag.
class Heute {
  const Heute({
    required this.minuten,
    required this.tagMinuten,
    required this.schlaefchen,
  });

  factory Heute.fromJson(Map<String, dynamic> json) => Heute(
    minuten: _zahl(json['minuten']) ?? 0,
    tagMinuten: _zahl(json['tag_minuten']) ?? 0,
    schlaefchen: _zahl(json['schlaefchen']) ?? 0,
  );

  static const Heute leer = Heute(minuten: 0, tagMinuten: 0, schlaefchen: 0);

  /// Minuten Schlaf heute (an Mitternacht geteilt, der laufende bis jetzt).
  final int minuten;

  /// Davon Tagschlaf.
  final int tagMinuten;

  /// Zahl der Tagschläfchen, die heute begannen.
  final int schlaefchen;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'minuten': minuten,
    'tag_minuten': tagMinuten,
    'schlaefchen': schlaefchen,
  };

  @override
  bool operator ==(Object other) =>
      other is Heute &&
      other.minuten == minuten &&
      other.tagMinuten == tagMinuten &&
      other.schlaefchen == schlaefchen;

  @override
  int get hashCode => Object.hash(minuten, tagMinuten, schlaefchen);

  @override
  String toString() => 'Heute($minuten, $tagMinuten, $schlaefchen)';
}

/// Antwort auf `action=status`.
class Status {
  const Status({
    required this.laeuft,
    required this.eintrag,
    required this.wachSeit,
    required this.heute,
  });

  factory Status.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic>? eintrag = _objekt(json['eintrag']);
    final Map<String, dynamic>? heute = _objekt(json['heute']);
    return Status(
      laeuft: json['laeuft'] is bool ? json['laeuft'] as bool : eintrag != null,
      eintrag: eintrag == null ? null : Eintrag.fromJson(eintrag),
      wachSeit: _zeit(json['wach_seit']),
      heute: heute == null ? Heute.leer : Heute.fromJson(heute),
    );
  }

  final bool laeuft;

  /// Der laufende Schlaf oder `null`.
  final Eintrag? eintrag;

  /// Ende des zuletzt beendeten Schlafs; `null`, wenn einer läuft oder es
  /// noch keinen Eintrag gibt.
  final DateTime? wachSeit;

  final Heute heute;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'laeuft': laeuft,
    'eintrag': eintrag?.toJson(),
    'wach_seit': wachSeit == null ? null : berlinIso(wachSeit!),
    'heute': heute.toJson(),
  };
}

/// Antwort auf `action=list`: neueste zuerst.
class Liste {
  const Liste({required this.eintraege, required this.weitere});

  factory Liste.fromJson(Map<String, dynamic> json) {
    final Object? roh = json['eintraege'];
    return Liste(
      eintraege: <Eintrag>[
        if (roh is List)
          for (final Object? e in roh)
            if (e is Map) Eintrag.fromJson(e.cast<String, dynamic>()),
      ],
      weitere: json['weitere'] == true,
    );
  }

  static const Liste leer = Liste(eintraege: <Eintrag>[], weitere: false);

  final List<Eintrag> eintraege;

  /// Es gibt ältere Einträge (`vor=<id des letzten>` blättert weiter).
  final bool weitere;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'eintraege': <Map<String, dynamic>>[
      for (final Eintrag e in eintraege) e.toJson(),
    ],
    'weitere': weitere,
  };
}

/// Eintrag aus `{"ok": true, "eintrag": {…}}` (Antwort auf Schreiben).
Eintrag eintragAusAntwort(Map<String, dynamic> json) {
  final Map<String, dynamic>? eintrag = _objekt(json['eintrag']);
  if (eintrag == null) {
    throw const FormatException('Antwort ohne Eintrag');
  }
  return Eintrag.fromJson(eintrag);
}

/// Eintrag aus `{"eintrag": {…} | null}` (Antwort auf `action=last`).
Eintrag? letzterAusAntwort(Map<String, dynamic> json) {
  final Map<String, dynamic>? eintrag = _objekt(json['eintrag']);
  return eintrag == null ? null : Eintrag.fromJson(eintrag);
}

/// Die `id` aus `{"ok": true, "removed": id}` (Antwort auf `action=delete`).
int? entfernteIdAusAntwort(Map<String, dynamic> json) => _zahl(json['removed']);

/// Eingabe für `action=add`: ein fertiger Schlaf.
class EintragEingabe {
  const EintragEingabe({
    required this.beginn,
    required this.ende,
    this.unterbrStillen,
    this.unterbrWindel,
    this.unterbrSonstiges,
    this.notiz,
  });

  final DateTime beginn;
  final DateTime ende;
  final int? unterbrStillen;
  final int? unterbrWindel;
  final int? unterbrSonstiges;
  final String? notiz;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'beginn': utcIso(beginn),
    'ende': utcIso(ende),
    if (unterbrStillen != null) Grund.stillen.spalte: unterbrStillen,
    if (unterbrWindel != null) Grund.windel.spalte: unterbrWindel,
    if (unterbrSonstiges != null) Grund.sonstiges.spalte: unterbrSonstiges,
    if (notiz != null) 'notiz': notiz,
  };
}

/// Eingabe für `action=update`: Nur genannte Felder ändern sich.
///
/// [ende] und [notiz] sind [Wert]e: `null` heißt „nicht genannt“,
/// `Wert(null)` heißt „auf null setzen“. `ende: Wert(null)` öffnet den
/// Eintrag wieder (kürzer: [EintragAenderung.wiederOeffnen]).
class EintragAenderung {
  const EintragAenderung({
    this.beginn,
    this.ende,
    this.unterbrStillen,
    this.unterbrWindel,
    this.unterbrSonstiges,
    this.notiz,
  });

  /// `"ende": null`: Der Schlaf läuft wieder.
  const EintragAenderung.wiederOeffnen()
    : beginn = null,
      ende = const Wert<DateTime?>(null),
      unterbrStillen = null,
      unterbrWindel = null,
      unterbrSonstiges = null,
      notiz = null;

  final DateTime? beginn;
  final Wert<DateTime?>? ende;
  final int? unterbrStillen;
  final int? unterbrWindel;
  final int? unterbrSonstiges;
  final Wert<String?>? notiz;

  /// Kein Feld genannt.
  bool get istLeer =>
      beginn == null &&
      ende == null &&
      unterbrStillen == null &&
      unterbrWindel == null &&
      unterbrSonstiges == null &&
      notiz == null;

  /// Nennt `ende: null`.
  bool get oeffnetWieder => ende != null && ende!.wert == null;

  /// Nennt nur `ende: null` und sonst nichts.
  bool get oeffnetNurWieder =>
      oeffnetWieder &&
      beginn == null &&
      unterbrStillen == null &&
      unterbrWindel == null &&
      unterbrSonstiges == null &&
      notiz == null;

  Map<String, dynamic> toJson(int id) => <String, dynamic>{
    'id': id,
    if (beginn != null) 'beginn': utcIso(beginn!),
    if (ende != null) 'ende': ende!.wert == null ? null : utcIso(ende!.wert!),
    if (unterbrStillen != null) Grund.stillen.spalte: unterbrStillen,
    if (unterbrWindel != null) Grund.windel.spalte: unterbrWindel,
    if (unterbrSonstiges != null) Grund.sonstiges.spalte: unterbrSonstiges,
    if (notiz != null) 'notiz': notiz!.wert,
  };
}

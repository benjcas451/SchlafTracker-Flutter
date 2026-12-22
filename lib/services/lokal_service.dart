import 'dart:async';
import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/eintrag.dart';
import '../models/verlauf.dart';
import '../util/berlin_zeit.dart';
import 'fehler.dart';
import 'regeln.dart';
import 'schlaf_service.dart';
import 'verlauf_beispiel.dart';

/// Sicherung des lokalen Bestands als JSON-Text.
abstract interface class LokalSicherung {
  /// Alle Einträge als JSON-Text, zum Ablegen als Datei.
  Future<String> sicherungExportieren();

  /// Liest eine Sicherung ein und ersetzt damit den Bestand. Liefert die Zahl
  /// der Einträge; wirft [SchlafFehler] (400), wenn die Datei nicht passt.
  Future<int> sicherungImportieren(String text);
}

/// Betriebsart „Lokal“: Die Einträge liegen in einer SQLite-Datenbank auf dem
/// Gerät, mit denselben Feldern wie die Tabelle `schlaf_entries` des Servers.
///
/// Der Dienst setzt dieselben Regeln durch wie der Server und meldet Fehler
/// mit denselben Texten und Codes (siehe `regeln.dart`). Der Verlauf zeigt in
/// dieser Betriebsart fest mitgelieferte Beispieldaten.
class LokalService implements SchlafService, LokalSicherung {
  LokalService({
    this._fabrik,
    this._pfad,
    DateTime Function()? jetzt,
    VerlaufLader? beispielVerlauf,
  }) : _jetzt = jetzt ?? DateTime.now,
       _beispielVerlauf = beispielVerlauf ?? verlaufAusAssets();

  static const String dateiname = 'schlaf.db';
  static const int schemaVersion = 1;
  static const String _tabelle = 'schlaf_entries';
  static const String _spalten =
      'id, beginn, ende, unterbr_stillen, unterbr_windel, unterbr_sonstiges, notiz';

  /// Kennung der Sicherungsdatei.
  static const String sicherungApp = 'schlaf';
  static const String sicherungArt = 'sicherung';
  static const int sicherungVersion = 1;

  final DatabaseFactory? _fabrik;
  final String? _pfad;
  final DateTime Function() _jetzt;
  final VerlaufLader _beispielVerlauf;

  Future<Database>? _db;

  DateTime get _uhr => _jetzt().toUtc();

  Future<Database> _datenbank() => _db ??= _oeffnen();

  Future<Database> _oeffnen() async {
    final DatabaseFactory fabrik = _fabrik ?? databaseFactory;
    final String pfad =
        _pfad ?? p.join(await fabrik.getDatabasesPath(), dateiname);
    return fabrik.openDatabase(
      pfad,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: (Database db, int version) => _anlegen(db),
      ),
    );
  }

  /// Dieselben Felder wie auf dem Server; Zeiten als UTC-Text
  /// `JJJJ-MM-TT hh:mm:ss` auf volle Minuten, `ende` leer = läuft.
  static Future<void> _anlegen(Database db) async {
    await db.execute('''
      CREATE TABLE $_tabelle (
        id                INTEGER PRIMARY KEY AUTOINCREMENT,
        beginn            TEXT    NOT NULL,
        ende              TEXT    NULL,
        unterbr_stillen   INTEGER NOT NULL DEFAULT 0 CHECK (unterbr_stillen BETWEEN 0 AND 20),
        unterbr_windel    INTEGER NOT NULL DEFAULT 0 CHECK (unterbr_windel BETWEEN 0 AND 20),
        unterbr_sonstiges INTEGER NOT NULL DEFAULT 0 CHECK (unterbr_sonstiges BETWEEN 0 AND 20),
        notiz             TEXT    NULL,
        created_at        TEXT    NOT NULL,
        updated_at        TEXT    NOT NULL,
        CHECK (ende IS NULL OR ende > beginn)
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_schlaf_entries_beginn ON $_tabelle (beginn)',
    );
    await db.execute(
      'CREATE INDEX idx_schlaf_entries_ende ON $_tabelle (ende)',
    );
  }

  // ── Zeit in der Datenbank ──────────────────────────────────────────────────

  static String _zwei(int wert) => wert.toString().padLeft(2, '0');

  static String _dbZeit(DateTime zeitpunkt) {
    final DateTime utc = aufMinute(zeitpunkt);
    return '${utc.year.toString().padLeft(4, '0')}-${_zwei(utc.month)}-'
        '${_zwei(utc.day)} ${_zwei(utc.hour)}:${_zwei(utc.minute)}:00';
  }

  static DateTime _ausDb(String text) =>
      DateTime.parse('${text.replaceFirst(' ', 'T')}Z');

  static Zeile _zeile(Map<String, Object?> r) => Zeile(
    id: r['id']! as int,
    beginn: _ausDb(r['beginn']! as String),
    ende: r['ende'] == null ? null : _ausDb(r['ende']! as String),
    unterbrStillen: r['unterbr_stillen']! as int,
    unterbrWindel: r['unterbr_windel']! as int,
    unterbrSonstiges: r['unterbr_sonstiges']! as int,
    notiz: r['notiz'] as String?,
  );

  // ── Datenzugriff (wie st_zeile, st_laufende_zeile, st_pruefe_ueberlappung) ─

  Future<Zeile> _holen(DatabaseExecutor db, int id) async {
    final List<Map<String, Object?>> zeilen = await db.query(
      _tabelle,
      columns: _spalten.split(', '),
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    if (zeilen.isEmpty) {
      throw const SchlafFehler(Fehlertext.gibtEsNicht, 404);
    }
    return _zeile(zeilen.single);
  }

  Future<Zeile?> _laufende(DatabaseExecutor db) async {
    final List<Map<String, Object?>> zeilen = await db.rawQuery(
      'SELECT $_spalten FROM $_tabelle WHERE ende IS NULL ORDER BY id DESC LIMIT 1',
    );
    return zeilen.isEmpty ? null : _zeile(zeilen.single);
  }

  /// Wirft, wenn sich [beginn, ende) mit einem anderen Eintrag überschneidet
  /// (ein laufender gilt als offen).
  Future<void> _pruefeUeberschneidung(
    DatabaseExecutor db,
    DateTime beginn,
    DateTime? ende, {
    int ohneId = 0,
  }) async {
    const String offen = '9999-12-31 00:00:00';
    final List<Map<String, Object?>> zeilen = await db.rawQuery(
      'SELECT beginn, ende FROM $_tabelle '
      'WHERE id <> ? AND beginn < ? AND COALESCE(ende, ?) > ? '
      'ORDER BY beginn LIMIT 1',
      <Object?>[
        ohneId,
        ende == null ? offen : _dbZeit(ende),
        offen,
        _dbZeit(beginn),
      ],
    );
    if (zeilen.isEmpty) return;
    final Map<String, Object?> anderer = zeilen.single;
    throw SchlafFehler(
      ueberschneidungText(
        _ausDb(anderer['beginn']! as String),
        anderer['ende'] == null ? null : _ausDb(anderer['ende']! as String),
      ),
      409,
    );
  }

  Future<Eintrag> _eintrag(DatabaseExecutor db, int id) async =>
      eintragAusZeile(await _holen(db, id), _uhr);

  Future<T> _schreiben<T>(Future<T> Function(Transaction txn) vorgang) async =>
      (await _datenbank()).transaction(vorgang);

  // ── Lesen ──────────────────────────────────────────────────────────────────

  @override
  Future<Status> status() async {
    final Database db = await _datenbank();
    final DateTime jetzt = _uhr;
    final Zeile? laufend = await _laufende(db);
    DateTime? wachSeit;
    if (laufend == null) {
      final Object? letztes = (await db.rawQuery(
        'SELECT MAX(ende) AS ende FROM $_tabelle',
      )).single['ende'];
      wachSeit = letztes == null ? null : _ausDb(letztes as String);
    }
    // Für „Heute“ reichen Einträge, die frühestens 24 Stunden vor dem
    // heutigen Tagesbeginn begonnen haben.
    final DateTime tagesbeginn = berlinTagesbeginn(jetzt);
    final List<Map<String, Object?>> heute = await db.rawQuery(
      'SELECT $_spalten FROM $_tabelle WHERE beginn >= ? AND beginn < ?',
      <Object?>[
        _dbZeit(tagesbeginn.subtract(maxDauer)),
        _dbZeit(berlinNaechsteMitternacht(jetzt)),
      ],
    );
    return Status(
      laeuft: laufend != null,
      eintrag: laufend == null ? null : eintragAusZeile(laufend, jetzt),
      wachSeit: wachSeit,
      heute: heuteAusZeilen(heute.map(_zeile), jetzt),
    );
  }

  @override
  Future<Liste> liste({int limit = 30, int? vor}) async {
    final Database db = await _datenbank();
    final int grenze = limit.clamp(1, 200);
    final DateTime jetzt = _uhr;
    final List<Map<String, Object?>> zeilen;
    if (vor != null) {
      final String anker = _dbZeit((await _holen(db, vor)).beginn);
      zeilen = await db.rawQuery(
        'SELECT $_spalten FROM $_tabelle '
        'WHERE beginn < ? OR (beginn = ? AND id < ?) '
        'ORDER BY beginn DESC, id DESC LIMIT ${grenze + 1}',
        <Object?>[anker, anker, vor],
      );
    } else {
      zeilen = await db.rawQuery(
        'SELECT $_spalten FROM $_tabelle '
        'ORDER BY beginn DESC, id DESC LIMIT ${grenze + 1}',
      );
    }
    return Liste(
      eintraege: <Eintrag>[
        for (final Map<String, Object?> z in zeilen.take(grenze))
          eintragAusZeile(_zeile(z), jetzt),
      ],
      weitere: zeilen.length > grenze,
    );
  }

  // ── Schreiben ──────────────────────────────────────────────────────────────

  @override
  Future<Eintrag> start({DateTime? beginn}) =>
      _schreiben((Transaction txn) async {
        if (await _laufende(txn) != null) {
          throw const SchlafFehler(Fehlertext.laeuftBereits, 409);
        }
        final DateTime jetzt = _uhr;
        final DateTime von = aufMinute(beginn ?? jetzt);
        pruefeSpanne(von, null, jetzt);
        await _pruefeUeberschneidung(txn, von, null);
        final int id = await txn.insert(_tabelle, <String, Object?>{
          'beginn': _dbZeit(von),
          'created_at': _dbZeit(jetzt),
          'updated_at': _dbZeit(jetzt),
        });
        return _eintrag(txn, id);
      });

  @override
  Future<Eintrag> stop({DateTime? ende}) => _schreiben((Transaction txn) async {
    final Zeile? laufend = await _laufende(txn);
    if (laufend == null) {
      throw const SchlafFehler(Fehlertext.laeuftKeiner, 409);
    }
    final DateTime jetzt = _uhr;
    DateTime? bis = ende == null ? null : aufMinute(ende);
    if (bis == null) {
      if (istUeberfaellig(laufend.beginn, null, jetzt)) {
        throw const SchlafFehler(Fehlertext.ueberfaellig, 400);
      }
      bis = aufMinute(jetzt);
      if (!bis.isAfter(laufend.beginn)) {
        throw const SchlafFehler(Fehlertext.geradeBegonnen, 400);
      }
    }
    pruefeSpanne(laufend.beginn, bis, jetzt);
    await _pruefeUeberschneidung(txn, laufend.beginn, bis, ohneId: laufend.id);
    await _aendern(txn, laufend.id, <String, Object?>{'ende': _dbZeit(bis)});
    return _eintrag(txn, laufend.id);
  });

  @override
  Future<Eintrag> unterbrechung(Grund grund, int schritt, {int? id}) async {
    if (schritt != 1 && schritt != -1) {
      throw const SchlafFehler('schritt: 1 oder -1 erwartet', 400);
    }
    return _schreiben((Transaction txn) async {
      final Zeile? zeile = id == null
          ? await _laufende(txn)
          : await _holen(txn, id);
      if (zeile == null) {
        throw const SchlafFehler(Fehlertext.laeuftKeiner, 409);
      }
      final int neu = zaehlerNachSchritt(zeile.zaehler(grund), schritt, grund);
      await _aendern(txn, zeile.id, <String, Object?>{grund.spalte: neu});
      return _eintrag(txn, zeile.id);
    });
  }

  @override
  Future<Eintrag> add(EintragEingabe eingabe) async {
    final DateTime beginn = aufMinute(eingabe.beginn);
    final DateTime ende = aufMinute(eingabe.ende);
    final Map<String, Object?> werte = <String, Object?>{
      'beginn': _dbZeit(beginn),
      'ende': _dbZeit(ende),
      Grund.stillen.spalte: pruefeZaehler(
        eingabe.unterbrStillen ?? 0,
        Grund.stillen,
      ),
      Grund.windel.spalte: pruefeZaehler(
        eingabe.unterbrWindel ?? 0,
        Grund.windel,
      ),
      Grund.sonstiges.spalte: pruefeZaehler(
        eingabe.unterbrSonstiges ?? 0,
        Grund.sonstiges,
      ),
      'notiz': pruefeNotiz(eingabe.notiz),
    };
    return _schreiben((Transaction txn) async {
      final DateTime jetzt = _uhr;
      pruefeSpanne(beginn, ende, jetzt);
      await _pruefeUeberschneidung(txn, beginn, ende);
      final int id = await txn.insert(_tabelle, <String, Object?>{
        ...werte,
        'created_at': _dbZeit(jetzt),
        'updated_at': _dbZeit(jetzt),
      });
      return _eintrag(txn, id);
    });
  }

  @override
  Future<Eintrag> update(int id, EintragAenderung aenderung) async {
    // Zähler und Notiz prüft der Server, bevor er den Eintrag sucht.
    final Map<String, Object?> werte = <String, Object?>{
      if (aenderung.unterbrStillen != null)
        Grund.stillen.spalte: pruefeZaehler(
          aenderung.unterbrStillen,
          Grund.stillen,
        ),
      if (aenderung.unterbrWindel != null)
        Grund.windel.spalte: pruefeZaehler(
          aenderung.unterbrWindel,
          Grund.windel,
        ),
      if (aenderung.unterbrSonstiges != null)
        Grund.sonstiges.spalte: pruefeZaehler(
          aenderung.unterbrSonstiges,
          Grund.sonstiges,
        ),
      if (aenderung.notiz != null) 'notiz': pruefeNotiz(aenderung.notiz!.wert),
    };
    return _schreiben((Transaction txn) async {
      final Zeile alt = await _holen(txn, id);
      final DateTime beginn = aenderung.beginn == null
          ? alt.beginn
          : aufMinute(aenderung.beginn!);
      final DateTime? ende = aenderung.ende == null
          ? alt.ende
          : aenderung.ende!.wert == null
          ? null
          : aufMinute(aenderung.ende!.wert!);
      if (beginn != alt.beginn || ende != alt.ende) {
        if (ende == null && alt.ende != null) {
          if (await _laufende(txn) != null) {
            throw const SchlafFehler(Fehlertext.laeuftBereits, 409);
          }
          final int neuere = Sqflite.firstIntValue(
            await txn.rawQuery(
              'SELECT COUNT(*) FROM $_tabelle WHERE id <> ? AND beginn > ?',
              <Object?>[id, _dbZeit(beginn)],
            ),
          )!;
          if (neuere > 0) {
            throw const SchlafFehler(Fehlertext.nurDerNeueste, 409);
          }
        }
        pruefeSpanne(beginn, ende, _uhr);
        await _pruefeUeberschneidung(txn, beginn, ende, ohneId: id);
        werte['beginn'] = _dbZeit(beginn);
        werte['ende'] = ende == null ? null : _dbZeit(ende);
      }
      if (werte.isNotEmpty) await _aendern(txn, id, werte);
      return _eintrag(txn, id);
    });
  }

  @override
  Future<void> delete(int id) => _schreiben((Transaction txn) async {
    await _holen(txn, id);
    await txn.delete(_tabelle, where: 'id = ?', whereArgs: <Object?>[id]);
  });

  Future<void> _aendern(Transaction txn, int id, Map<String, Object?> werte) =>
      txn.update(
        _tabelle,
        <String, Object?>{...werte, 'updated_at': _dbZeit(_uhr)},
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );

  // ── Verlauf ────────────────────────────────────────────────────────────────

  /// Im lokalen Modus rechnet niemand Diagramme: Es kommt die mitgelieferte
  /// Beispielantwort. Die Oberfläche kennzeichnet sie als Beispiel.
  @override
  Future<String> verlauf(String zeitraum) async {
    if (!verlaufZeitraeume.contains(zeitraum)) {
      // Derselbe Text wie vom Server (`verlauf_zeitraum_aus_anfrage`).
      throw const SchlafFehler('Unbekannter Zeitraum', 400);
    }
    try {
      return await _beispielVerlauf(zeitraum);
    } on Object {
      throw const SchlafFehler.hinweis(
        'Für diesen Zeitraum gibt es keine Beispieldaten.',
      );
    }
  }

  // ── Sicherung ──────────────────────────────────────────────────────────────

  /// Alle Einträge als JSON-Text (von alt nach neu), zum Ablegen als Datei.
  @override
  Future<String> sicherungExportieren() async {
    final Database db = await _datenbank();
    final List<Map<String, Object?>> zeilen = await db.rawQuery(
      'SELECT $_spalten FROM $_tabelle ORDER BY beginn, id',
    );
    return const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
      'app': sicherungApp,
      'art': sicherungArt,
      'version': sicherungVersion,
      'erstellt': utcIso(_uhr),
      'eintraege': <Map<String, dynamic>>[
        for (final Zeile z in zeilen.map(_zeile))
          <String, dynamic>{
            'beginn': utcIso(z.beginn),
            'ende': z.ende == null ? null : utcIso(z.ende!),
            Grund.stillen.spalte: z.unterbrStillen,
            Grund.windel.spalte: z.unterbrWindel,
            Grund.sonstiges.spalte: z.unterbrSonstiges,
            'notiz': z.notiz,
          },
      ],
    });
  }

  /// Liest eine Sicherung ein und **ersetzt** damit den Bestand. Die Datei
  /// wird vorher vollständig geprüft; bei einem Fehler ([SchlafFehler], 400)
  /// bleibt der Bestand, wie er war. Liefert die Zahl der Einträge.
  @override
  Future<int> sicherungImportieren(String text) async {
    final List<Zeile> zeilen = _sicherungLesen(text, _uhr);
    await _schreiben((Transaction txn) async {
      final String jetzt = _dbZeit(_uhr);
      await txn.delete(_tabelle);
      for (final Zeile z in zeilen) {
        await txn.insert(_tabelle, <String, Object?>{
          'beginn': _dbZeit(z.beginn),
          'ende': z.ende == null ? null : _dbZeit(z.ende!),
          Grund.stillen.spalte: z.unterbrStillen,
          Grund.windel.spalte: z.unterbrWindel,
          Grund.sonstiges.spalte: z.unterbrSonstiges,
          'notiz': z.notiz,
          'created_at': jetzt,
          'updated_at': jetzt,
        });
      }
    });
    return zeilen.length;
  }

  static const SchlafFehler _keineSicherung = SchlafFehler(
    'Die Datei ist keine Sicherung des Schläfchen-Trackers.',
    400,
  );

  static DateTime? _sicherungZeit(Object? roh) {
    // Nur Zeiten mit Zeitzone (Z oder Versatz) sind eindeutig.
    if (roh is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2})?(Z|[+-]\d{2}:\d{2})$')
            .hasMatch(roh)) {
      return null;
    }
    final DateTime? zeit = DateTime.tryParse(roh);
    return zeit == null ? null : aufMinute(zeit);
  }

  /// Prüft eine Sicherung und liefert ihre Einträge von alt nach neu.
  static List<Zeile> _sicherungLesen(String text, DateTime jetzt) {
    final Object? roh;
    try {
      roh = jsonDecode(text);
    } on FormatException {
      throw _keineSicherung;
    }
    if (roh is! Map ||
        roh['app'] != sicherungApp ||
        roh['eintraege'] is! List) {
      throw _keineSicherung;
    }
    final Object? version = roh['version'];
    if (version is! int || version < 1) throw _keineSicherung;
    if (version > sicherungVersion) {
      throw const SchlafFehler(
        'Die Sicherung stammt aus einer neueren Version der App.',
        400,
      );
    }

    final List<Zeile> zeilen = <Zeile>[];
    int nummer = 0;
    for (final Object? e in roh['eintraege'] as List) {
      nummer++;
      try {
        if (e is! Map) {
          throw const SchlafFehler('Eintrag ist nicht lesbar.', 400);
        }
        final DateTime? beginn = _sicherungZeit(e['beginn']);
        if (beginn == null) {
          throw const SchlafFehler('Beginn fehlt oder ist nicht lesbar.', 400);
        }
        final DateTime? ende = _sicherungZeit(e['ende']);
        if (e['ende'] != null && ende == null) {
          throw const SchlafFehler('Ende ist nicht lesbar.', 400);
        }
        if (ende == null) {
          // Ein laufender Schlaf darf überfällig sein, aber nicht in der Zukunft beginnen.
          pruefeSpanne(beginn, beginn.add(const Duration(minutes: 1)), jetzt);
        } else {
          pruefeSpanne(beginn, ende, jetzt);
        }
        zeilen.add(
          Zeile(
            id: nummer,
            beginn: beginn,
            ende: ende,
            unterbrStillen: pruefeZaehler(
              e[Grund.stillen.spalte] ?? 0,
              Grund.stillen,
            ),
            unterbrWindel: pruefeZaehler(
              e[Grund.windel.spalte] ?? 0,
              Grund.windel,
            ),
            unterbrSonstiges: pruefeZaehler(
              e[Grund.sonstiges.spalte] ?? 0,
              Grund.sonstiges,
            ),
            notiz: pruefeNotiz(e['notiz']),
          ),
        );
      } on SchlafFehler catch (fehler) {
        throw SchlafFehler('Eintrag $nummer: ${fehler.text}', 400);
      }
    }

    if (zeilen.where((Zeile z) => z.ende == null).length > 1) {
      throw const SchlafFehler(
        'Die Sicherung enthält mehr als einen laufenden Schlaf.',
        400,
      );
    }
    zeilen.sort((Zeile a, Zeile b) => a.beginn.compareTo(b.beginn));
    for (int i = 1; i < zeilen.length; i++) {
      final DateTime? davor = zeilen[i - 1].ende;
      if (davor == null || davor.isAfter(zeilen[i].beginn)) {
        final DateTime beginn = zeilen[i].beginn;
        throw SchlafFehler(
          'Die Sicherung enthält Einträge, die sich überschneiden '
          '(${berlinTagMonat(beginn)} ${berlinUhrzeit(beginn)}).',
          400,
        );
      }
    }
    return zeilen;
  }

  // ── Ende ───────────────────────────────────────────────────────────────────

  /// Schließt die Datenbank und wartet darauf.
  Future<void> schliessen() async {
    final Future<Database>? offen = _db;
    _db = null;
    if (offen != null) await (await offen).close();
  }

  @override
  void dispose() => unawaited(schliessen());
}

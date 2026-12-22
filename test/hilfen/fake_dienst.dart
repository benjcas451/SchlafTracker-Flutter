import 'dart:io';

import 'package:schlaf/models/eintrag.dart';
import 'package:schlaf/services/fehler.dart';
import 'package:schlaf/services/lokal_service.dart';
import 'package:schlaf/services/schlaf_service.dart';
import 'package:schlaf/util/berlin_zeit.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Berliner Ortszeit im Dezember 2026 (Winterzeit) als Zeitpunkt.
DateTime dez(int tag, int stunde, [int minute = 0]) =>
    DateTime.utc(2026, 12, tag, stunde - 1, minute);

/// Stellbare Uhr für Tests.
class Uhr {
  Uhr(this.jetzt);

  DateTime jetzt;

  DateTime call() => jetzt;
}

/// Nachgestellter Server für Tests von Warteschlange und Zustand.
///
/// Dahinter rechnet ein echter [LokalService] im Arbeitsspeicher; er setzt
/// dieselben Regeln durch wie der Server und meldet dieselben Fehler. Davor
/// lässt sich die Verbindung kappen und jeder Aufruf wird mitgeschrieben.
class FakeDienst implements SchlafService {
  /// [fabrik]: Widget-Tests laufen mit angehaltener Zeit und nehmen
  /// `databaseFactoryFfiNoIsolate`; dort käme die Antwort eines zweiten
  /// Isolates nie an.
  FakeDienst(DateTime Function() jetzt, {DatabaseFactory? fabrik})
    : server = LokalService(
        fabrik: fabrik ?? databaseFactoryFfi,
        pfad: inMemoryDatabasePath,
        jetzt: jetzt,
        beispielVerlauf: (String zeitraum) =>
            File('test/daten/verlauf_beispiel.json').readAsString(),
      ) {
    sqfliteFfiInit();
  }

  /// Der Bestand „auf dem Server“. Direkte Aufrufe hier stellen das andere
  /// Gerät nach und werden nicht mitgeschrieben.
  final LokalService server;

  /// `false`: Jeder Aufruf scheitert am Netz.
  bool erreichbar = true;

  /// Bei gekappter Verbindung: Hat die Anfrage den Server nachweislich nicht
  /// erreicht? `false` stellt den unklaren Ausgang nach.
  bool nieGesendet = true;

  /// Wird bei jedem Aufruf geworfen, solange gesetzt (zum Beispiel 401).
  SchlafFehler? fehler;

  /// Wird beim nächsten Aufruf geworfen und dann gelöscht.
  SchlafFehler? fehlerEinmal;

  /// Trifft zu: Der Aufruf wird ausgeführt, aber die Antwort geht verloren.
  bool Function(String aufruf)? antwortGehtVerloren;

  /// Trifft zu: Ab diesem Aufruf ist die Verbindung weg.
  bool Function(String aufruf)? verbindungBrichtAbBei;

  /// Alle Aufrufe in ihrer Reihenfolge, zum Beispiel `start 2026-12-01T19:05:00Z`.
  final List<String> aufrufe = <String>[];

  /// Nur die schreibenden Aufrufe.
  List<String> get geschrieben => aufrufe
      .where((String a) => !a.startsWith('status') && !a.startsWith('liste'))
      .toList();

  Future<T> _aufruf<T>(String name, Future<T> Function() ausfuehren) async {
    if (verbindungBrichtAbBei?.call(name) ?? false) erreichbar = false;
    if (!erreichbar) {
      throw SchlafFehler.netz(
        'Keine Verbindung zu test.invalid.',
        nieGesendet: nieGesendet,
      );
    }
    aufrufe.add(name);
    final SchlafFehler? einmal = fehlerEinmal;
    if (einmal != null) {
      fehlerEinmal = null;
      throw einmal;
    }
    final SchlafFehler? immer = fehler;
    if (immer != null) throw immer;
    final T ergebnis = await ausfuehren();
    if (antwortGehtVerloren?.call(name) ?? false) {
      throw const SchlafFehler.netz('Die Verbindung wurde unterbrochen.');
    }
    return ergebnis;
  }

  static String _zeit(DateTime? zeit) => zeit == null ? '' : ' ${utcIso(zeit)}';

  @override
  Future<Status> status() => _aufruf('status', server.status);

  @override
  Future<Liste> liste({int limit = 30, int? vor}) => _aufruf(
    'liste limit=$limit${vor == null ? '' : ' vor=$vor'}',
    () => server.liste(limit: limit, vor: vor),
  );

  @override
  Future<Eintrag> start({DateTime? beginn}) =>
      _aufruf('start${_zeit(beginn)}', () => server.start(beginn: beginn));

  @override
  Future<Eintrag> stop({DateTime? ende}) =>
      _aufruf('stop${_zeit(ende)}', () => server.stop(ende: ende));

  @override
  Future<Eintrag> unterbrechung(Grund grund, int schritt, {int? id}) => _aufruf(
    'unterbrechung ${grund.schluessel} $schritt${id == null ? '' : ' id=$id'}',
    () => server.unterbrechung(grund, schritt, id: id),
  );

  @override
  Future<Eintrag> add(EintragEingabe eingabe) => _aufruf(
    'add ${utcIso(eingabe.beginn)} ${utcIso(eingabe.ende)}',
    () => server.add(eingabe),
  );

  @override
  Future<Eintrag> update(int id, EintragAenderung aenderung) => _aufruf(
    'update ${aenderung.toJson(id)}',
    () => server.update(id, aenderung),
  );

  @override
  Future<void> delete(int id) => _aufruf('delete $id', () => server.delete(id));

  /// Gesetzt: Das antwortet der Server auf `verlauf`, statt der kleinen
  /// Beispieldatei (die echtes Lesen von der Platte braucht).
  Future<String> Function(String zeitraum)? verlaufAntwort;

  @override
  Future<String> verlauf(String zeitraum) => _aufruf(
    'verlauf $zeitraum',
    () => verlaufAntwort?.call(zeitraum) ?? server.verlauf(zeitraum),
  );

  /// Wurde [dispose] aufgerufen? Der Bestand bleibt dabei erhalten; Tests
  /// schließen ihn selbst mit `server.schliessen()`.
  bool entsorgt = false;

  @override
  void dispose() => entsorgt = true;
}

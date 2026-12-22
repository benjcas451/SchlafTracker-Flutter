import '../models/eintrag.dart';

/// Gemeinsame Schnittstelle aller Datenquellen: `ApiService` (Server),
/// `LokalService` (Datenbank auf dem Gerät) und `OfflineService`
/// (Warteschlange vor dem Server).
///
/// Fehler kommen als `SchlafFehler`; dessen Text wird angezeigt.
abstract class SchlafService {
  /// Läuft ein Schlaf, seit wann wach, Summe heute.
  Future<Status> status();

  /// Einträge, neueste zuerst. [limit] 1 bis 200; [vor] blättert zu Einträgen,
  /// die älter sind als der mit dieser `id`.
  Future<Liste> liste({int limit = 30, int? vor});

  /// Schlaf beginnen; ohne [beginn] jetzt. Läuft schon einer: 409.
  Future<Eintrag> start({DateTime? beginn});

  /// Laufenden Schlaf beenden; ohne [ende] jetzt. Läuft keiner: 409.
  Future<Eintrag> stop({DateTime? ende});

  /// Zähler einer Unterbrechung um [schritt] (1 oder -1) ändern; ohne [id]
  /// am laufenden Schlaf. Unter 0 geht es nicht.
  Future<Eintrag> unterbrechung(Grund grund, int schritt, {int? id});

  /// Fertigen Schlaf eintragen.
  Future<Eintrag> add(EintragEingabe eingabe);

  /// Eintrag ändern; nur genannte Felder. `ende: Wert(null)` öffnet den
  /// neuesten Eintrag wieder.
  Future<Eintrag> update(int id, EintragAenderung aenderung);

  Future<void> delete(int id);

  /// Diagrammdaten für `7t`, `30t`, `6m` oder `1j` als rohes JSON nach dem
  /// Verlauf-Vertrag (lesen mit `Verlauf.ausText`).
  Future<String> verlauf(String zeitraum);

  /// Gibt Verbindungen und Dateien frei.
  void dispose();
}

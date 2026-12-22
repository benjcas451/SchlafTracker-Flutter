import 'erklaerung.dart';

/// Erklärtext „Aufbau Datenbank“ der Einstellungen: die Tabelle auf diesem
/// Gerät (`LokalService`) und die Tabelle eines eigenen Servers
/// (`migrations/009_schlaf_tracker.sql`). Ein Test prüft, dass jede Spalte
/// der lokalen Tabelle hier vorkommt.
const List<ErklaerAbschnitt> aufbauDatenbank = <ErklaerAbschnitt>[
  ErklaerAbschnitt(null, _vorweg),
  ErklaerAbschnitt(
    'Auf diesem Gerät (Betriebsart "Lokal (auf diesem Gerät)")',
    _geraet,
  ),
  ErklaerAbschnitt('Sicherung', _sicherung),
  ErklaerAbschnitt('Auf dem eigenen Server (Betriebsart "Server")', _server),
];

const String _vorweg =
    'Es gibt zwei Datenbanken, je nach Betriebsart: eine auf diesem Gerät und '
    'eine auf dem eigenen Server.';

const String _geraet = r'''Die App speichert alle Einträge in der Datenbank schlaf.db im eigenen Speicher der App. Andere Apps haben keinen Zugriff, es findet keine Synchronisation statt. Die App legt die Tabelle selbst an, man muss nichts einrichten.

Tabelle "schlaf_entries", ein Eintrag je Schlaf:

• id
  INTEGER, Primärschlüssel (Auto-Increment)

• beginn
  TEXT, Beginn in UTC als "JJJJ-MM-TT hh:mm:ss" auf volle Minuten (dadurch nach der Zeit sortierbar), Anzeige in Berliner Zeit

• ende
  TEXT wie "beginn", oder leer (NULL), solange der Schlaf läuft

• unterbr_stillen
  INTEGER von 0 bis 20: Unterbrechungen zum Stillen

• unterbr_windel
  INTEGER von 0 bis 20: Unterbrechungen wegen der Windel

• unterbr_sonstiges
  INTEGER von 0 bis 20: sonstige Unterbrechungen

• notiz
  TEXT bis 200 Zeichen, oder leer (NULL)

• created_at
  TEXT, Zeitpunkt des Anlegens in UTC

• updated_at
  TEXT, Zeitpunkt der letzten Änderung in UTC

In dieser Betriebsart setzt die App dieselben Regeln durch wie der Server und meldet dieselben Fehler: Es läuft höchstens ein Schlaf, Einträge überschneiden sich nicht, ein Schlaf dauert höchstens 24 Stunden und liegt nicht in der Zukunft. Nacht oder Tag, die Dauer und die Summe für heute rechnet sie aus Beginn und Ende, in Berliner Zeit.

Die Ansicht "Verlauf" zeigt in dieser Betriebsart nur Beispieldaten, echte Diagramme rechnet ein Server.''';

const String _sicherung = r'''In den Einstellungen lässt sich der Bestand dieses Geräts als JSON-Datei ablegen und wieder einlesen: "Sicherung speichern" und "Sicherung einlesen". Die Datei enthält je Eintrag Beginn und Ende in UTC, die drei Zähler und die Notiz.

Das Einlesen ersetzt alle Einträge auf diesem Gerät durch den Inhalt der Datei. Die App prüft die Datei vorher ganz. Passt etwas nicht, bleibt der Bestand, wie er war.''';

const String _server = r'''Der Server braucht eine Tabelle mit denselben Feldern. Für MariaDB legt dieser Befehl sie an:

CREATE TABLE schlaf_entries (
  id                INT UNSIGNED     NOT NULL AUTO_INCREMENT,
  beginn            DATETIME         NOT NULL,
  ende              DATETIME         NULL DEFAULT NULL,
  unterbr_stillen   TINYINT UNSIGNED NOT NULL DEFAULT 0,
  unterbr_windel    TINYINT UNSIGNED NOT NULL DEFAULT 0,
  unterbr_sonstiges TINYINT UNSIGNED NOT NULL DEFAULT 0,
  notiz             VARCHAR(200)     NULL DEFAULT NULL,
  laeuft            TINYINT UNSIGNED AS (IF(ende IS NULL, 1, NULL)) PERSISTENT,
  created_at        DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at        DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_schlaf_entries_laeuft (laeuft),
  KEY idx_schlaf_entries_beginn (beginn),
  KEY idx_schlaf_entries_ende (ende),
  CONSTRAINT chk_schlaf_entries_spanne
    CHECK (ende IS NULL OR (ende > beginn AND TIMESTAMPDIFF(SECOND, beginn, ende) <= 86400)),
  CONSTRAINT chk_schlaf_entries_zaehler
    CHECK (unterbr_stillen <= 20 AND unterbr_windel <= 20 AND unterbr_sonstiges <= 20),
  CONSTRAINT chk_schlaf_entries_notiz
    CHECK (notiz IS NULL OR CHAR_LENGTH(TRIM(notiz)) BETWEEN 1 AND 200)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

• beginn und ende: Zeitpunkte in UTC auf volle Minuten. ende ist NULL, solange der Schlaf läuft.
• laeuft: erzeugte Spalte, 1 solange ende NULL ist, sonst NULL. Der eindeutige Schlüssel darauf erlaubt höchstens einen laufenden Schlaf. In MySQL heißt das Schlüsselwort STORED statt PERSISTENT.
• unterbr_stillen, unterbr_windel, unterbr_sonstiges: Zahl der Unterbrechungen je Grund, 0 bis 20
• notiz: bis 200 Zeichen oder NULL
• created_at und updated_at setzt die Datenbank selbst.

Was die Datenbank nicht prüfen kann, prüft die api.php: keine Überschneidung mit einem anderen Eintrag und nichts in der Zukunft. Teilen sich mehrere Familien einen Server, bekommt jede ihre eigene Datenbank mit dieser Tabelle und ihren eigenen API-Key.

Welche Aufrufe der Server beantworten muss, steht unter "Aufbau API".''';

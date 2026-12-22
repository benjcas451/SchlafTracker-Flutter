# Schläfchen-Tracker (Flutter)

App für Android und iOS aus einem gemeinsamen Code: den Schlaf des Babys festhalten, mit Beginn, Ende und
Unterbrechungen (Stillen, Windel, Sonstiges). Eine lange Nacht mit ein paar Mal Anlegen ist **ein** Schlaf mit
Unterbrechungen, nicht mehrere kurze.

- Ein Tipp auf „Schläft jetzt“ beginnt einen Schlaf, „Aufgewacht“ beendet ihn; beides lässt sich zurücknehmen.
- Während des Schlafs zählen drei Zähler die Unterbrechungen. Jeder Tipp speichert sofort.
- Die App zeigt, seit wann das Baby wach ist oder schläft, die Summe von heute und die letzten Einträge.
- Einträge lassen sich nachtragen, bearbeiten und löschen.
- Die Ansicht „Verlauf“ zeigt Diagramme über 7 Tage, 30 Tage, 6 Monate und 1 Jahr.

Die App gehört zur Familie der Tracker-Apps (Wickel, Stillzeit, Medikamente und weitere) und ist deren erste
in Flutter. Sie folgt demselben Design Guide „Minze & Honig“ und spricht mit derselben Art von Server.
Paketname `schlaf`, Kennung `org.dwarftsch.schlaf` auf beiden Plattformen.

---

## Betriebsarten und Anmeldung

Die Betriebsart wählt man in den Einstellungen. Die Einstellungen sind immer erreichbar, auch ohne Verbindung.

| Betriebsart | Wo die Einträge liegen |
|---|---|
| Lokal (auf diesem Gerät) | SQLite-Datenbank auf dem Gerät, ohne Server und ohne Abgleich. So startet die App beim ersten Mal. |
| Server | Auf einem Server hinter einer `api.php` (siehe [REST-API & Datenmodell](#rest-api--datenmodell)). Mehrere Geräte sehen denselben Stand. |

Für die Betriebsart „Server“ gibt es drei Arten der Anmeldung:

| Anmeldung | Was die App sendet |
|---|---|
| API - API-Key | Kopfzeile `X-API-Key` |
| API - mTLS (optional +API-Key) | Client-Zertifikat (`client.crt` und `client.key` als PEM), auf Wunsch zusätzlich `X-API-Key` |
| Cloudflare Access Header | `CF-Access-Client-Id` und `CF-Access-Client-Secret`, auf Wunsch zusätzlich `X-API-Key` |

- Die Basis-URL ist die vollständige Adresse der `api.php` und muss mit `https://` beginnen, zum Beispiel
  `https://example.org/schlaf-tracker/api.php`.
- Jede Anmeldeart hat ihre eigene Adresse und ihren eigenen Schlüssel. Ein Wechsel überschreibt nichts.
- Schlüssel und Token liegen im Schlüsselspeicher des Geräts (Android Keystore, iOS-Schlüsselbund), das
  Zertifikat im privaten Speicher der App. Adressen und die gewählte Betriebsart stehen in den gewöhnlichen
  Einstellungen der App.
- Im Programm steht keine Adresse und kein Schlüssel. Beim ersten Start sind alle Felder leer.
- „Verbindung testen“ ruft `action=status` auf. Lehnt der Server die Anmeldung ab (401 oder 403), führt die App
  in die Einstellungen.

## Einrichtung auf einem neuen Gerät

1. **Flutter 3.50.4** (Dart 3.14.4) installieren, genau diese Version; die Build-Prüfung auf GitHub nutzt dieselbe.
2. Repo klonen und im Ordner des Repos `flutter pub get` ausführen.
3. Für Android: Android-SDK und ein JDK ab Version 17. Für iOS: ein Mac mit Xcode und CocoaPods.
4. Zum Ausprobieren `flutter run` auf einem Gerät oder Emulator. Die App startet in der Betriebsart „Lokal“
   und braucht dafür keinen Server.

Es gibt keine Geheimnisse, die man zum Bauen braucht. Einen Schlüssel zum Signieren gibt es für diese App noch
nicht (siehe [Veröffentlichung](#veröffentlichung)); Release-Builds für Android signiert Flutter bis dahin mit
dem Debug-Schlüssel.

## Bauen und Testen

```bash
flutter pub get

# Vor jedem Commit
dart format .
flutter analyze
flutter test

# Builds ohne Signatur, wie in der Build-Prüfung
flutter build apk --debug
flutter build ios --release --no-codesign

# Beispieldaten für den Verlauf neu erzeugen (siehe „Verlauf“)
dart run tool/verlauf_beispiele.dart
```

- Die Tests brauchen kein Netz. Die Schnittstelle wird gegen einen eigenen Server auf `127.0.0.1` oder gegen
  erfundene Antworten geprüft, nie gegen einen echten Server.
- Der Test für mTLS erzeugt seine Zertifikate zur Laufzeit mit `openssl` und überspringt sich, wenn `openssl`
  fehlt. Im Repo liegt kein Zertifikat.
- Die lokale Datenbank läuft in den Tests über `sqflite_common_ffi`.
- **Build-Prüfung** ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)): bei jedem Pull Request und bei
  jedem Push auf einen `claude/`-Branch Format, Analyse und Tests, dazu eine Debug-APK und ein iOS-Build ohne
  Signatur. Kein Upload in einen Store.

## Architektur

Zustandsverwaltung mit `provider` und `ChangeNotifier`, keine Code-Erzeugung. HTTP über `HttpClient` aus
`dart:io`, weil das Client-Zertifikat einen eigenen `SecurityContext` braucht.

```
lib/
  main.dart, app.dart   Start der App und ihr Rahmen
  models/               Eintrag, Status und Liste so, wie die Schnittstelle sie liefert; Verlauf-Vertrag Version 1
  util/                 Berliner Zeit ohne Zeitzonen-Datenbank des Geräts; Texte für Dauern
  services/             Datenquellen hinter einer gemeinsamen Schnittstelle (siehe unten)
  settings/             Einstellungen, Betriebsart und Anmeldung, Schlüsselspeicher
  state/                Zustand der App: wach, schläft oder überfällig; Rückgängig, Liste, Meldungen
  theme/                Farben hell und dunkel, Schrift und Abstände aus dem Design Guide
  widgets/              Bausteine der Oberfläche und die Diagramme
  screens/              die Ansichten der App
  texte/                Erklärtexte „Aufbau API“ und „Aufbau Datenbank“ für die Einstellungen
tool/                   Werkzeug für die Beispieldaten, Quelle des App-Symbols
assets/verlauf/         Beispieldaten für den Verlauf im lokalen Modus
docs/                   Verlauf-Vertrag
```

Die Dienste unter `lib/services/`:

| Datei | Aufgabe |
|---|---|
| `schlaf_service.dart` | Gemeinsame Schnittstelle `SchlafService` aller Datenquellen. |
| `api_service.dart` | Anbindung an die `api.php` mit den drei Arten der Anmeldung. |
| `cert_source.dart` | Client-Zertifikat für mTLS im privaten Speicher der App. |
| `lokal_service.dart` | Betriebsart „Lokal“: SQLite auf dem Gerät, Sicherung als JSON-Datei. |
| `regeln.dart` | Die Rechen- und Prüfregeln des Servers, mit denselben Fehlertexten und Codes. |
| `offline_service.dart`, `warteschlange.dart` | Warteschlange vor dem Server für Tipps ohne Verbindung. |
| `verlauf_beispiel.dart` | Lädt die Beispieldaten für den Verlauf aus den Assets. |
| `service_factory.dart` | Baut aus den Einstellungen den passenden Dienst. |
| `fehler.dart` | Die eine Ausnahme aller Dienste (`SchlafFehler`) mit dem Text für die Anzeige. |

Zeiten sind intern immer UTC. Anzeige, Tagesgrenzen und die Einteilung in Nacht und Tag gelten in
`Europe/Berlin`, auch wenn das Gerät in einer anderen Zeitzone steht.

## REST-API & Datenmodell

Die Basis-URL aus den Einstellungen ist die Adresse der `api.php`; die App hängt `?action=…` an. Alle Antworten
sind JSON. Die App nutzt diese Aufrufe:

| Aufruf | Zweck |
|---|---|
| `GET ?action=status` | Stand: `{laeuft, eintrag \| null, wach_seit \| null, heute: {minuten, tag_minuten, schlaefchen}}` |
| `GET ?action=list&limit=30&vor=<id>` | `{eintraege: […], weitere: bool}`, neueste zuerst; `limit` 1 bis 200; `vor` blättert zu älteren Einträgen |
| `GET ?action=verlauf&zeitraum=7t\|30t\|6m\|1j` | Fertig gerechnete Diagrammdaten nach dem [Verlauf-Vertrag](docs/verlauf-vertrag.md), Version 1 |
| `POST ?action=start` | Schlaf beginnen; Körper leer oder `{"beginn": …}`. Läuft schon einer: 409 |
| `POST ?action=stop` | Laufenden Schlaf beenden; Körper leer oder `{"ende": …}`. Läuft keiner: 409 |
| `POST ?action=unterbrechung` | Zähler ändern: `{"grund": "stillen" \| "windel" \| "sonstiges", "schritt": 1 \| -1, "id"?}`; ohne `id` am laufenden Schlaf |
| `POST ?action=add` | Fertigen Schlaf eintragen: `{"beginn", "ende", "unterbr_stillen"?, "unterbr_windel"?, "unterbr_sonstiges"?, "notiz"?}` |
| `POST ?action=update` | `{"id", …}` wie `add`, nur genannte Felder ändern sich; `"ende": null` öffnet den neuesten Eintrag wieder |
| `POST ?action=delete` | Eintrag löschen: `{"id"}` |

Schreibende Aufrufe antworten mit `{"ok": true, "eintrag": {…}}`, `delete` mit `{"ok": true, "removed": id}`.
Der Server kennt außerdem `GET ?action=last` (der neueste Eintrag); die App braucht ihn nicht.

### Aufbau eines Eintrags

Ein Eintrag sieht in allen Antworten gleich aus (erfundene Werte):

```json
{"id": 12, "beginn": "2026-12-01T20:05:00+01:00", "ende": "2026-12-02T06:40:00+01:00",
 "laeuft": false, "ueberfaellig": false, "dauer_minuten": 635, "art": "nacht",
 "unterbr_stillen": 3, "unterbr_windel": 1, "unterbr_sonstiges": 0, "unterbrechungen": 4, "notiz": null}
```

- **Zeiten:** Der Server antwortet mit ISO 8601 und Berliner Versatz, auf volle Minuten. Die App sendet
  ISO 8601 in UTC (`2026-12-01T19:05:00Z`); das ist auch in der Nacht der Zeitumstellung eindeutig.
- **`ende`:** `null`, solange der Schlaf läuft (`laeuft: true`).
- **`art`:** `nacht`, wenn der Beginn zwischen 19:00 und 05:59 Berliner Zeit liegt, sonst `tag`.
- **`ueberfaellig`:** Ein laufender Schlaf wurde seit über 24 Stunden nicht beendet. `dauer_minuten` bleibt
  dann bei 1440 stehen; die App bietet „Ende eintragen“ und „Eintrag löschen“ an.
- **Zähler:** je Grund 0 bis 20, `unterbrechungen` ist ihre Summe. Ein `schritt: -1` bei 0 bleibt 0.
- **`notiz`:** höchstens 200 Zeichen oder `null`.
- **`heute`** im Stand: aller Schlaf am heutigen Berliner Kalendertag in Minuten (an Mitternacht geteilt, der
  laufende bis jetzt), davon am Tag (`tag_minuten`) und die Zahl der Tagschläfchen, die heute begannen.

### Fehlercodes

Fehler kommen als `{"error": "…"}` mit deutschem Text. Die App zeigt diesen Text an.

| Code | Wann |
|---|---|
| 400 | Ungültige Eingabe: Ende vor Beginn, über 24 Stunden, Zukunft (5 Minuten Toleranz), Zähler außerhalb 0 bis 20, Notiz über 200 Zeichen, `stop` in der Minute des Beginns, `stop` ohne Ende bei überfälligem Schlaf, unbekannter Zeitraum |
| 401 | Ohne gültige Anmeldung |
| 404 | Unbekannte `id` oder unbekannte Aktion |
| 409 | Es läuft schon einer, es läuft keiner, der Zeitraum überschneidet sich mit einem anderen Eintrag, oder nur der neueste Eintrag lässt sich wieder öffnen |

Ein 409 bei „Schläft jetzt“ heißt meist, dass auf einem zweiten Gerät schon getippt wurde. Die App holt den
Stand beim Öffnen und beim Zurückkehren neu.

### Lokale Tabelle

In der Betriebsart „Lokal“ liegen die Einträge in der SQLite-Datei `schlaf.db`, mit denselben Feldern wie auf
dem Server:

`schlaf_entries(id, beginn, ende, unterbr_stillen, unterbr_windel, unterbr_sonstiges, notiz, created_at, updated_at)`

Zeiten stehen als Text in UTC. Die Regeln des Servers (höchstens ein laufender Schlaf, keine Überschneidung,
nichts in der Zukunft und so weiter) setzt die App hier selbst durch und meldet Fehler mit denselben Texten.
Die Einträge lassen sich als JSON-Datei sichern und wieder einlesen; das Einlesen **ersetzt** den Bestand.

### Eigenen Server einrichten

Die Server-Seite gehört nicht zu diesem Repo. Wer einen eigenen Server betreiben will, braucht HTTPS, PHP und
MariaDB oder MySQL, diese Tabelle (eine je Familie, in einer eigenen Datenbank) und eine `api.php`, die die
Aufrufe oben beantwortet und die Anmeldung prüft (Kopfzeile `X-API-Key`, sonst `401`). Dieselbe Anleitung steht
in der App in den Einstellungen unter „Aufbau API“ und „Aufbau Datenbank“.

```sql
CREATE TABLE IF NOT EXISTS `schlaf_entries` (
  `id`                INT UNSIGNED     NOT NULL AUTO_INCREMENT,
  `beginn`            DATETIME         NOT NULL,              -- UTC, volle Minuten
  `ende`              DATETIME         NULL DEFAULT NULL,     -- NULL = der Schlaf läuft noch
  `unterbr_stillen`   TINYINT UNSIGNED NOT NULL DEFAULT 0,    -- Unterbrechungen je Grund, 0 bis 20
  `unterbr_windel`    TINYINT UNSIGNED NOT NULL DEFAULT 0,
  `unterbr_sonstiges` TINYINT UNSIGNED NOT NULL DEFAULT 0,
  `notiz`             VARCHAR(200)     NULL DEFAULT NULL,
  -- 1, solange ende NULL ist, sonst NULL: Der eindeutige Schlüssel darauf
  -- erlaubt höchstens einen laufenden Schlaf.
  `laeuft`            TINYINT UNSIGNED AS (IF(`ende` IS NULL, 1, NULL)) PERSISTENT,
  `created_at`        DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`        DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_schlaf_entries_laeuft` (`laeuft`),
  KEY `idx_schlaf_entries_beginn` (`beginn`),
  KEY `idx_schlaf_entries_ende` (`ende`),
  CONSTRAINT `chk_schlaf_entries_spanne`
    CHECK (`ende` IS NULL OR (`ende` > `beginn` AND TIMESTAMPDIFF(SECOND, `beginn`, `ende`) <= 86400)),
  CONSTRAINT `chk_schlaf_entries_zaehler`
    CHECK (`unterbr_stillen` <= 20 AND `unterbr_windel` <= 20 AND `unterbr_sonstiges` <= 20),
  CONSTRAINT `chk_schlaf_entries_notiz`
    CHECK (`notiz` IS NULL OR CHAR_LENGTH(TRIM(`notiz`)) BETWEEN 1 AND 200)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

`PERSISTENT` ist die Schreibweise von MariaDB; MySQL schreibt an dieser Stelle `STORED`. Was die Datenbank nicht
prüfen kann, muss die `api.php` prüfen: keine Überschneidung mit anderen Einträgen, nichts in der Zukunft, nur
der neueste Eintrag lässt sich wieder öffnen. `art`, `dauer_minuten`, `ueberfaellig`, `wach_seit` und `heute`
rechnet der Server bei jeder Antwort aus; sie stehen nicht in der Tabelle.

## Offline-Verhalten

In der Betriebsart „Server“ bleibt die App ohne Verbindung benutzbar:

- **Gemerkt werden** „Schläft jetzt“, „Aufgewacht“, Tipps auf die Zähler am laufenden Schlaf und das
  Zurücknehmen des eben begonnenen Schlafs, jeweils mit ihrer Uhrzeit. Die App reicht sie später der Reihe nach
  mit `beginn` und `ende` nach.
- **Nur was den Server nachweislich nicht erreicht hat**, kommt in die Warteschlange. Reißt die Verbindung
  mitten in einer Anfrage ab, ist unklar, ob sie ankam; ein zweiter Versuch könnte einen zweiten Eintrag
  anlegen. Die App meldet das dann, statt zu raten.
- **Solange etwas wartet**, zeigt die App den erwarteten Stand (letzter Stand des Servers plus gemerkte Tipps)
  und einen Hinweis, dass etwas auf Verbindung wartet.
- **Lehnt der Server einen Tipp beim Nachreichen ab** (400, 404 oder 409, etwa weil auf einem zweiten Gerät
  schon getippt wurde), verwirft die App ihn und alles, was daran hing, zeigt eine Meldung und danach den Stand
  des Servers.
- **Nachtragen, Bearbeiten und Löschen älterer Einträge** gehen nur mit Verbindung.

Die Warteschlange liegt auf dem Gerät und übersteht einen Neustart. Jede Verbindung (Anmeldeart und Adresse)
hat ihre eigene; ein Wechsel des Servers erbt keine Tipps. In der Betriebsart „Lokal“ gibt es keine
Warteschlange, dort wird immer sofort gespeichert.

## Verlauf

**Der Server rechnet alle Zahlen aus, die App zeichnet nur.** Das Format steht in
[`docs/verlauf-vertrag.md`](docs/verlauf-vertrag.md) (Version 1, `app` `schlaf`). Kommt auf dem Server ein
Diagramm dazu, erscheint es ohne neue Version der App.

Für den Schlaf liefert der Server:

| Diagramm | Inhalt |
|---|---|
| `schlaf` | Schlaf pro Tag in Stunden, gestapelt Nacht und Tag |
| `unterbrechungen` | Unterbrechungen pro Nacht, gestapelt Stillen, Windel und Sonstiges |
| `laengster` | Längster Schlaf am Stück in Stunden |
| `gruende` | Gründe der Unterbrechungen als Ring, nur wenn es im Zeitraum welche gab |

Dazu drei Kennzahlen: „Ø Schlaf pro Tag“, „Längster Schlaf“ und „Ø Unterbrechungen pro Nacht“. Wie ein Schlaf
über Mitternacht den Tagen zugeordnet wird, steht im Vertrag im Abschnitt „Schlaf: Zuordnung zu Tagen“.

**Betriebsart „Lokal“:** Die App rechnet auch hier nichts selbst. Sie zeigt fest mitgelieferte, erfundene
Beispieldaten (`assets/verlauf/schlaf-7t.json`, `-30t`, `-6m`, `-1j`) und kennzeichnet sie als Beispiel. Die
Dateien erzeugt `tool/verlauf_beispiele.dart`: Das Werkzeug denkt sich ein halbes Jahr Schlaf aus und wertet
ihn so aus wie der Server. Zufallsstart und Stichtag stehen fest, ein Test vergleicht die Dateien im Repo mit
dem Ergebnis des Werkzeugs.

## App-Symbol

Mond mit „z“ (das Symbol `sleep` aus dem Design Guide) in Weiß auf dem Farbverlauf der Familie. Quelle für alle
Größen ist [`tool/app-symbol.svg`](tool/app-symbol.svg). Android nutzt ein adaptives Symbol aus Vektoren
(`android/app/src/main/res/drawable/ic_launcher_*.xml`) mit einfarbiger Fassung, dazu PNG-Dateien als Rückfall;
iOS die PNG-Dateien unter `ios/Runner/Assets.xcassets/AppIcon.appiconset/` (ohne Transparenz).

## Uhren

Es gibt noch keine App für Wear OS oder watchOS. Sie kommen später als eigener Schritt.

## Veröffentlichung

Es gibt noch keinen Release-Workflow. Vorher muss die App in der Play Console und in App Store Connect
angelegt werden (Kennung `org.dwarftsch.schlaf`); erst dann lassen sich Signatur und Upload einrichten.

Die Version steht in `pubspec.yaml` (`version: 1.0.0+1`, hinter dem Plus die Build-Nummer). Bei jedem Upload
für iOS muss sie steigen.

## Was nie ins Repo darf

- Schlüssel und Passwörter: API-Keys, Client-ID und Client-Secret von Cloudflare Access.
- Zertifikate und private Schlüssel: `client.crt`, `client.key`, andere PEM- oder P12-Dateien.
- Alles zum Signieren und Hochladen: `key.properties`, Keystores (`*.jks`, `*.keystore`), Schlüssel für
  App Store Connect (`*.p8`), Dienstkonto-Dateien der Play Console.
- Adressen echter Server und echte Daten einer Familie, auch nicht in Tests, Beispielen oder Bildern.
  Beispiele nutzen erfundene Werte und Adressen wie `example.org`.

Die `.gitignore` deckt `key.properties` und Keystores ab. Kommt eine neue Art von Geheimnis dazu, zuerst dort
eintragen, dann die Datei anlegen.

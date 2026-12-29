# Schläfchen-Tracker (Flutter)

App für Android und iOS aus einem gemeinsamen Code, dazu je eine kleine App für Wear OS und die Apple Watch:
den Schlaf des Babys festhalten, mit Beginn, Ende und Unterbrechungen (Stillen, Windel, Sonstiges). Eine lange
Nacht mit ein paar Mal Anlegen ist **ein** Schlaf mit Unterbrechungen, nicht mehrere kurze.

- Ein Tipp auf „Schläft jetzt“ beginnt einen Schlaf, „Aufgewacht“ beendet ihn; beides lässt sich zurücknehmen.
- Während des Schlafs zählen drei Zähler die Unterbrechungen. Jeder Tipp speichert sofort.
- Die App zeigt, seit wann das Baby wach ist oder schläft, die Summe von heute und die letzten Einträge.
- Einträge lassen sich auf einer eigenen Seite nachtragen, bearbeiten und löschen.
- Die Ansicht „Verlauf“ zeigt Diagramme über 7 Tage, 30 Tage, 6 Monate und 1 Jahr.
- Auf der Uhr reichen zwei Tipps: „Schläft jetzt“ und „Aufgewacht“, dazu die Zähler (siehe [Uhren](#uhren)).

Die App gehört zur Familie der Tracker-Apps (Wickel, Stillzeit, Medikamente und weitere) und ist deren erste
in Flutter. Sie folgt demselben Design Guide „Minze & Honig“ und spricht mit derselben Art von Server.
Paketname `schlaf`, Kennung `org.dwarftsch.schlaf` auf beiden Plattformen.

---

## Bedienung

Die Startseite hat oben den Kopf mit „Aktualisieren“ und „Einstellungen“, darunter den Umschalter
„Eintragen | Verlauf“.

- **Eintragen:** oben der Zustand („Wach seit …“ oder „Schläft seit …“) mit dem großen Knopf „Schläft jetzt“ oder
  „Aufgewacht“. Nach dem Tipp erscheint eine Zeile mit „Rückgängig“. Während des Schlafs stehen darunter die drei
  Zähler, dann die Zeile „Heute“ und die Liste „Letzte Einträge“ mit „Nachtragen“ und „Ältere anzeigen“. Läuft
  ein Schlaf seit über 24 Stunden, ersetzt ein Hinweis mit „Ende eintragen“ und „Eintrag löschen“ den großen Knopf.
- **Nachtragen und Bearbeiten** sind eine eigene Seite, kein Dialog: Beginn und Ende (Tag und Uhrzeit, in
  Berliner Zeit), die drei Zähler, Notiz, „Speichern“ und beim Bearbeiten „Löschen“ mit Rückfrage. Der Stift an
  einem Eintrag öffnet sie; „Schläft weiter“ am neuesten beendeten Eintrag lässt ihn ohne Umweg wieder laufen.
- **Verlauf:** Zeitraum-Schalter 7 T · 30 T · 6 M · 1 J, Kennzahlen und Diagramme, siehe [Verlauf](#verlauf).
  „Aktualisieren“ im Kopf lädt hier nur den Verlauf neu.
- **Einstellungen:** eigene Seite mit Betriebsart, Anmeldung, „Verbindung testen“, in der Betriebsart „Lokal“
  der Sicherung, dazu die Erklärtexte „Aufbau API“ und „Aufbau Datenbank“, die Version und die Lizenzen.
- Meldungen („Aufgewacht nach …“, verworfene Tipps) erscheinen kurz am unteren Rand. Die App folgt der hellen
  oder dunklen Darstellung des Systems und der dort eingestellten Schriftgröße.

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
- „Verbindung testen“ ruft `action=status` auf. Lehnt der Server die Anmeldung ab (401 oder 403), bietet die
  App den Weg in die Einstellungen an.
- Was die App sendet und was ein Server verlangt, ist zweierlei. Der Server der Entwickler lässt eine Anfrage
  mit gültigem Client-Zertifikat ohne Key durch (das Zertifikat prüft der Webserver). In jedem anderen Fall
  verlangt er den Key, auch hinter Cloudflare Access, denn dessen Kopfzeilen prüft Cloudflare und nicht die
  `api.php`. Sonst antwortet er mit `401` und `{"error": "Unauthorized"}`.

## Einrichtung auf einem neuen Gerät

1. **Flutter 3.50.4** (Dart 3.14.4) installieren, genau diese Version; die Build-Prüfung auf GitHub nutzt dieselbe.
2. Repo klonen und im Ordner des Repos `flutter pub get` ausführen.
3. Für Android: Android-SDK und ein JDK ab Version 17. Für iOS: ein Mac mit Xcode; für die Apple Watch gehört
   dort die Plattform watchOS dazu (Xcode, Einstellungen, „Components“).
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

# Wear OS: Tests samt Bildschirmfotos und Debug-APK (nach einem Flutter-Build für Android,
# der gradlew und local.properties anlegt)
cd android && ./gradlew :wear:testDebugUnitTest :wear:assembleDebug

# Handy antwortet der Uhr, auch ohne offene App: Probe im Emulator oder am Gerät (Debug-APK)
tool/uhr_probe.sh

# Apple Watch: Tests im watchOS-Simulator (auf einem Mac, nach `flutter pub get`); der Name
# ist der eines installierten Simulators, siehe `xcrun simctl list devices available`
xcodebuild test -project ios/Runner.xcodeproj -scheme SchlafWatch \
  -destination 'platform=watchOS Simulator,name=<Simulator>' CODE_SIGNING_ALLOWED=NO

# iPhone antwortet der Uhr, auch ohne offene App: Tests im iOS-Simulator
xcodebuild test -workspace ios/Runner.xcworkspace -scheme Runner \
  -destination 'platform=iOS Simulator,name=<Simulator>' -only-testing:RunnerTests
```

- Die Tests brauchen kein Netz. Die Schnittstelle wird gegen einen eigenen Server auf `127.0.0.1` oder gegen
  erfundene Antworten geprüft, nie gegen einen echten Server.
- Der Test für mTLS erzeugt seine Zertifikate zur Laufzeit mit `openssl` und überspringt sich, wenn `openssl`
  fehlt. Im Repo liegt kein Zertifikat.
- Die lokale Datenbank läuft in den Tests über `sqflite_common_ffi`.
- Die Tests der Uhr-Apps stellen Handy und Server nach; auch sie brauchen kein Netz und kein zweites Gerät.
- **Build-Prüfung** ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)): bei jedem Pull Request und bei
  jedem Push auf einen `claude/`-Branch drei Läufe. Kein Upload in einen Store.
  - *Android:* Format, Analyse und Tests, die Debug-APK, dazu die Wear-OS-App mit ihren Tests und Bildschirmfotos.
  - *Emulator:* startet die Debug-APK in einem Android-Emulator und stellt mit `tool/uhr_probe.sh` die Anfragen
    der Uhr nach, bei geschlossener und bei offener App.
  - *Apple (macOS):* die Tests der Apple-Watch-App im watchOS-Simulator mit ihren Bildschirmfotos, der iOS-Build
    ohne Signatur samt Prüfung, dass die Uhr-App eingebettet ist und dieselbe Version trägt, und `RunnerTests` im
    iOS-Simulator (das iPhone antwortet der Uhr). Alles in einem Lauf, weil Runner mit macOS knapp sind.

  Die Bildschirmfotos beider Uhren (erfundene Daten) liegen als Artefakt am Lauf.

## Architektur

Zustandsverwaltung mit `provider` und `ChangeNotifier`, keine Code-Erzeugung. HTTP über `HttpClient` aus
`dart:io`, weil das Client-Zertifikat einen eigenen `SecurityContext` braucht.

```
lib/
  main.dart, app.dart   Start der App und ihr Rahmen (Theme, Bereitstellung von Einstellungen, Zustand, Uhr)
  models/               Eintrag, Status und Liste so, wie die Schnittstelle sie liefert; Verlauf-Vertrag Version 1
  util/                 Berliner Zeit ohne Zeitzonen-Datenbank des Geräts; Texte für Dauern; Skala der Diagramme
  services/             Datenquellen hinter einer gemeinsamen Schnittstelle (siehe unten)
  settings/             Einstellungen, Betriebsart und Anmeldung, Schlüsselspeicher
  state/                Zustand der App: wach, schläft oder überfällig; Rückgängig, Liste, Meldungen, Verlauf laden
  theme/                Farben hell und dunkel, Schrift und Maße aus dem Design Guide
  widgets/              Bausteine der Oberfläche („Mh…“) und die Diagramme
  screens/              die Seiten der App und was nur sie brauchen
  texte/                Erklärtexte „Aufbau API“ und „Aufbau Datenbank“, Name und Version, Lizenz der Schrift
  uhr/                  Gegenstück der Uhr-Apps: beantwortet ihre Anfragen über den Zustand der App
android/wear/           Wear-OS-App (Kotlin, Compose), eigenes Modul neben android/app
ios/SchlafWatch/        Apple-Watch-App (SwiftUI), eigenes Target im Xcode-Projekt; Tests in ios/SchlafWatchTests/
tool/                   Werkzeug für die Beispieldaten, Quelle des App-Symbols
assets/                 Symbole (`icons/`), Schrift Figtree (`fonts/`), Beispieldaten für den Verlauf (`verlauf/`)
docs/                   Verlauf-Vertrag
```

Die Oberfläche unter `lib/screens/`, `lib/widgets/`, `lib/theme/` und `lib/texte/`:

| Datei | Aufgabe |
|---|---|
| `screens/start_screen.dart` | Startseite: Kopf, Umschalter „Eintragen \| Verlauf“, Meldungen am unteren Rand. |
| `screens/eintragen_ansicht.dart` | Reiter „Eintragen“: Zustand, großer Knopf, Rückgängig, Zähler, „Heute“, letzte Einträge. |
| `screens/eintrag_zeile.dart` | Ein Schlaf in der Liste, mit Stift und „Schläft weiter“. |
| `screens/bearbeiten_screen.dart` | Eigene Seite „Schlaf nachtragen“ und „Schlaf bearbeiten“, auch „Ende eintragen“ und Löschen. |
| `screens/verlauf_screen.dart` | Reiter „Verlauf“: Zeitraum-Schalter, Laden, Fehler, „Stand: …“, Beispieldaten. |
| `screens/einstellungen_screen.dart` | Betriebsart, Anmeldung, Zertifikat, „Verbindung testen“, Sicherung, Info. |
| `screens/erklaerung_screen.dart` | Zeigt einen Erklärtext zum Lesen und Kopieren. |
| `screens/wege.dart` | Öffnet Einstellungen, Bearbeiten und Erklärtexte als eigene Seiten. |
| `screens/datei_dienst.dart`, `screens/app_uhr.dart` | Dateiauswahl und Uhr der Oberfläche; in Tests nachgestellt. |
| `widgets/mh.dart` | Ein Import für Theme und alle Bausteine. |
| `widgets/mh_kopf.dart`, `mh_knoepfe.dart`, `mh_felder.dart`, `mh_zaehler.dart`, `mh_dialoge.dart`, `mh_symbol.dart` | Kopf und „Zurück“, Knöpfe, Eingabefelder, Zähler mit Minus und Plus, Rückfrage und kurze Meldung, Liniensymbole. |
| `widgets/mh_bausteine.dart` | Segmentschalter, Karte, Listenzeile, Gruppenlabel, Marke, Meldungsleiste, Leerzustand, Ladeanzeige, Auswahl- und Schalterzeile. |
| `widgets/mh_diagramm.dart` | Verlauf zeichnen: Kennzahlen, Balken, Kurve, Ring, Legende, Hinweis beim Antippen, „Werte als Tabelle“. |
| `widgets/mh_diagramm_maler.dart` | Die Zeichner (`CustomPainter`) und ihre Maße; keine Diagramm-Bibliothek. |
| `theme/mh_farben.dart`, `mh_typo.dart`, `mh_theme.dart` | Rollen-Farben hell und dunkel samt `data-1` bis `data-6`, Schriftstile in Figtree, Maße und das Theme. |
| `texte/aufbau_api.dart`, `aufbau_datenbank.dart`, `erklaerung.dart` | Die beiden Erklärtexte und ihr Aufbau aus Abschnitten. |
| `texte/app_info.dart`, `lizenzen.dart` | Titel, Anzeigename und Version; Lizenz der Schrift für die Lizenzseite. |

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
| `verlauf_ablauf.dart` | Verlauf laden: Antwort des Servers lesen und je Verbindung und Zeitraum merken; ohne Verbindung der letzte Stand. |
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
- **Der Verlauf** zeigt ohne Verbindung die zuletzt geladene Antwort des gewählten Zeitraums mit „Stand: …“
  (Datum und Uhrzeit des Abrufs). Wurde der Zeitraum mit dieser Verbindung noch nie geladen, steht dort ein Satz
  statt leerer Diagramme.

Die Warteschlange liegt auf dem Gerät und übersteht einen Neustart. Jede Verbindung (Anmeldeart und Adresse)
hat ihre eigene; ein Wechsel des Servers erbt keine Tipps. In der Betriebsart „Lokal“ gibt es keine
Warteschlange, dort wird immer sofort gespeichert.

## Verlauf

**Der Server rechnet alle Zahlen aus, die App zeichnet nur.** Das Format steht in
[`docs/verlauf-vertrag.md`](docs/verlauf-vertrag.md) (Version 1, `app` `schlaf`). Die App zeichnet jedes
Diagramm der Antwort in deren Reihenfolge; kommt auf dem Server eines dazu, erscheint es ohne neue Version der
App. Arten, die sie nicht kennt, überspringt sie.

Die Ansicht folgt dem Design Guide (Abschnitt „Diagramme“) und den Bausteinen der Schwester-Apps:

- **Zeiträume:** 7 T, 30 T (Vorgabe), 6 M und 1 J. Jeder Wechsel lädt neu; die Wahl bleibt beim Wechsel zu
  „Eintragen“ erhalten, solange die App läuft.
- **Arten:** Balken (gestapelt oder einzeln, `null` bleibt eine Lücke, optionale Hilfslinie, hervorgehobene
  Balken), Kurve (gebündelt mit Unterbrechung bei `null`, oder zeitgetreu aus `punkte`) und Ring mit der Summe in
  der Mitte. Gezeichnet wird mit `CustomPainter`, ohne Diagramm-Bibliothek und ohne Animation.
- **Achsen:** die y-Achse hat vier gleiche Schritte bis zu einer runden Obergrenze; die x-Beschriftung kommt aus
  `achse[].label` und wird ausgedünnt, wenn es eng wird. Das laufende Bündel ist leicht zurückgenommen.
- **Farben:** nur die Tokens `data-1` bis `data-6` aus dem Theme, hell und dunkel.
- **Antippen:** Ein Tipp auf einen Balken oder Punkt zeigt daneben `achse[].lang` und die Werte aller Reihen,
  bei gestapelten Balken auch die Summe. Ein zweiter Tipp schließt den Hinweis.
- **Werte als Tabelle:** unter jedem Balken- und Kurvendiagramm zum Aufklappen. Beim Ring steht jeder Wert mit
  seinem Anteil schon in der Legende.
- **Vorleseprogramme:** Jedes Diagramm trägt einen Text mit Titel, Zeitraum, höchstem und letztem Wert; die
  einzelnen Werte liest die Tabelle zeilenweise vor.
- **Zustände:** Ladeanzeige; bei einem Fehler dessen Text mit „Erneut versuchen“ (bei 401 auch „Einstellungen
  öffnen“); „noch keine Daten“, wenn kein Diagramm Werte hat; ein Hinweis auf ein Update der App, wenn der
  Server eine andere `version` liefert. Kennt der Server `action=verlauf` nicht, meldet das nur diese Ansicht.
- **Ohne Verbindung** (Betriebsart „Server“): Die App merkt sich je Verbindung und Zeitraum die zuletzt
  geladene Antwort und zeigt sie mit „Stand: …“. Fehler des Servers (401, 400, 404) überdecken nie einen alten
  Stand, sie werden gemeldet.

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

Zur App gehören zwei kleine Uhr-Apps: für **Wear OS** (`android/wear`, Kotlin mit Compose) und für die
**Apple Watch** (`ios/SchlafWatch`, SwiftUI ab watchOS 10). Flutter läuft auf Uhren nicht; beide sind deshalb
native Apps, gebaut wie die Uhr-Apps der Schwester-Apps. Sie sehen gleich aus und können dasselbe:

- oben der Zustand („Wach seit …“ oder „Schläft seit …“) mit der mitlaufenden Dauer,
- die eine Hauptaktion: „Schläft jetzt“ oder „Aufgewacht“,
- nach dem Tipp „Rückgängig“,
- während des Schlafs die drei Zähler mit Minus und Plus; jeder Tipp speichert sofort,
- die Summe von heute, „Aktualisieren“ und der Weg zur Ansicht „Verbindung“.

Nachtragen, Bearbeiten, Löschen und der Verlauf bleiben auf dem Handy. Läuft ein Schlaf seit über 24 Stunden,
zeigt die Uhr statt der Hauptaktion den Hinweis, das Ende am Handy einzutragen.

### Woher die Uhr ihre Daten hat

Die Uhr speichert keine Einträge. Es gibt zwei Wege:

| Weg | Wann | Was passiert |
|---|---|---|
| Über das Handy | Vorgabe; in der Betriebsart „Lokal“ der einzige | Die Uhr schickt die Anfrage an die Handy-App. Die führt sie mit ihrer Betriebsart aus, samt Warteschlange und „Rückgängig“, und antwortet mit dem Stand. |
| Direkt | Nach „Übernehmen“ in der Ansicht „Verbindung“ der Uhr, nur in der Betriebsart „Server“ | Die Uhr holt Adresse und Anmeldung vom Handy und spricht die `api.php` danach selbst an, auch ohne Handy in der Nähe. |

- **Die Handy-App muss dafür nicht offen sein.** Android startet für die Anfrage den Dienst `UhrAnfrageDienst`,
  iOS weckt die App im Hintergrund. Läuft die Oberfläche nicht, startet der native Teil (`UhrZentrale`) nur den
  Einstieg `uhrMain` aus `lib/main.dart`: einen Motor ohne Oberfläche mit denselben Einstellungen. Er endet
  30 Sekunden nach der letzten Anfrage oder sobald die App selbst startet. Ist die App offen, beantwortet sie
  die Anfrage selbst, und der Tipp der Uhr erscheint sofort.
- **Ausweichen:** Erreicht die Uhr den Server auf dem direkten Weg nachweislich nicht (kein Netz, Cloudflare
  Access weist sie am Rand ab), nimmt sie für diese Anfrage den Weg über das Handy und sagt das. Ist dagegen
  unklar, ob ein Tipp ankam, wiederholt sie ihn nicht; sonst könnte ein zweiter Eintrag entstehen. Beim
  Ausweichen nennt die Uhr dem Handy die Adresse ihres Servers. Nutzt das Handy inzwischen eine andere
  Datenquelle, lehnt es ab, statt den Tipp dort einzutragen.
- **Anmeldung auf dem direkten Weg:** API-Key, Cloudflare Access und mTLS wie auf dem Handy. Für mTLS muss der
  Schlüssel ohne Passwort als PKCS#8 oder PKCS#1 vorliegen; die Apple Watch kann nur RSA-Schlüssel nutzen.
- **Ablage auf der Uhr:** nur die übernommene Verbindung. Wear OS legt sie im privaten Speicher der App ab, die
  Apple Watch im Schlüsselbund. „Entfernen“ in der Ansicht „Verbindung“ löscht sie wieder.

### Protokoll zwischen Uhr und Handy

JSON als Text, auf beiden Plattformen gleich (`lib/uhr/uhr_bruecke.dart`). Wear OS schickt ihn als Anfrage der
Data-Layer-API (`MessageClient.sendRequest`, Pfad `/schlaf/anfrage`, Fähigkeit `schlaf_handy_app`), die Apple
Watch über WatchConnectivity (`sendMessage` mit den Feldern `anfrage` und `antwort`).

```
Anfrage:  {"action": "…", "arguments": {…}}
Antwort:  {"ok": true, "version": 1, "data": {…}}
          {"ok": false, "version": 1, "error": "…", "data": {…}}
```

| `action` | `arguments` | Zweck |
|---|---|---|
| `status` | – | Stand neu laden |
| `start` | – | „Schläft jetzt“ |
| `stop` | – | „Aufgewacht“ |
| `unterbrechung` | `grund`, `schritt` (1 oder -1) | Zähler am laufenden Schlaf |
| `rueckgaengig` | `art` (`start` oder `stop`), `id` | Den genannten Tipp zurücknehmen |
| `verbindung` | – | Adresse und Anmeldung zum Übernehmen; in der Betriebsart „Lokal“ nur `{"mode": "lokal"}` |

Bis auf `verbindung` steht in `data` der Stand: `status` (wie `action=status` der Schnittstelle),
`rueckgaengig` (`{"art", "id"}` oder `null`), `wartend` (Tipps, die auf dem Handy auf den Server warten) und
`meldung` (zum Beispiel „Aufgewacht nach 45 Min“). Bei einem Fehler steht der zuletzt bekannte Stand daneben.
Jeder Aufruf darf `server` nennen (siehe „Ausweichen“). Eine Anfrage, die das Handy nicht kennt, beantwortet es
mit dem Hinweis, beide Apps zu aktualisieren.

### Aufbau

| Datei | Aufgabe |
|---|---|
| `lib/uhr/uhr_bruecke.dart`, `uhr_kanal.dart` | Beantwortet die Anfragen über `AppState`; Kanal zum nativen Teil. |
| `android/app/…/uhr/UhrAnfrageDienst.kt`, `UhrZentrale.kt` | Android: Anfragen der Uhr annehmen, an die laufende App oder einen Motor ohne Oberfläche reichen. |
| `ios/Runner/UhrZentrale.swift` | iOS: dasselbe über WatchConnectivity. |
| `android/wear/…/SchlafWearApp.kt`, `ios/SchlafWatch/ContentView.swift` | Die Oberfläche der Uhr. |
| `…/UhrModell` | Zustand der Oberfläche; Tipps laufen nacheinander. |
| `…/Ablauf` | Wahl des Wegs (direkt, sonst Handy) und was die Anzeige aus Antworten und Fehlern macht. |
| `…/HandyQuelle`, `DatenschichtFunk` bzw. `WatchFunk` | Der Weg über das Handy und sein Transport. |
| `…/DirektQuelle`, `ServerVerbindung`, `ClientZertifikat` bzw. `ClientIdentitaet` | Der direkte Weg zum Server und die übernommene Verbindung. |
| `…/ui/MhTheme.kt`, `MhUhr.swift` | Farben und Schrift der Uhr aus dem Design Guide. |

**Gestaltung** nach dem Design Guide „Minze & Honig“, Abschnitt „Uhren“: nur die Dunkel-Rollen, Figtree,
Flächen neutral statt Pastell, die Datenfarbe allein am kleinen Symbol über dem Zustand (Schlaf in Minze, wach
in Honig), eine Hauptaktion je Ansicht, die Liniensymbole des Guides statt Material-Icons oder SF Symbols. Der
schwarze Grund beider Plattformen bleibt. Das watchOS-Target benutzt kein UIKit. Figtree bindet die
Apple-Watch-App aus `assets/fonts/` ein; Wear OS braucht die Schrift als Ressource unter eigenem Namen.

**Bildschirmfotos** entstehen in den Tests, mit erfundenen Daten und ohne zweites Gerät: für Wear OS zeichnet
`BildschirmfotoTest` jede Ansicht über Robolectric auf einer runden Anzeige nach `build/wear/bildschirmfotos/`,
für die Apple Watch hängt `BildschirmfotoTests` die gezeichneten Ansichten an das Testergebnis. Im Debug-Build
starten beide Apps auch selbst mit diesen Daten (`-MhBildschirmfoto schlaeft` bzw. `--es mh_bildschirmfoto
schlaeft`; siehe `Bildschirmfoto.swift` und `src/debug/…/Bildschirmfoto.kt`).

**Was die Tests abdecken und was nicht:** Die Tests der Uhr-Apps stellen Handy und Server nach. Dass die
Handy-App ohne Oberfläche antwortet, prüfen zwei weitere Tests ohne Uhr: auf Android `tool/uhr_probe.sh` im
Emulator (der Debug-Build hat dafür den Eingang `UhrProbe`, der eine Anfrage der Uhr nachstellt), auf iOS
`ios/RunnerTests/UhrZentraleTests.swift` im Simulator. Beide fragen die laufende App und einen Motor ohne
Oberfläche und prüfen, dass beide dieselbe Datenbank sehen. Nicht automatisch geprüft ist die Funkstrecke
selbst: dass Uhr und Handy einander über Bluetooth finden und dass das System die Handy-App für die Uhr im
Hintergrund weckt. Das zeigt erst ein Paar aus Uhr und Handy (oder zwei gekoppelte Simulatoren bzw. Emulatoren).

## Veröffentlichung

Es gibt noch keinen Release-Workflow. Vorher muss die App in der Play Console und in App Store Connect
angelegt werden (Kennung `org.dwarftsch.schlaf`); erst dann lassen sich Signatur und Upload einrichten.

Die Version steht in `pubspec.yaml` (`version: 1.0.0+1`, hinter dem Plus die Build-Nummer). Bei jedem Upload
für iOS muss sie steigen.

Die Uhr-Apps übernehmen diese Version:

- **Apple Watch:** Sie ist in die iPhone-App eingebettet und geht mit ihr in den Store
  (Kennung `org.dwarftsch.schlaf.watchkitapp`). App Store Connect verlangt dafür eigene Bildschirmfotos der Uhr.
- **Wear OS:** ein eigenes Bundle mit derselben Kennung `org.dwarftsch.schlaf`, in der Play Console unter dem
  Formfaktor „Wear OS“. Sein `versionCode` liegt um 1.000.000 über dem der Handy-App. Beide müssen mit demselben
  Schlüssel signiert sein; sonst verweigert die Data-Layer-API die Verbindung zwischen Uhr und Handy.

## Was nie ins Repo darf

- Schlüssel und Passwörter: API-Keys, Client-ID und Client-Secret von Cloudflare Access.
- Zertifikate und private Schlüssel: `client.crt`, `client.key`, andere PEM- oder P12-Dateien.
- Alles zum Signieren und Hochladen: `key.properties`, Keystores (`*.jks`, `*.keystore`), Schlüssel für
  App Store Connect (`*.p8`), Dienstkonto-Dateien der Play Console.
- Adressen echter Server und echte Daten einer Familie, auch nicht in Tests, Beispielen oder Bildern.
  Beispiele nutzen erfundene Werte und Adressen wie `example.org`.

Die `.gitignore` deckt `key.properties` und Keystores ab. Kommt eine neue Art von Geheimnis dazu, zuerst dort
eintragen, dann die Datei anlegen.

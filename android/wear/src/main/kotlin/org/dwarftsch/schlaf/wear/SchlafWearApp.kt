package org.dwarftsch.schlaf.wear

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import androidx.wear.compose.foundation.lazy.rememberScalingLazyListState
import androidx.wear.compose.material.Chip
import androidx.wear.compose.material.ChipDefaults
import androidx.wear.compose.material.CircularProgressIndicator
import androidx.wear.compose.material.CompactChip
import androidx.wear.compose.material.Icon
import androidx.wear.compose.material.PositionIndicator
import androidx.wear.compose.material.Scaffold
import androidx.wear.compose.material.Text
import androidx.wear.compose.material.TimeText
import androidx.wear.compose.material.Vignette
import androidx.wear.compose.material.VignettePosition
import java.time.Instant
import kotlinx.coroutines.delay
import org.dwarftsch.schlaf.wear.ui.Mh
import org.dwarftsch.schlaf.wear.ui.MhTypo
import org.dwarftsch.schlaf.wear.ui.MhUhrTheme

// Aufbau nach dem Design Guide „Minze & Honig“ (Abschnitt 12, „Uhren“):
// Dunkel-Rollen und Figtree, Flächen neutral, Farbe nur als Signal. Die
// Datenfarbe trägt allein das kleine Symbol über dem Zustand (Schlaf in
// Minze, wach in Honig); daneben sagt der Text dasselbe. Je Ansicht gibt es
// genau eine Hauptaktion, alles andere ist Fläche mit Haarlinie oder Text.

private val F = Mh.farben

/** Womit die App öffnet; außer [STAND] nur für Bildschirmfotos. */
enum class StartAnsicht { STAND, VERBINDUNG }

/** So oft läuft die Anzeige „seit …“ weiter. */
private const val TAKT_MS = 15_000L

/**
 * Rand der Listen: Oben bleibt die Uhrzeit frei, unten lässt sich das Letzte
 * über die Rundung hinaus in den Blick schieben.
 */
private val LISTENRAND = PaddingValues(start = 10.dp, end = 10.dp, top = 28.dp, bottom = 40.dp)

/** Zusätzlicher Rand für Text am oberen Ende runder Anzeigen. */
private val RUNDUNG = 12.dp

/** Geschütztes Leerzeichen: hält Zahl und Einheit in einer Zeile. */
private const val FEST = "\u00A0"

/** „1 Std 10 Min“ bricht bei großer Schrift nur zwischen Stunden und Minuten um. */
private fun String.einheitenZusammen(): String =
    replace(" Std", "${FEST}Std").replace(" Min", "${FEST}Min")

@Composable
fun SchlafWearApp(modell: UhrModell, start: StartAnsicht = StartAnsicht.STAND) {
    var ansicht by remember { mutableStateOf(start) }

    MhUhrTheme {
        // Auf der Uhr löst die Wischgeste nach rechts „Zurück“ aus.
        BackHandler(enabled = ansicht != StartAnsicht.STAND) { ansicht = StartAnsicht.STAND }

        when (ansicht) {
            StartAnsicht.STAND -> StandAnsicht(
                modell = modell,
                onVerbindung = { ansicht = StartAnsicht.VERBINDUNG },
            )

            StartAnsicht.VERBINDUNG -> VerbindungAnsicht(
                modell = modell,
                onFertig = { ansicht = StartAnsicht.STAND },
            )
        }
    }
}

// --- Stand ----------------------------------------------------------------------

@Composable
private fun StandAnsicht(modell: UhrModell, onVerbindung: () -> Unit) {
    val liste = rememberScalingLazyListState()
    val anzeige = modell.anzeige
    val stand = anzeige.stand

    // „seit 2 Std 5 Min“ rechnet die Anzeige mit der Uhr; hier nur neu zeichnen.
    var jetzt by remember { mutableStateOf(Instant.now()) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(TAKT_MS)
            jetzt = Instant.now()
        }
    }
    // Nach jeder Antwort sofort, nicht erst zum nächsten Takt.
    LaunchedEffect(anzeige) { jetzt = Instant.now() }

    Scaffold(
        timeText = { TimeText() },
        vignette = { Vignette(vignettePosition = VignettePosition.TopAndBottom) },
        positionIndicator = { PositionIndicator(scalingLazyListState = liste) },
    ) {
        ScalingLazyColumn(
            modifier = Modifier.fillMaxSize(),
            state = liste,
            contentPadding = LISTENRAND,
            autoCentering = null,
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            if (stand == null) {
                // Noch kein Stand: Ladeanzeige, oder der Fehler mit „Erneut versuchen“.
                item {
                    val fehler = anzeige.fehler
                    if (fehler == null) {
                        Laden()
                    } else {
                        Fehler(fehler, modell.laedt, modell::aktualisieren)
                    }
                }
            } else {
                val ueberfaellig = anzeige.ueberfaellig(jetzt)
                val laufender = stand.laufender

                item { Zustand(anzeige, jetzt, ueberfaellig) }

                item {
                    if (ueberfaellig) {
                        Hinweis(
                            "Der Schlaf läuft seit über 24 Stunden. Vermutlich fehlt das " +
                                "Ende. Bitte am Handy eintragen.",
                            symbol = R.drawable.ic_mh_alert,
                            farbe = F.warningFg,
                        )
                    } else {
                        Hauptaktion(
                            text = if (laufender == null) "Schläft jetzt" else "Aufgewacht",
                            aktiv = !modell.beschaeftigt,
                            onClick = if (laufender == null) modell::schlaeftJetzt else modell::aufgewacht,
                        )
                    }
                }

                anzeige.rueckgaengig?.let { tipp ->
                    item { RueckgaengigZeile(tipp, !modell.beschaeftigt, modell::rueckgaengigMachen) }
                }

                anzeige.fehler?.let { fehler ->
                    item { Fehler(fehler, modell.laedt, modell::aktualisieren) }
                }

                anzeige.meldung?.let { meldung ->
                    item { Meldung(meldung) }
                }

                if (anzeige.wartend > 0) {
                    item {
                        Hinweis(
                            if (anzeige.wartend == 1) {
                                "1 Tipp wartet auf dem Handy auf Verbindung."
                            } else {
                                "${anzeige.wartend} Tipps warten auf dem Handy auf Verbindung."
                            },
                            symbol = R.drawable.ic_mh_cloud_off,
                            farbe = F.warningFg,
                        )
                    }
                }

                // Die drei Zähler am laufenden Schlaf. Jeder Tipp speichert sofort.
                if (laufender != null && !ueberfaellig) {
                    item { Gruppenlabel("Unterbrechungen") }
                    Grund.entries.forEach { grund ->
                        item(key = grund.schluessel) {
                            Zaehler(
                                name = grund.anzeige,
                                wert = laufender.zaehler(grund),
                                onSchritt = { schritt -> modell.zaehlen(grund, schritt) },
                            )
                        }
                    }
                }

                item { HeuteZeile(stand.heute) }
            }

            item {
                CompactChip(
                    onClick = modell::aktualisieren,
                    enabled = !modell.laedt,
                    label = { Text("Aktualisieren", maxLines = 1) },
                    icon = { Symbol(R.drawable.ic_mh_refresh, 16) },
                    colors = ChipDefaults.secondaryChipColors(),
                    modifier = Modifier.padding(top = 6.dp),
                )
            }

            // Zeigt den Weg („Über Handy“ oder „Direkt · …“) und führt zum
            // Übernehmen der Verbindung.
            item {
                CompactChip(
                    onClick = onVerbindung,
                    label = { Text(modell.statusText, maxLines = 1) },
                    icon = {
                        Symbol(
                            if (modell.verbindung == null) R.drawable.ic_mh_cloud_off else R.drawable.ic_mh_cloud,
                            16,
                        )
                    },
                    colors = ChipDefaults.secondaryChipColors(),
                    modifier = Modifier
                        .padding(top = 2.dp, bottom = 8.dp)
                        .semantics { contentDescription = "Verbindung: ${modell.statusText}" },
                )
            }
        }
    }
}

/**
 * „Schläft seit 20:14“ bzw. „Wach seit 14:05“ mit der mitlaufenden Dauer
 * darunter: groß, dünn, in Textfarbe.
 */
@Composable
private fun Zustand(anzeige: Anzeige, jetzt: Instant, ueberfaellig: Boolean) {
    val laufender = anzeige.stand?.laufender
    val wachSeit = anzeige.stand?.wachSeit
    val label: String
    val dauer: String?
    when {
        laufender != null -> {
            label = "Schläft seit ${Texte.zeitMitTag(laufender.beginn, jetzt)}"
            dauer = if (ueberfaellig) null else Texte.dauer(anzeige.schlafMinuten(jetzt))
        }
        wachSeit != null -> {
            label = "Wach seit ${Texte.zeitMitTag(wachSeit, jetzt)}"
            dauer = Texte.dauer(anzeige.wachMinuten(jetzt) ?: 0)
        }
        else -> {
            label = "Noch kein Eintrag"
            dauer = null
        }
    }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = RUNDUNG, end = RUNDUNG, bottom = 4.dp)
            .semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        // Kleines Signal für den Zustand; der Text darunter sagt dasselbe.
        Symbol(
            if (laufender == null) R.drawable.ic_mh_sun else R.drawable.ic_mh_sleep,
            groesse = 22,
            farbe = if (laufender == null) F.data2 else F.data1,
        )
        Text(
            text = label,
            style = MhTypo.klein,
            color = F.textSecondary,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 2.dp),
        )
        if (dauer != null) {
            Text(
                text = dauer.einheitenZusammen(),
                style = MhTypo.zahl,
                color = F.textStrong,
                textAlign = TextAlign.Center,
            )
        }
    }
}

/** Die eine Hauptaktion der Ansicht. */
@Composable
private fun Hauptaktion(text: String, aktiv: Boolean, onClick: () -> Unit, symbol: Int? = null) {
    Chip(
        onClick = onClick,
        enabled = aktiv,
        modifier = Modifier.fillMaxWidth(),
        colors = ChipDefaults.primaryChipColors(),
        icon = symbol?.let { { Symbol(it, 18, farbe = F.onPrimary) } },
        label = {
            Text(
                text = text,
                maxLines = 1,
                textAlign = if (symbol == null) TextAlign.Center else TextAlign.Start,
                modifier = Modifier.fillMaxWidth(),
            )
        },
    )
}

/** „Schlaf begonnen“ bzw. „Schlaf beendet“ mit „Rückgängig“ als roter Text. */
@Composable
private fun RueckgaengigZeile(tipp: Rueckgaengig, aktiv: Boolean, onClick: () -> Unit) {
    Column(
        modifier = Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(text = tipp.hinweis, style = MhTypo.klein, color = F.textSecondary)
        CompactChip(
            onClick = onClick,
            enabled = aktiv,
            label = { Text("Rückgängig", maxLines = 1) },
            icon = { Symbol(R.drawable.ic_mh_undo, 16) },
            colors = ChipDefaults.childChipColors(contentColor = F.danger),
        )
    }
}

/**
 * Zähler mit Minus und Plus auf neutraler Fläche mit Haarlinie. Minus ist
 * bei 0 gesperrt, Plus bei 20; beide Tippflächen sind 48 dp groß.
 */
@Composable
private fun Zaehler(name: String, wert: Int, onSchritt: (Int) -> Unit) {
    val form = RoundedCornerShape(Mh.radiusLg)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .clip(form)
            .background(F.surface)
            .border(Mh.linie, F.border, form),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ZaehlerKnopf(
            symbol = R.drawable.ic_mh_minus,
            beschreibung = "$name: eine weniger",
            aktiv = wert > 0,
            farbe = F.textStrong,
            onClick = { onSchritt(-1) },
        )
        Column(
            modifier = Modifier
                .weight(1f)
                .clearAndSetSemantics {
                    contentDescription = name
                    stateDescription = "$wert"
                },
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(text = name, style = MhTypo.klein, color = F.textSecondary, maxLines = 1)
            Text(text = "$wert", style = MhTypo.wert, color = F.textStrong)
        }
        ZaehlerKnopf(
            symbol = R.drawable.ic_mh_plus,
            beschreibung = "$name: eine mehr",
            aktiv = wert < 20,
            farbe = F.primary,
            onClick = { onSchritt(1) },
        )
    }
}

@Composable
private fun ZaehlerKnopf(
    symbol: Int,
    beschreibung: String,
    aktiv: Boolean,
    farbe: Color,
    onClick: () -> Unit,
) {
    Box(
        modifier = Modifier
            .size(Mh.tippflaeche)
            .clip(RoundedCornerShape(Mh.radiusLg))
            .clickable(enabled = aktiv, role = Role.Button, onClick = onClick)
            .semantics { contentDescription = beschreibung },
        contentAlignment = Alignment.Center,
    ) {
        Symbol(symbol, 20, farbe = if (aktiv) farbe else F.textDisabled)
    }
}

/** „Heute 9 Std 40 Min“, darunter der Anteil am Tag. */
@Composable
private fun HeuteZeile(heute: Heute) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 6.dp)
            .semantics(mergeDescendants = true) {},
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        if (heute.minuten <= 0) {
            Text(
                text = "Heute noch kein Schlaf eingetragen",
                style = MhTypo.klein,
                color = F.textSecondary,
                textAlign = TextAlign.Center,
            )
        } else {
            Gruppenlabel("Heute")
            Text(text = Texte.dauer(heute.minuten), style = MhTypo.label, color = F.textStrong)
            if (heute.tagMinuten > 0) {
                Text(
                    text = "davon am Tag ${Texte.dauer(heute.tagMinuten).replace(" ", FEST)} " +
                        "(${heute.schlaefchen}${FEST}Schläfchen)",
                    style = MhTypo.klein,
                    color = F.textSecondary,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
}

// --- Verbindung -------------------------------------------------------------------

/**
 * Übernimmt die auf dem Handy eingerichtete Verbindung zum Server, damit die
 * Uhr danach auch ohne Handy in der Nähe tippen kann.
 */
@Composable
private fun VerbindungAnsicht(modell: UhrModell, onFertig: () -> Unit) {
    val liste = rememberScalingLazyListState()
    val direkt = modell.verbindung != null

    Scaffold(
        timeText = { TimeText() },
        vignette = { Vignette(vignettePosition = VignettePosition.TopAndBottom) },
        positionIndicator = { PositionIndicator(scalingLazyListState = liste) },
    ) {
        ScalingLazyColumn(
            modifier = Modifier.fillMaxSize(),
            state = liste,
            contentPadding = LISTENRAND,
            autoCentering = null,
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            item {
                Text(
                    text = "Verbindung",
                    style = MhTypo.titel,
                    color = F.textStrong,
                    modifier = Modifier.semantics { heading() },
                )
            }

            item {
                Text(
                    text = modell.statusText,
                    style = MhTypo.label,
                    color = if (direkt) F.textGreen else F.textSecondary,
                    textAlign = TextAlign.Center,
                )
            }

            item {
                Text(
                    text = if (direkt) {
                        "Die Uhr spricht selbst mit dem Server. Erreicht sie ihn nicht, " +
                            "nimmt sie den Weg über das Handy."
                    } else {
                        "Alles läuft über das Handy. Ist dort ein Server eingerichtet, " +
                            "kann die Uhr dessen Verbindung übernehmen."
                    },
                    style = MhTypo.klein,
                    color = F.textSecondary,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.padding(bottom = 4.dp),
                )
            }

            modell.verbindungFehler?.let { fehler ->
                item {
                    Text(
                        text = fehler,
                        style = MhTypo.klein,
                        color = F.danger,
                        textAlign = TextAlign.Center,
                        modifier = Modifier
                            .padding(bottom = 4.dp)
                            .semantics { liveRegion = LiveRegionMode.Polite },
                    )
                }
            }

            item {
                Hauptaktion(
                    text = if (direkt) "Neu übernehmen" else "Übernehmen",
                    aktiv = !modell.beschaeftigt,
                    onClick = modell::verbindungUebernehmen,
                    symbol = R.drawable.ic_mh_download,
                )
            }

            if (direkt) {
                item {
                    Chip(
                        onClick = modell::verbindungEntfernen,
                        enabled = !modell.beschaeftigt,
                        modifier = Modifier.fillMaxWidth(),
                        colors = ChipDefaults.childChipColors(contentColor = F.danger),
                        icon = { Symbol(R.drawable.ic_mh_trash, 18) },
                        label = { Text("Entfernen", maxLines = 1) },
                    )
                }
            }

            item {
                CompactChip(
                    onClick = onFertig,
                    label = { Text("Fertig", maxLines = 1) },
                    colors = ChipDefaults.secondaryChipColors(),
                    modifier = Modifier.padding(top = 4.dp, bottom = 8.dp),
                )
            }
        }
    }
}

// --- Bausteine ----------------------------------------------------------------------

/** Liniensymbol aus dem Design Guide, eingefärbt wie der Text daneben. */
@Composable
private fun Symbol(symbol: Int, groesse: Int, farbe: Color? = null) {
    if (farbe == null) {
        Icon(
            painter = painterResource(symbol),
            contentDescription = null,
            modifier = Modifier.size(groesse.dp),
        )
    } else {
        Icon(
            painter = painterResource(symbol),
            contentDescription = null,
            tint = farbe,
            modifier = Modifier.size(groesse.dp),
        )
    }
}

/** Gruppenlabel in Versalien. */
@Composable
private fun Gruppenlabel(text: String) {
    Text(
        text = text.uppercase(),
        style = MhTypo.gruppe,
        color = F.textTertiary,
        modifier = Modifier
            .padding(top = 6.dp)
            .semantics {
                contentDescription = text
                heading()
            },
    )
}

/** Kurze Meldung der letzten Aktion, zum Beispiel „Aufgewacht nach 45 Min“. */
@Composable
private fun Meldung(text: String) {
    Text(
        text = text,
        style = MhTypo.klein,
        color = F.textSecondary,
        textAlign = TextAlign.Center,
        modifier = Modifier
            .fillMaxWidth()
            .semantics { liveRegion = LiveRegionMode.Polite },
    )
}

/** Hinweis mit Symbol in Semantikfarbe und Text in Textfarbe. */
@Composable
private fun Hinweis(text: String, symbol: Int, farbe: Color) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 2.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Symbol(symbol, 18, farbe = farbe)
        Text(text = text, style = MhTypo.klein, color = F.text, textAlign = TextAlign.Center)
    }
}

/** Fehlertext mit „Erneut versuchen“. */
@Composable
private fun Fehler(text: String, laedt: Boolean, onErneut: () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = RUNDUNG, vertical = 2.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Symbol(R.drawable.ic_mh_alert, 18, farbe = F.danger)
        Text(
            text = text,
            style = MhTypo.klein,
            color = F.text,
            textAlign = TextAlign.Center,
            modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
        )
        CompactChip(
            onClick = onErneut,
            enabled = !laedt,
            label = { Text("Erneut versuchen", maxLines = 1) },
            colors = ChipDefaults.secondaryChipColors(),
        )
    }
}

@Composable
private fun Laden() {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(64.dp)
            .semantics { contentDescription = "Lädt" },
        contentAlignment = Alignment.Center,
    ) {
        CircularProgressIndicator(modifier = Modifier.size(24.dp))
    }
}

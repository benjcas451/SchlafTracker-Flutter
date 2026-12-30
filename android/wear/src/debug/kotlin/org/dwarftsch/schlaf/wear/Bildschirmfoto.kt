package org.dwarftsch.schlaf.wear

import android.content.Intent
import java.time.Duration
import java.time.Instant

// Nur im Debug-Build: erfundene Daten für Bildschirmfotos, ohne Handy und
// ohne Server. Start mit
//
//     adb shell am start -n org.dwarftsch.schlaf/.wear.MainActivity \
//         --es mh_bildschirmfoto schlaeft
//
// Werte: wach, schlaeft, rueckgaengig, ueberfaellig, fehler, verbindung.

private const val EXTRA = "mh_bildschirmfoto"

fun bildschirmfotoQuelle(intent: Intent?): SchlafQuelle? =
    intent?.getStringExtra(EXTRA)?.let(::BeispielQuelle)

fun bildschirmfotoAnsicht(intent: Intent?): StartAnsicht =
    if (intent?.getStringExtra(EXTRA) == "verbindung") StartAnsicht.VERBINDUNG else StartAnsicht.STAND

/** Quelle mit erfundenen Daten; verhält sich wie die Handy-App. */
class BeispielQuelle(private val lage: String, private val jetzt: () -> Instant = Instant::now) :
    SchlafQuelle {

    private var laufender: Schlaf? = null
    private var wachSeit: Instant? = null
    private var tipp: Rueckgaengig? = null
    private var naechsteId = 41

    init {
        val nun = jetzt()
        when (lage) {
            "schlaeft", "rueckgaengig" -> {
                laufender = schlaf(nun.minus(Duration.ofMinutes(70)), stillen = 2, windel = 1)
                if (lage == "rueckgaengig") {
                    tipp = Rueckgaengig(Rueckgaengig.Art.START, laufender!!.id)
                }
            }
            "ueberfaellig" -> laufender = schlaf(nun.minus(Duration.ofHours(26)), ueberfaellig = true)
            else -> wachSeit = nun.minus(Duration.ofMinutes(125))
        }
    }

    private fun schlaf(
        beginn: Instant,
        stillen: Int = 0,
        windel: Int = 0,
        ueberfaellig: Boolean = false,
    ) = Schlaf(
        id = naechsteId++,
        beginn = beginn,
        ende = null,
        ueberfaellig = ueberfaellig,
        dauerMinuten = Texte.minutenZwischen(beginn, jetzt()).coerceAtMost(Texte.MAX_MINUTEN),
        stillen = stillen,
        windel = windel,
        sonstiges = 0,
    )

    private fun antwort(meldung: String? = null) = Antwort(
        stand = Stand(laufender, wachSeit, Heute(minuten = 580, tagMinuten = 125, schlaefchen = 2)),
        rueckgaengig = tipp,
        meldung = meldung,
    )

    override fun stand(): Antwort {
        if (lage == "fehler") {
            throw QuelleFehler("Das Handy ist nicht erreichbar. Bitte in die Nähe holen und Bluetooth prüfen.")
        }
        return antwort()
    }

    override fun start(): Antwort {
        val neu = schlaf(jetzt())
        laufender = neu
        wachSeit = null
        tipp = Rueckgaengig(Rueckgaengig.Art.START, neu.id)
        return antwort()
    }

    override fun stop(): Antwort {
        val alt = laufender ?: throw QuelleFehler("Es läuft kein Schlaf.", antwort())
        val nun = jetzt()
        laufender = null
        wachSeit = nun
        tipp = Rueckgaengig(Rueckgaengig.Art.STOP, alt.id, nun)
        return antwort("Aufgewacht nach ${Texte.dauer(Texte.minutenZwischen(alt.beginn, nun))}")
    }

    override fun unterbrechung(grund: Grund, schritt: Int): Antwort {
        val alt = laufender ?: throw QuelleFehler("Es läuft kein Schlaf.", antwort())
        fun neu(wert: Int) = (wert + schritt).coerceIn(0, 20)
        laufender = when (grund) {
            Grund.STILLEN -> alt.copy(stillen = neu(alt.stillen))
            Grund.WINDEL -> alt.copy(windel = neu(alt.windel))
            Grund.SONSTIGES -> alt.copy(sonstiges = neu(alt.sonstiges))
        }
        return antwort()
    }

    override fun zuruecknehmen(tipp: Rueckgaengig): Antwort {
        this.tipp = null
        return when (tipp.art) {
            Rueckgaengig.Art.START -> {
                laufender = null
                wachSeit = jetzt().minus(Duration.ofMinutes(125))
                antwort("Zurückgenommen")
            }
            Rueckgaengig.Art.STOP -> {
                laufender = schlaf(jetzt().minus(Duration.ofMinutes(70)))
                wachSeit = null
                antwort("Schläft weiter")
            }
        }
    }
}

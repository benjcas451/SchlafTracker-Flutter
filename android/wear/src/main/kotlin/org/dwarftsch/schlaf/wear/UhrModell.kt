package org.dwarftsch.schlaf.wear

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.util.concurrent.Executors

/**
 * Zustand der Uhr-Oberfläche.
 *
 * Die Uhr speichert keine Einträge. Sie fragt über das Handy
 * ([HandyQuelle]) oder, sobald sie dessen Verbindung übernommen hat, direkt
 * beim Server ([DirektQuelle]); den Weg wählt [Wegewahl]. Tipps laufen
 * nacheinander auf einem Hintergrund-Thread, damit schnelle Tipps sich nicht
 * überholen.
 *
 * [beispiel]: nur für Bildschirmfotos im Debug-Build, eine Quelle mit
 * erfundenen Daten statt Handy und Server.
 */
class UhrModell(context: Context, private val beispiel: SchlafQuelle? = null) {

    private val speicher = VerbindungSpeicher(context)
    private val funk: HandyFunk = DatenschichtFunk(context)
    private val hintergrund = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    var anzeige by mutableStateOf(Anzeige())
        private set

    /** Der Stand wird gerade neu geladen. */
    var laedt by mutableStateOf(false)
        private set

    private var offen by mutableIntStateOf(0)

    /** Es läuft eine Anfrage; die Hauptaktion solange sperren. */
    val beschaeftigt: Boolean get() = offen > 0

    /** Die übernommene Verbindung; `null`: Alles läuft über das Handy. */
    var verbindung by mutableStateOf<ServerVerbindung?>(null)
        private set

    /** Fehler beim Übernehmen der Verbindung, für die Ansicht „Verbindung“. */
    var verbindungFehler by mutableStateOf<String?>(null)
        private set

    /** Statuszeile: „Über Handy“ oder zum Beispiel „Direkt · API-Key“. */
    val statusText: String get() = verbindung?.beschreibung ?: UEBER_HANDY

    init {
        if (beispiel == null) verbindung = speicher.laden()
    }

    fun schliessen() {
        hintergrund.shutdown()
    }

    // --- Aktionen ------------------------------------------------------------

    /** Beim Öffnen, beim Zurückkehren und auf „Aktualisieren“. */
    fun aktualisieren() = ausfuehren(laden = true) { it.stand() }

    fun schlaeftJetzt() = ausfuehren { it.start() }

    fun aufgewacht() = ausfuehren { it.stop() }

    /** Zähler am laufenden Schlaf; jeder Tipp speichert sofort. */
    fun zaehlen(grund: Grund, schritt: Int) = ausfuehren { it.unterbrechung(grund, schritt) }

    fun rueckgaengigMachen() {
        val tipp = anzeige.rueckgaengig ?: return
        ausfuehren { it.zuruecknehmen(tipp) }
    }

    private fun wege(): Wegewahl {
        beispiel?.let { return Wegewahl(null, it) }
        val aktuelle = verbindung
        return Wegewahl(
            direkt = aktuelle?.let(::DirektQuelle),
            handy = HandyQuelle(funk, server = aktuelle?.adresse),
        )
    }

    private fun ausfuehren(laden: Boolean = false, aktion: (SchlafQuelle) -> Antwort) {
        val wege = wege()
        offen++
        if (laden) laedt = true
        hintergrund.execute {
            val ergebnis = runCatching { wege.ausfuehren(aktion) }
            main.post {
                offen--
                if (laden) laedt = false
                anzeige = ergebnis.fold(
                    onSuccess = { Ablauf.nachAntwort(anzeige, it) },
                    onFailure = { Ablauf.nachFehler(anzeige, it) },
                )
            }
        }
    }

    // --- Verbindung übernehmen ------------------------------------------------

    /**
     * Holt die auf dem Handy eingerichtete Verbindung zum Server und legt sie
     * auf der Uhr ab. Danach gehen Anfragen direkt an den Server.
     */
    fun verbindungUebernehmen() {
        offen++
        verbindungFehler = null
        hintergrund.execute {
            val ergebnis = runCatching {
                val neu = ServerVerbindung.ausAntwort(HandyQuelle(funk).verbindung())
                    ?: throw QuelleFehler(NICHTS_ZU_UEBERNEHMEN)
                // Ein unbrauchbares Zertifikat soll jetzt auffallen, nicht
                // erst beim nächsten Tipp.
                val zertifikat = neu.zertifikatPem
                val schluessel = neu.schluesselPem
                if (zertifikat != null && schluessel != null) {
                    ClientZertifikat.socketFactory(zertifikat, schluessel)
                }
                neu
            }
            main.post {
                offen--
                ergebnis.fold(
                    onSuccess = { neu ->
                        speicher.speichern(neu)
                        verbindung = neu
                        aktualisieren()
                    },
                    onFailure = { fehler ->
                        verbindungFehler = when (fehler) {
                            is QuelleFehler, is NichtErreicht, is ZertifikatFehler -> fehler.message
                            else -> null
                        } ?: "Die Verbindung ließ sich nicht übernehmen."
                    },
                )
            }
        }
    }

    /** Verwirft die übernommene Verbindung; alles läuft wieder über das Handy. */
    fun verbindungEntfernen() {
        speicher.loeschen()
        verbindung = null
        verbindungFehler = null
        aktualisieren()
    }

    companion object {
        const val UEBER_HANDY = "Über Handy"

        const val NICHTS_ZU_UEBERNEHMEN =
            "Auf dem Handy ist kein Server eingerichtet. Dort liegen die Einträge auf dem " +
                "Gerät, und die Uhr fragt weiter über das Handy."
    }
}

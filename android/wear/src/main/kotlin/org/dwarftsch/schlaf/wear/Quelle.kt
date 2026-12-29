package org.dwarftsch.schlaf.wear

/**
 * Was eine Quelle nach jedem Aufruf liefert: den Stand und alles, was die
 * Oberfläche dazu zeigt.
 */
data class Antwort(
    /** `null`, solange nichts bekannt ist. */
    val stand: Stand?,
    /** Der Tipp, der sich zurücknehmen lässt, oder `null`. */
    val rueckgaengig: Rueckgaengig? = null,
    /** Tipps, die auf dem Handy auf die Verbindung zum Server warten. */
    val wartend: Int = 0,
    /** Kurzer Hinweis, zum Beispiel „Aufgewacht nach 45 Min“. */
    val meldung: String? = null,
)

/**
 * Woher die Uhr den Stand hat und wohin sie tippt: über das Handy
 * ([HandyQuelle]) oder direkt beim Server ([DirektQuelle]).
 *
 * Alle Aufrufe blockieren und gehören auf einen Hintergrund-Thread. Fehler
 * kommen als [QuelleFehler] oder [NichtErreicht].
 */
interface SchlafQuelle {
    /** Lädt den Stand. */
    fun stand(): Antwort

    /** „Schläft jetzt“. */
    fun start(): Antwort

    /** „Aufgewacht“. */
    fun stop(): Antwort

    /** Zähler am laufenden Schlaf: [schritt] 1 oder -1. */
    fun unterbrechung(grund: Grund, schritt: Int): Antwort

    /** „Rückgängig“ für genau diesen Tipp. */
    fun zuruecknehmen(tipp: Rueckgaengig): Antwort
}

/**
 * Die Anfrage ist fehlgeschlagen. [message] ist der Text für die Anzeige;
 * [antwort] der Stand, den die Quelle trotzdem kennt.
 */
class QuelleFehler(message: String, val antwort: Antwort? = null) : Exception(message)

/**
 * Die Anfrage hat ihr Ziel nachweislich nicht erreicht: Es wurde nichts
 * geschrieben. Nur dann darf die Uhr gefahrlos den anderen Weg nehmen; bei
 * jedem anderen Fehler könnte der Tipp schon angekommen sein.
 */
class NichtErreicht(message: String) : Exception(message)

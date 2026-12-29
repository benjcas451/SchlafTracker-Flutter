package org.dwarftsch.schlaf.wear

import java.time.Instant
import java.time.OffsetDateTime
import org.json.JSONObject

/** Grund einer Unterbrechung; Schlüssel und Namen wie in der Handy-App. */
enum class Grund(val schluessel: String, val spalte: String, val anzeige: String) {
    STILLEN("stillen", "unterbr_stillen", "Stillen"),
    WINDEL("windel", "unterbr_windel", "Windel"),
    SONSTIGES("sonstiges", "unterbr_sonstiges", "Sonstiges"),
}

/** Ein Schlaf, wie ihn die Schnittstelle ausgibt (Auszug für die Uhr). */
data class Schlaf(
    val id: Int,
    val beginn: Instant,
    /** `null`, solange der Schlaf läuft. */
    val ende: Instant?,
    /** Läuft seit über 24 Stunden; vermutlich fehlt das Ende. */
    val ueberfaellig: Boolean,
    val dauerMinuten: Int,
    val stillen: Int,
    val windel: Int,
    val sonstiges: Int,
) {
    fun zaehler(grund: Grund): Int = when (grund) {
        Grund.STILLEN -> stillen
        Grund.WINDEL -> windel
        Grund.SONSTIGES -> sonstiges
    }

    companion object {
        /** Liest einen Eintrag; `null`, wenn `id` oder `beginn` fehlen. */
        fun ausJson(json: JSONObject?): Schlaf? {
            if (json == null || !json.has("id") || json.isNull("id")) return null
            val beginn = zeit(json, "beginn") ?: return null
            val ende = zeit(json, "ende")
            return Schlaf(
                id = json.optInt("id"),
                beginn = beginn,
                ende = ende,
                ueberfaellig = json.optBoolean("ueberfaellig", false),
                dauerMinuten = if (json.has("dauer_minuten")) {
                    json.optInt("dauer_minuten")
                } else {
                    ende?.let { Texte.minutenZwischen(beginn, it) } ?: 0
                },
                stillen = json.optInt(Grund.STILLEN.spalte, 0),
                windel = json.optInt(Grund.WINDEL.spalte, 0),
                sonstiges = json.optInt(Grund.SONSTIGES.spalte, 0),
            )
        }
    }
}

/** Aller Schlaf am heutigen Berliner Kalendertag. */
data class Heute(val minuten: Int, val tagMinuten: Int, val schlaefchen: Int) {
    companion object {
        val LEER = Heute(0, 0, 0)
    }
}

/** Antwort auf `action=status`: läuft ein Schlaf, seit wann wach, Summe heute. */
data class Stand(
    /** Der laufende Schlaf oder `null`. */
    val laufender: Schlaf?,
    /** Ende des letzten Schlafs; `null`, wenn einer läuft oder es keinen gibt. */
    val wachSeit: Instant?,
    val heute: Heute,
) {
    companion object {
        fun ausJson(json: JSONObject): Stand {
            val heute = json.optJSONObject("heute")
            return Stand(
                laufender = Schlaf.ausJson(json.optJSONObject("eintrag")),
                wachSeit = zeit(json, "wach_seit"),
                heute = if (heute == null) {
                    Heute.LEER
                } else {
                    Heute(
                        minuten = heute.optInt("minuten", 0),
                        tagMinuten = heute.optInt("tag_minuten", 0),
                        schlaefchen = heute.optInt("schlaefchen", 0),
                    )
                },
            )
        }
    }
}

/** Zeit aus einer Antwort: ISO 8601 mit Versatz oder `Z`. */
private fun zeit(json: JSONObject, feld: String): Instant? {
    if (!json.has(feld) || json.isNull(feld)) return null
    val text = json.optString(feld).trim()
    if (text.isEmpty()) return null
    return runCatching { OffsetDateTime.parse(text).toInstant() }.getOrNull()
}

/** Der letzte Tipp auf „Schläft jetzt“ oder „Aufgewacht“, der sich zurücknehmen lässt. */
data class Rueckgaengig(
    val art: Art,
    /** Der betroffene Eintrag. */
    val id: Int,
    /** Nach „Aufgewacht“: das Ende, das dabei entstand. */
    val ende: Instant? = null,
) {
    enum class Art(val schluessel: String) {
        START("start"),
        STOP("stop"),
    }

    /** Text neben dem Knopf „Rückgängig“. */
    val hinweis: String get() = if (art == Art.START) "Schlaf begonnen" else "Schlaf beendet"

    /**
     * Das Handy nennt nach „Aufgewacht“ nur den Eintrag. Das Ende steht im
     * Stand derselben Antwort; mit ihm lässt sich später prüfen, ob der Tipp
     * noch gilt ([passtZu]).
     */
    fun mitEndeAus(stand: Stand?): Rueckgaengig =
        if (art == Art.STOP && ende == null) copy(ende = stand?.wachSeit) else this

    /**
     * Gibt es den Tipp nach diesem Stand noch? Ein begonnener Schlaf muss
     * noch laufen, ein beendeter der zuletzt beendete sein. Sonst hat ein
     * anderes Gerät inzwischen getippt.
     */
    fun passtZu(stand: Stand?): Boolean {
        if (stand == null) return false
        return when (art) {
            Art.START -> stand.laufender?.id == id
            Art.STOP -> stand.laufender == null && ende != null && stand.wachSeit == ende
        }
    }
}

package org.dwarftsch.schlaf.wear

import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * Texte für Dauern und Zeiten, im Wortlaut der Handy-App
 * (`lib/util/dauer_text.dart`, `lib/util/berlin_zeit.dart`).
 *
 * Zeiten zeigt die App immer in Berliner Zeit, auch wenn die Uhr in einer
 * anderen Zeitzone steht: So rechnet auch der Server.
 */
object Texte {

    val BERLIN: ZoneId = ZoneId.of("Europe/Berlin")

    /** Länger läuft kein Schlaf; danach gilt er als überfällig. */
    const val MAX_MINUTEN = 24 * 60

    private val UHRZEIT = DateTimeFormatter.ofPattern("HH:mm", Locale.GERMANY)
    private val TAG = DateTimeFormatter.ofPattern("EE, dd.MM.", Locale.GERMANY)

    /** `9 Std 40 Min`, `45 Min`, `2 Std`. Negative Werte zählen als 0. */
    fun dauer(minuten: Int): String {
        val m = minuten.coerceAtLeast(0)
        if (m < 60) return "$m Min"
        val rest = m % 60
        return "${m / 60} Std" + if (rest == 0) "" else " $rest Min"
    }

    /** Volle Minuten von [von] bis [bis], nie negativ. */
    fun minutenZwischen(von: Instant, bis: Instant): Int =
        Duration.between(von, bis).toMinutes().coerceIn(0, Int.MAX_VALUE.toLong()).toInt()

    /** `20:14` in Berliner Zeit. */
    fun uhrzeit(zeit: Instant): String = UHRZEIT.format(zeit.atZone(BERLIN))

    /**
     * Uhrzeit für „Schläft seit …“ und „Wach seit …“: heute nur `20:14`, an
     * anderen Tagen `Mo., 21.12., 20:14`.
     */
    fun zeitMitTag(zeit: Instant, jetzt: Instant): String {
        val ort = zeit.atZone(BERLIN)
        if (ort.toLocalDate() == jetzt.atZone(BERLIN).toLocalDate()) return uhrzeit(zeit)
        return "${TAG.format(ort)}, ${uhrzeit(zeit)}"
    }
}

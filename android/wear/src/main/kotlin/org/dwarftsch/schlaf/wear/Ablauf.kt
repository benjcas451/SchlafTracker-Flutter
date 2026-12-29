package org.dwarftsch.schlaf.wear

import java.time.Instant

/**
 * Wählt den Weg einer Anfrage: Hat die Uhr eine Verbindung übernommen, geht
 * sie direkt zum Server. Erreicht sie ihn nachweislich nicht
 * ([NichtErreicht]), weicht sie auf das Handy aus; dann wurde nichts
 * geschrieben und der zweite Versuch ist gefahrlos.
 */
class Wegewahl(private val direkt: SchlafQuelle?, private val handy: SchlafQuelle) {

    class Ergebnis(
        val antwort: Antwort,
        /** Die Antwort kommt vom Handy; es führt selbst Buch über „Rückgängig“. */
        val ueberHandy: Boolean,
        /** Hinweis, wenn ausgewichen wurde. */
        val hinweis: String? = null,
    )

    fun ausfuehren(aktion: (SchlafQuelle) -> Antwort): Ergebnis {
        if (direkt == null) return Ergebnis(aktion(handy), ueberHandy = true)
        val grund = try {
            return Ergebnis(aktion(direkt), ueberHandy = false)
        } catch (nie: NichtErreicht) {
            nie.message ?: "Der Server ist von der Uhr aus nicht erreichbar."
        }
        val antwort = try {
            aktion(handy)
        } catch (_: NichtErreicht) {
            throw QuelleFehler("$grund Auch das Handy ist nicht erreichbar.")
        }
        return Ergebnis(antwort, ueberHandy = true, hinweis = "$grund Über das Handy erledigt.")
    }
}

/** Was die Oberfläche der Uhr zeigt. */
data class Anzeige(
    /** `null`, solange nichts geladen ist. */
    val stand: Stand? = null,
    val rueckgaengig: Rueckgaengig? = null,
    /** Tipps, die auf dem Handy auf die Verbindung zum Server warten. */
    val wartend: Int = 0,
    /** Kurzer Hinweis unter dem Stand. */
    val meldung: String? = null,
    val fehler: String? = null,
) {
    /** Der laufende Schlaf ist überfällig: Das Ende trägt man am Handy ein. */
    fun ueberfaellig(jetzt: Instant): Boolean {
        val schlaf = stand?.laufender ?: return false
        return schlaf.ueberfaellig || Texte.minutenZwischen(schlaf.beginn, jetzt) > Texte.MAX_MINUTEN
    }

    /** Minuten des laufenden Schlafs bis jetzt, höchstens 1440. */
    fun schlafMinuten(jetzt: Instant): Int {
        val schlaf = stand?.laufender ?: return 0
        return Texte.minutenZwischen(schlaf.beginn, jetzt).coerceAtMost(Texte.MAX_MINUTEN)
    }

    /** Minuten seit dem Aufwachen; `null`, wenn es kein „seit“ gibt. */
    fun wachMinuten(jetzt: Instant): Int? =
        stand?.wachSeit?.let { Texte.minutenZwischen(it, jetzt) }
}

/** Führt Antworten und Fehler der Quellen in die [Anzeige] über. */
object Ablauf {

    fun nachAntwort(bisher: Anzeige, ergebnis: Wegewahl.Ergebnis): Anzeige {
        val antwort = ergebnis.antwort
        val stand = antwort.stand ?: bisher.stand
        return Anzeige(
            stand = stand,
            rueckgaengig = tipp(bisher, antwort.rueckgaengig, stand, ergebnis.ueberHandy),
            wartend = antwort.wartend,
            meldung = listOfNotNull(antwort.meldung, ergebnis.hinweis)
                .joinToString("\n")
                .ifEmpty { null },
            fehler = null,
        )
    }

    fun nachFehler(bisher: Anzeige, fehler: Throwable): Anzeige {
        val bekannt = (fehler as? QuelleFehler)?.antwort
        val text = when (fehler) {
            is QuelleFehler, is NichtErreicht -> fehler.message
            else -> null
        } ?: "Das hat nicht geklappt. Bitte noch einmal versuchen."
        if (bekannt == null) return bisher.copy(meldung = null, fehler = text)
        // Das Handy hat abgelehnt und den Stand mitgeschickt, den es kennt.
        val stand = bekannt.stand ?: bisher.stand
        return Anzeige(
            stand = stand,
            rueckgaengig = tipp(bisher, bekannt.rueckgaengig, stand, vomHandy = true),
            wartend = bekannt.wartend,
            meldung = bekannt.meldung,
            fehler = text,
        )
    }

    /**
     * Welcher Tipp sich nach einer Antwort zurücknehmen lässt.
     *
     * Nennt das Handy einen, gilt der: Es führt Buch, auch über Tipps, die
     * noch auf den Server warten. Sonst bleibt der bisherige, solange der
     * Stand zu ihm passt. So übersteht „Rückgängig“ auf der Uhr, dass die
     * Handy-App inzwischen neu gestartet ist, und verschwindet, sobald ein
     * anderes Gerät dazwischen getippt hat.
     */
    private fun tipp(
        bisher: Anzeige,
        genannt: Rueckgaengig?,
        stand: Stand?,
        vomHandy: Boolean,
    ): Rueckgaengig? {
        val neu = genannt?.mitEndeAus(stand)
        if (vomHandy && neu != null) return neu
        return (neu ?: bisher.rueckgaengig)?.takeIf { it.passtZu(stand) }
    }
}

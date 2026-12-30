package org.dwarftsch.schlaf.wear

import android.content.Context
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.CapabilityClient
import com.google.android.gms.wearable.Wearable
import java.util.concurrent.TimeUnit

/**
 * [HandyFunk] über die Data-Layer-API: sucht das Handy mit der App und
 * schickt die Anfrage als RPC (`MessageClient.sendRequest`). Die Handy-App
 * nimmt sie in `UhrAnfrageDienst` entgegen; läuft sie nicht, startet Android
 * sie dafür im Hintergrund.
 */
class DatenschichtFunk(context: Context) : HandyFunk {

    private val context = context.applicationContext

    override fun senden(anfrage: ByteArray): ByteArray {
        val knoten = try {
            val info = Tasks.await(
                Wearable.getCapabilityClient(context)
                    .getCapability(HANDY_FAEHIGKEIT, CapabilityClient.FILTER_REACHABLE),
                WARTEZEIT_SEKUNDEN,
                TimeUnit.SECONDS,
            )
            // Bevorzugt das direkt gekoppelte Handy.
            info.nodes.firstOrNull { it.isNearby } ?: info.nodes.firstOrNull()
        } catch (_: Exception) {
            null
        } ?: throw NichtErreicht(NICHT_ERREICHBAR)

        return try {
            Tasks.await(
                Wearable.getMessageClient(context).sendRequest(knoten.id, ANFRAGE_PFAD, anfrage),
                WARTEZEIT_SEKUNDEN,
                TimeUnit.SECONDS,
            )
        } catch (_: Exception) {
            // Ob das Handy die Anfrage noch bekommen hat, ist hier offen.
            throw QuelleFehler(KEINE_ANTWORT)
        }
    }

    companion object {
        /**
         * Muss mit `android_wear_capabilities` der Handy-App übereinstimmen
         * (android/app/src/main/res/values/wear.xml).
         */
        const val HANDY_FAEHIGKEIT = "schlaf_handy_app"

        /** Muss zum Pfad von `UhrAnfrageDienst` in der Handy-App passen. */
        const val ANFRAGE_PFAD = "/schlaf/anfrage"

        const val NICHT_ERREICHBAR =
            "Das Handy ist nicht erreichbar. Bitte in die Nähe holen und Bluetooth prüfen."

        const val KEINE_ANTWORT =
            "Das Handy hat nicht geantwortet. Bitte noch einmal versuchen."

        // Die Handy-App startet notfalls erst; das dauert ein paar Sekunden.
        private const val WARTEZEIT_SEKUNDEN = 25L
    }
}

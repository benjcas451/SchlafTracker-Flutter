package org.dwarftsch.schlaf.wear

import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performScrollToIndex
import com.github.takahirom.roborazzi.captureRoboImage
import java.io.File
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Bildschirmfotos der Uhr ohne Emulator: zeichnet jede Ansicht mit erfundenen
 * Daten ([BeispielQuelle]) auf einer runden Anzeige mit 192 dp, in normaler
 * und in großer Schrift, und legt die Bilder unter
 * `build/wear/bildschirmfotos/` ab. Dabei prüft der Test, dass das Wichtige
 * jeder Ansicht zu sehen ist.
 *
 * Aufruf: `./gradlew :wear:testDebugUnitTest` (im Ordner `android`).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w192dp-h192dp-small-notlong-round-watch-xhdpi-keyshidden-nonav")
class BildschirmfotoTest {

    @get:Rule
    val regel = createAndroidComposeRule<ComponentActivity>()

    private val ziel = File(System.getProperty("mh.bildschirmfotos") ?: "build/bildschirmfotos")

    /**
     * Startet die App in [lage], prüft mit [pruefen] und fotografiert an den
     * Stellen [stellen] der Liste (Nummer des Eintrags, der in die Mitte rückt).
     */
    private fun fotografieren(
        lage: String,
        stellen: List<Int>,
        grosseSchrift: Boolean = false,
        pruefen: () -> Unit,
    ) {
        if (grosseSchrift) RuntimeEnvironment.setFontScale(GROSSE_SCHRIFT)
        // Wie im Theme der App: schwarzer Fenstergrund.
        regel.activity.window.setBackgroundDrawable(ColorDrawable(Color.BLACK))
        val modell = UhrModell(regel.activity, BeispielQuelle(lage))
        val start = if (lage == "verbindung") StartAnsicht.VERBINDUNG else StartAnsicht.STAND
        regel.setContent { SchlafWearApp(modell, start) }
        modell.aktualisieren()
        // Die Quelle antwortet auf einem eigenen Thread, die Anzeige folgt auf dem Main-Thread.
        regel.waitUntil(5_000) {
            shadowOf(Looper.getMainLooper()).idle()
            !modell.beschaeftigt
        }
        regel.waitForIdle()
        pruefen()

        ziel.mkdirs()
        val zusatz = if (grosseSchrift) "-grosse-schrift" else ""
        stellen.forEachIndexed { nummer, stelle ->
            regel.onNode(hasScrollToIndexAction()).performScrollToIndex(stelle)
            regel.waitForIdle()
            regel.onRoot().captureRoboImage(File(ziel, "wear-$lage$zusatz-${nummer + 1}.png").path)
        }
        modell.schliessen()
    }

    private fun wach() {
        regel.onNodeWithText("Schläft jetzt").assertIsDisplayed()
    }

    private fun schlaeft() {
        regel.onNodeWithText("Aufgewacht").assertIsDisplayed()
        regel.onNodeWithContentDescription("Unterbrechungen").assertExists()
    }

    // Die Namen bleiben ohne Umlaute: Aus ihnen entstehen Dateinamen von
    // Klassen, und nicht jedes System kann die schreiben.

    @Test
    fun wachMitHauptaktion() = fotografieren("wach", listOf(0, 3), pruefen = ::wach)

    @Test
    fun wachInGrosserSchrift() =
        fotografieren("wach", listOf(0, 3), grosseSchrift = true, pruefen = ::wach)

    @Test
    fun schlaeftMitZaehlern() =
        fotografieren("schlaeft", listOf(0, 3, 5, 7), pruefen = ::schlaeft)

    @Test
    fun schlaeftInGrosserSchrift() =
        fotografieren("schlaeft", listOf(0, 3, 5, 7), grosseSchrift = true, pruefen = ::schlaeft)

    @Test
    fun rueckgaengigNachDemTipp() = fotografieren("rueckgaengig", listOf(0, 2)) {
        regel.onNodeWithText("Schlaf begonnen").assertExists()
        regel.onNodeWithText("Rückgängig").assertExists()
    }

    @Test
    fun ueberfaelligMitHinweis() = fotografieren("ueberfaellig", listOf(0, 1)) {
        regel.onNodeWithText("Aufgewacht").assertDoesNotExist()
        regel.onNodeWithText("Bitte am Handy eintragen.", substring = true).assertExists()
    }

    @Test
    fun fehlerOhneStand() = fotografieren("fehler", listOf(0, 1)) {
        regel.onNodeWithText("Erneut versuchen").assertIsDisplayed()
        regel.onNodeWithText("Schläft jetzt").assertDoesNotExist()
    }

    @Test
    fun verbindungUebernehmen() = fotografieren("verbindung", listOf(0, 3)) {
        regel.onNodeWithText("Verbindung").assertIsDisplayed()
        regel.onNodeWithText("Übernehmen").assertExists()
    }

    private companion object {
        /** Die größte Schrift, die Wear OS in den Einstellungen anbietet. */
        const val GROSSE_SCHRIFT = 1.24f
    }
}

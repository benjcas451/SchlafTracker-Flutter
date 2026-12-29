package org.dwarftsch.schlaf.wear.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material.Colors
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Typography
import org.dwarftsch.schlaf.wear.R

// ============================================================================
// Minze & Honig – Theme der Uhr (Wear OS)
// Quelle: DesignGuide/tokens/design-tokens.json (semantic.dark, typography).
// Guide, Abschnitt 12 „Uhren“: nur die Dunkel-Rollen, Figtree, Flächen
// neutral statt Pastell, die Datenfarbe höchstens als Punkt oder Symbolfarbe.
// Der schwarze Fenstergrund bleibt (Konvention von Wear OS, OLED).
// Bausteine benutzen nur diese Rollen, nie Skalenwerte.
// ============================================================================

/** Rollen-Farben (Auszug, den die Uhr braucht). Namen wie in design-tokens.json. */
@Immutable
data class MhFarben(
    val surface: Color,
    val border: Color,
    val text: Color,
    val textStrong: Color,
    val textSecondary: Color,
    val textTertiary: Color,
    val textDisabled: Color,
    val link: Color,
    val primary: Color,
    val onPrimary: Color,
    val danger: Color,
    val onDanger: Color,
    val textGreen: Color,
    val data1: Color,
    val data2: Color,
    val warningFg: Color,
)

/** Die Dunkel-Rollen des Guides; die Uhr ist immer dunkel. */
val MhDunkel = MhFarben(
    surface = Color(0xFF262A28),
    border = Color(0xFF343A36),
    text = Color(0xFFE6EAE7),
    textStrong = Color(0xFFFFFFFF),
    textSecondary = Color(0xFFA9B0AB),
    textTertiary = Color(0xFF8A938D),
    textDisabled = Color(0xFF6B736E),
    link = Color(0xFFA8D5BA),
    primary = Color(0xFF82BD9B),
    onPrimary = Color(0xFF1F2221),
    danger = Color(0xFFF0B6B1),
    onDanger = Color(0xFF1F2221),
    textGreen = Color(0xFFA8D5BA),
    data1 = Color(0xFFA8D5BA),
    data2 = Color(0xFFF7E8A4),
    warningFg = Color(0xFFF7E8A4),
)

/** Farbschema für die Bausteine von Wear OS, aus den Dunkel-Rollen. */
private val MhWearFarben = Colors(
    primary = MhDunkel.primary,
    primaryVariant = MhDunkel.primary,
    secondary = MhDunkel.link,
    secondaryVariant = MhDunkel.link,
    background = Color.Black,
    surface = MhDunkel.surface,
    error = MhDunkel.danger,
    onPrimary = MhDunkel.onPrimary,
    onSecondary = MhDunkel.onPrimary,
    onBackground = MhDunkel.text,
    onSurface = MhDunkel.text,
    onSurfaceVariant = MhDunkel.textSecondary,
    onError = MhDunkel.onDanger,
)

/** Figtree, nur die Schnitte 400, 500 und 600; keine Kursive. */
val Figtree = FontFamily(
    Font(R.font.figtree_regular, FontWeight.Normal),
    Font(R.font.figtree_medium, FontWeight.Medium),
    Font(R.font.figtree_semibold, FontWeight.SemiBold),
)

/** Tabellenziffern: Zahlen springen nicht, wenn die Dauer weiterläuft. */
private const val TABELLENZIFFERN = "tnum"

/**
 * Schriftstile der Uhr. Die Größen sind die von Wear OS (kleiner als auf dem
 * Handy), Gewichte und Laufweiten die des Guides: Titel 600, Text 400,
 * Bedienung 500, große Zahlen dünn.
 */
object MhTypo {
    /** Große Werte („1 Std 10 Min“): dünn, in Textfarbe. */
    val zahl = TextStyle(
        fontFamily = Figtree,
        fontWeight = FontWeight.Normal,
        fontSize = 26.sp,
        lineHeight = 30.sp,
        letterSpacing = (-0.02).em,
        fontFeatureSettings = TABELLENZIFFERN,
    )

    /** Zählerstand in einer Zeile. */
    val wert = TextStyle(
        fontFamily = Figtree,
        fontWeight = FontWeight.SemiBold,
        fontSize = 18.sp,
        lineHeight = 22.sp,
        fontFeatureSettings = TABELLENZIFFERN,
    )

    /** Titel einer Ansicht. */
    val titel = TextStyle(
        fontFamily = Figtree,
        fontWeight = FontWeight.SemiBold,
        fontSize = 16.sp,
        lineHeight = 20.sp,
        letterSpacing = (-0.015).em,
    )

    /** Knöpfe und Namen von Zeilen. */
    val label = TextStyle(
        fontFamily = Figtree,
        fontWeight = FontWeight.Medium,
        fontSize = 15.sp,
        lineHeight = 19.sp,
    )

    /** Nebentext, Hinweise, Fehlertexte. */
    val klein = TextStyle(
        fontFamily = Figtree,
        fontWeight = FontWeight.Normal,
        fontSize = 13.sp,
        lineHeight = 17.sp,
        fontFeatureSettings = TABELLENZIFFERN,
    )

    /** Gruppenlabel in Versalien („UNTERBRECHUNGEN“). */
    val gruppe = TextStyle(
        fontFamily = Figtree,
        fontWeight = FontWeight.Medium,
        fontSize = 11.sp,
        lineHeight = 15.sp,
        letterSpacing = 0.08.em,
    )
}

/** Für die Bausteine von Wear OS: alles in Figtree, Knöpfe in 500. */
private val MhWearTypo: Typography = Typography(defaultFontFamily = Figtree).let { t ->
    t.copy(
        display1 = t.display1.copy(fontWeight = FontWeight.Normal),
        display2 = t.display2.copy(fontWeight = FontWeight.Normal),
        display3 = t.display3.copy(fontWeight = FontWeight.Normal),
        title1 = t.title1.copy(fontWeight = FontWeight.SemiBold),
        title2 = t.title2.copy(fontWeight = FontWeight.SemiBold),
        title3 = t.title3.copy(fontWeight = FontWeight.SemiBold),
        button = MhTypo.label,
    )
}

/** Maße aus dem Guide. */
object Mh {
    val farben: MhFarben = MhDunkel

    /** Karten und Zeilen mit eigener Fläche. */
    val radiusLg = 14.dp

    /** Haarlinie. */
    val linie = 1.dp

    /** Kleinste Tippfläche (Guide: 48 dp auf Android). */
    val tippflaeche = 48.dp
}

@Composable
fun MhUhrTheme(inhalt: @Composable () -> Unit) {
    MaterialTheme(colors = MhWearFarben, typography = MhWearTypo, content = inhalt)
}

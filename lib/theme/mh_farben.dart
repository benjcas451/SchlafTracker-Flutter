import 'package:material_ui/material_ui.dart';

/// Rollen-Farben von „Minze & Honig“ für einen Modus (hell oder dunkel).
///
/// Quelle: `DesignGuide/tokens/design-tokens.json`, Abschnitt `semantic`; die
/// Namen sind dieselben. Bausteine benutzen nur diese Rollen, nie Skalenwerte.
/// Zugriff in Widgets: `context.mh`.
@immutable
class MhFarben extends ThemeExtension<MhFarben> {
  const MhFarben({
    required this.istDunkel,
    required this.bg,
    required this.surface,
    required this.surfaceSubtle,
    required this.surfaceRaised,
    required this.segmentOn,
    required this.fieldBg,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textStrong,
    required this.textSecondary,
    required this.textTertiary,
    required this.textDisabled,
    required this.link,
    required this.primary,
    required this.onPrimary,
    required this.danger,
    required this.onDanger,
    required this.focusRing,
    required this.selectedBg,
    required this.onSelected,
    required this.tint,
    required this.onTint,
    required this.highlight,
    required this.onHighlight,
    required this.textGreen,
    required this.textYellow,
    required this.textPurple,
    required this.data1,
    required this.data2,
    required this.data3,
    required this.data4,
    required this.data5,
    required this.data6,
    required this.dataTrack,
    required this.successFg,
    required this.successBg,
    required this.warningFg,
    required this.warningBg,
    required this.errorFg,
    required this.errorBg,
    required this.infoFg,
    required this.infoBg,
  });

  final bool istDunkel;

  /// Seitengrund.
  final Color bg;

  /// Karten und Eintrags-Knöpfe.
  final Color surface;

  /// Segment-Grund, gedrückte Flächen.
  final Color surfaceSubtle;

  /// Dialoge und Menüs.
  final Color surfaceRaised;

  /// Aktives Segment.
  final Color segmentOn;

  /// Eingabefelder.
  final Color fieldBg;

  /// Haarlinien und Karten.
  final Color border;

  /// Felder und Nebenknöpfe.
  final Color borderStrong;

  /// Fließtext.
  final Color text;

  /// Titel und Werte.
  final Color textStrong;

  /// Nebentext und Labels.
  final Color textSecondary;

  /// Gruppenlabels und Pfeile.
  final Color textTertiary;

  final Color textDisabled;
  final Color link;

  /// Die eine Hauptaktion einer Ansicht.
  final Color primary;
  final Color onPrimary;

  /// Löschen und Fehler.
  final Color danger;
  final Color onDanger;
  final Color focusRing;

  /// Gewählte Option.
  final Color selectedBg;
  final Color onSelected;

  /// Symbolgrund und Marken.
  final Color tint;
  final Color onTint;

  /// Kleine Hinweis-Marken.
  final Color highlight;
  final Color onHighlight;

  final Color textGreen;
  final Color textYellow;
  final Color textPurple;

  /// Datenfarben für Punkte, Balken und Diagramme (`data-1` bis `data-6`).
  final Color data1;
  final Color data2;
  final Color data3;
  final Color data4;
  final Color data5;
  final Color data6;

  /// Spur hinter Balken.
  final Color dataTrack;

  final Color successFg;
  final Color successBg;
  final Color warningFg;
  final Color warningBg;
  final Color errorFg;
  final Color errorBg;
  final Color infoFg;
  final Color infoBg;

  static const MhFarben hell = MhFarben(
    istDunkel: false,
    bg: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFF6F8F6),
    surfaceRaised: Color(0xFFFFFFFF),
    segmentOn: Color(0xFFFFFFFF),
    fieldBg: Color(0xFFFFFFFF),
    border: Color(0xFFE7EBE8),
    borderStrong: Color(0xFFDFE4E1),
    text: Color(0xFF2E332F),
    textStrong: Color(0xFF1F2221),
    textSecondary: Color(0xFF5D655F),
    textTertiary: Color(0xFF7C857F),
    textDisabled: Color(0xFFA2ABA6),
    link: Color(0xFF38664C),
    primary: Color(0xFF38664C),
    onPrimary: Color(0xFFFFFFFF),
    danger: Color(0xFFB3453E),
    onDanger: Color(0xFFFFFFFF),
    focusRing: Color(0xFF5FA07C),
    selectedBg: Color(0xFFE1F3E8),
    onSelected: Color(0xFF2C4F3B),
    tint: Color(0xFFF2FAF5),
    onTint: Color(0xFF38664C),
    highlight: Color(0xFFFBF3D3),
    onHighlight: Color(0xFF473A17),
    textGreen: Color(0xFF38664C),
    textYellow: Color(0xFF8A6F26),
    textPurple: Color(0xFF7D5591),
    data1: Color(0xFF82BD9B),
    data2: Color(0xFFEDD374),
    data3: Color(0xFFB592CA),
    data4: Color(0xFF47825F),
    data5: Color(0xFFA2ABA6),
    data6: Color(0xFF7D5591),
    dataTrack: Color(0xFFEDF0EE),
    successFg: Color(0xFF38664C),
    successBg: Color(0xFFE1F3E8),
    warningFg: Color(0xFF8A6F26),
    warningBg: Color(0xFFFBF3D3),
    errorFg: Color(0xFFB3453E),
    errorBg: Color(0xFFFAE3E1),
    infoFg: Color(0xFF7D5591),
    infoBg: Color(0xFFF1E9F6),
  );

  static const MhFarben dunkel = MhFarben(
    istDunkel: true,
    bg: Color(0xFF1F2221),
    surface: Color(0xFF262A28),
    surfaceSubtle: Color(0xFF2B302D),
    surfaceRaised: Color(0xFF2E3330),
    segmentOn: Color(0xFF343A36),
    fieldBg: Color(0xFF1F2221),
    border: Color(0xFF343A36),
    borderStrong: Color(0xFF454C47),
    text: Color(0xFFE6EAE7),
    textStrong: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFA9B0AB),
    textTertiary: Color(0xFF8A938D),
    textDisabled: Color(0xFF6B736E),
    link: Color(0xFFA8D5BA),
    primary: Color(0xFF82BD9B),
    onPrimary: Color(0xFF1F2221),
    danger: Color(0xFFF0B6B1),
    onDanger: Color(0xFF1F2221),
    focusRing: Color(0xFFA8D5BA),
    selectedBg: Color(0xFF2C4F3B),
    onSelected: Color(0xFFC8E8D4),
    tint: Color(0xFF263B2F),
    onTint: Color(0xFFA8D5BA),
    highlight: Color(0xFF3B3524),
    onHighlight: Color(0xFFF9EDBB),
    textGreen: Color(0xFFA8D5BA),
    textYellow: Color(0xFFF7E8A4),
    textPurple: Color(0xFFCDB4DB),
    data1: Color(0xFFA8D5BA),
    data2: Color(0xFFF7E8A4),
    data3: Color(0xFFCDB4DB),
    data4: Color(0xFF5FA07C),
    data5: Color(0xFF7C857F),
    data6: Color(0xFF9A6FB0),
    dataTrack: Color(0xFF343A36),
    successFg: Color(0xFFA8D5BA),
    successBg: Color(0xFF263B2F),
    warningFg: Color(0xFFF7E8A4),
    warningBg: Color(0xFF3B3524),
    errorFg: Color(0xFFF0B6B1),
    errorBg: Color(0xFF3F2523),
    infoFg: Color(0xFFCDB4DB),
    infoBg: Color(0xFF352B3C),
  );

  /// Die sechs Datenfarben in der Reihenfolge des Guides.
  List<Color> get datenfarben => <Color>[
    data1,
    data2,
    data3,
    data4,
    data5,
    data6,
  ];

  /// Datenfarbe zu einem Namen aus dem Verlauf-Vertrag (`data-1` bis
  /// `data-6`). Unbekannte Namen ergeben `data-1`, wie in den Schwester-Apps.
  Color daten(String name) => switch (name) {
    'data-2' => data2,
    'data-3' => data3,
    'data-4' => data4,
    'data-5' => data5,
    'data-6' => data6,
    _ => data1,
  };

  /// Alle Rollen unter ihrem Namen aus den Tokens.
  Map<String, Color> get rollen => <String, Color>{
    'bg': bg,
    'surface': surface,
    'surfaceSubtle': surfaceSubtle,
    'surfaceRaised': surfaceRaised,
    'segmentOn': segmentOn,
    'fieldBg': fieldBg,
    'border': border,
    'borderStrong': borderStrong,
    'text': text,
    'textStrong': textStrong,
    'textSecondary': textSecondary,
    'textTertiary': textTertiary,
    'textDisabled': textDisabled,
    'link': link,
    'primary': primary,
    'onPrimary': onPrimary,
    'danger': danger,
    'onDanger': onDanger,
    'focusRing': focusRing,
    'selectedBg': selectedBg,
    'onSelected': onSelected,
    'tint': tint,
    'onTint': onTint,
    'highlight': highlight,
    'onHighlight': onHighlight,
    'textGreen': textGreen,
    'textYellow': textYellow,
    'textPurple': textPurple,
    'data1': data1,
    'data2': data2,
    'data3': data3,
    'data4': data4,
    'data5': data5,
    'data6': data6,
    'dataTrack': dataTrack,
    'successFg': successFg,
    'successBg': successBg,
    'warningFg': warningFg,
    'warningBg': warningBg,
    'errorFg': errorFg,
    'errorBg': errorBg,
    'infoFg': infoFg,
    'infoBg': infoBg,
  };

  /// Die Modi sind fest; angepasste Kopien gibt es nicht.
  @override
  MhFarben copyWith() => this;

  @override
  MhFarben lerp(ThemeExtension<MhFarben>? other, double t) {
    if (other is! MhFarben || identical(other, this)) return this;
    Color m(Color a, Color b) => Color.lerp(a, b, t)!;
    return MhFarben(
      istDunkel: t < 0.5 ? istDunkel : other.istDunkel,
      bg: m(bg, other.bg),
      surface: m(surface, other.surface),
      surfaceSubtle: m(surfaceSubtle, other.surfaceSubtle),
      surfaceRaised: m(surfaceRaised, other.surfaceRaised),
      segmentOn: m(segmentOn, other.segmentOn),
      fieldBg: m(fieldBg, other.fieldBg),
      border: m(border, other.border),
      borderStrong: m(borderStrong, other.borderStrong),
      text: m(text, other.text),
      textStrong: m(textStrong, other.textStrong),
      textSecondary: m(textSecondary, other.textSecondary),
      textTertiary: m(textTertiary, other.textTertiary),
      textDisabled: m(textDisabled, other.textDisabled),
      link: m(link, other.link),
      primary: m(primary, other.primary),
      onPrimary: m(onPrimary, other.onPrimary),
      danger: m(danger, other.danger),
      onDanger: m(onDanger, other.onDanger),
      focusRing: m(focusRing, other.focusRing),
      selectedBg: m(selectedBg, other.selectedBg),
      onSelected: m(onSelected, other.onSelected),
      tint: m(tint, other.tint),
      onTint: m(onTint, other.onTint),
      highlight: m(highlight, other.highlight),
      onHighlight: m(onHighlight, other.onHighlight),
      textGreen: m(textGreen, other.textGreen),
      textYellow: m(textYellow, other.textYellow),
      textPurple: m(textPurple, other.textPurple),
      data1: m(data1, other.data1),
      data2: m(data2, other.data2),
      data3: m(data3, other.data3),
      data4: m(data4, other.data4),
      data5: m(data5, other.data5),
      data6: m(data6, other.data6),
      dataTrack: m(dataTrack, other.dataTrack),
      successFg: m(successFg, other.successFg),
      successBg: m(successBg, other.successBg),
      warningFg: m(warningFg, other.warningFg),
      warningBg: m(warningBg, other.warningBg),
      errorFg: m(errorFg, other.errorFg),
      errorBg: m(errorBg, other.errorBg),
      infoFg: m(infoFg, other.infoFg),
      infoBg: m(infoBg, other.infoBg),
    );
  }
}

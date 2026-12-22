import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/mh_theme.dart';
import 'mh_symbol.dart';

/// Feld: Label über dem Inhalt, Hinweis darunter.
class MhFeld extends StatelessWidget {
  const MhFeld({
    super.key,
    required this.label,
    required this.child,
    this.zusatz,
    this.hinweis,
  });

  final String label;

  /// Kurzer Zusatz neben dem Label („freiwillig“).
  final String? zusatz;
  final String? hinweis;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Das Eingabefeld trägt das Label selbst; hier wäre es doppelt.
        ExcludeSemantics(
          child: Text.rich(
            TextSpan(
              text: label,
              style: MhTypo.label.copyWith(color: f.textStrong),
              children: <InlineSpan>[
                if (zusatz != null)
                  TextSpan(
                    text: '  $zusatz',
                    style: MhTypo.small.copyWith(color: f.textSecondary),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        child,
        if (hinweis != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(hinweis!, style: MhTypo.small.copyWith(color: f.textSecondary)),
        ],
      ],
    );
  }
}

/// Eingabefeld mit Label darüber: Radius 10, Haarlinie, im Fokus der Ring in
/// Minze (Farben und Form kommen aus dem Theme).
class MhTextFeld extends StatelessWidget {
  const MhTextFeld({
    super.key,
    required this.label,
    required this.controller,
    this.zusatz,
    this.hinweis,
    this.platzhalter,
    this.fehler,
    this.focusNode,
    this.tastatur,
    this.eingabeAktion,
    this.onAbschluss,
    this.onAenderung,
    this.maxLaenge,
    this.zeilen = 1,
    this.verdeckt = false,
    this.rechts,
    this.aktiv = true,
  });

  final String label;
  final String? zusatz;
  final String? hinweis;
  final String? platzhalter;

  /// Fehlertext unter dem Feld; färbt den Rand rot.
  final String? fehler;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final TextInputType? tastatur;
  final TextInputAction? eingabeAktion;

  /// „Fertig“ auf der Tastatur.
  final ValueChanged<String>? onAbschluss;
  final ValueChanged<String>? onAenderung;

  /// Höchstzahl der Zeichen; darunter steht dann ein Zähler.
  final int? maxLaenge;

  /// Höchstzahl sichtbarer Zeilen; das Feld wächst bis dahin mit.
  final int zeilen;

  /// Geheimnis: Zeichen als Punkte, keine Vorschläge der Tastatur.
  final bool verdeckt;

  /// Knopf im Feld rechts (Auge).
  final Widget? rechts;
  final bool aktiv;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    return MhFeld(
      label: label,
      zusatz: zusatz,
      hinweis: hinweis,
      child: Semantics(
        label: label,
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          enabled: aktiv,
          obscureText: verdeckt,
          autocorrect: false,
          enableSuggestions: !verdeckt && tastatur != TextInputType.url,
          keyboardType: tastatur,
          textInputAction: eingabeAktion,
          onSubmitted: onAbschluss,
          // Tipp neben das Feld schließt die Tastatur; die Einstellungen
          // übernehmen die Eingabe, sobald das Feld verlassen ist.
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          onChanged: onAenderung,
          maxLength: maxLaenge,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          minLines: 1,
          maxLines: verdeckt ? 1 : zeilen,
          style: MhTypo.body.copyWith(color: f.text),
          decoration: InputDecoration(
            hintText: platzhalter,
            errorText: fehler,
            suffixIcon: rechts,
            suffixIconConstraints: const BoxConstraints(
              minWidth: Mh.touch,
              minHeight: Mh.touch,
            ),
          ),
        ),
      ),
    );
  }
}

/// Eingabefeld für Schlüssel und Token: verdeckt, mit Auge zum Aufdecken.
class MhGeheimFeld extends StatefulWidget {
  const MhGeheimFeld({
    super.key,
    required this.label,
    required this.controller,
    this.zusatz,
    this.hinweis,
    this.focusNode,
    this.onAbschluss,
  });

  final String label;
  final String? zusatz;
  final String? hinweis;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onAbschluss;

  @override
  State<MhGeheimFeld> createState() => _MhGeheimFeldState();
}

class _MhGeheimFeldState extends State<MhGeheimFeld> {
  bool _sichtbar = false;

  @override
  Widget build(BuildContext context) => MhTextFeld(
    label: widget.label,
    zusatz: widget.zusatz,
    hinweis: widget.hinweis,
    controller: widget.controller,
    focusNode: widget.focusNode,
    verdeckt: !_sichtbar,
    tastatur: TextInputType.visiblePassword,
    eingabeAktion: TextInputAction.done,
    onAbschluss: widget.onAbschluss,
    rechts: MhSymbolKnopf(
      _sichtbar ? MhSymbole.eyeOff : MhSymbole.eye,
      beschreibung: _sichtbar
          ? '${widget.label} verbergen'
          : '${widget.label} anzeigen',
      onPressed: () => setState(() => _sichtbar = !_sichtbar),
    ),
  );
}

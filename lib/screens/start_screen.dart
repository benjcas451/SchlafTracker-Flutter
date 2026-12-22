import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../texte/app_info.dart';
import '../widgets/mh.dart';
import 'eintragen_ansicht.dart';
import 'verlauf_screen.dart';
import 'wege.dart';

/// Startseite: Kopf mit „Aktualisieren“ und „Einstellungen“, darunter der
/// Umschalter „Eintragen | Verlauf“ wie in den Schwester-Apps.
///
/// Meldungen aus [AppState] („Aufgewacht nach …“, verworfene Tipps, neu
/// geladener Stand) erscheinen als kurze Meldung unten.
class StartScreen extends StatefulWidget {
  const StartScreen({super.key});

  static const List<String> ansichten = <String>['Eintragen', 'Verlauf'];

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  int _ansicht = 0;
  int _verlaufNeu = 0;
  AppState? _state;
  bool _meldungGeplant = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppState state = context.read<AppState>();
    if (identical(state, _state)) return;
    _state?.removeListener(_meldungZeigen);
    _state = state..addListener(_meldungZeigen);
    _meldungZeigen();
  }

  @override
  void dispose() {
    _state?.removeListener(_meldungZeigen);
    super.dispose();
  }

  /// Zeigt eine neue Meldung und nimmt sie aus dem Zustand. Nicht mitten in
  /// einer Benachrichtigung, sondern gleich danach.
  void _meldungZeigen() {
    if (_meldungGeplant || _state?.meldung == null) return;
    _meldungGeplant = true;
    scheduleMicrotask(() {
      _meldungGeplant = false;
      final String? text = _state?.meldung;
      if (!mounted || text == null) return;
      _state?.meldungGelesen();
      mhToast(context, text);
    });
  }

  void _aktualisieren() {
    if (_ansicht == 1) {
      setState(() => _verlaufNeu++);
    } else {
      unawaited(context.read<AppState>().laden());
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool laedt = context.select<AppState, bool>((AppState s) => s.laedt);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Mh.breiteApp),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                MhKopf(
                  titel: appTitel,
                  symbole: <Widget>[
                    MhSymbolKnopf(
                      MhSymbole.refresh,
                      beschreibung: 'Aktualisieren',
                      onPressed: laedt ? null : _aktualisieren,
                    ),
                    MhSymbolKnopf(
                      MhSymbole.sliders,
                      beschreibung: 'Einstellungen',
                      onPressed: () => oeffneEinstellungen(context),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Mh.rand,
                    0,
                    Mh.rand,
                    Mh.abstand2,
                  ),
                  child: MhSegmente(
                    optionen: StartScreen.ansichten,
                    gewaehlt: _ansicht,
                    onWahl: (int i) => setState(() => _ansicht = i),
                  ),
                ),
                Expanded(
                  child: _ansicht == 0
                      ? const EintragenAnsicht()
                      : VerlaufScreen(neuLaden: _verlaufNeu),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

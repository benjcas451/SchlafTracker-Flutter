import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'screens/app_uhr.dart';
import 'screens/datei_dienst.dart';
import 'screens/start_screen.dart';
import 'settings/app_settings.dart';
import 'state/app_state.dart';
import 'texte/app_info.dart';
import 'theme/mh_theme.dart';

/// Die App: stellt Einstellungen, Zustand, Dateidialoge und Uhr bereit, setzt
/// das Theme „Minze & Honig“ (hell oder dunkel nach dem System) und zeigt die
/// Startseite.
///
/// Beim Zurückkehren in die App wird der Stand neu geladen: Das andere Gerät
/// kann inzwischen getippt haben.
class SchlafApp extends StatefulWidget {
  const SchlafApp({
    super.key,
    required this.einstellungen,
    required this.state,
    this.dateien = const GeraeteDateien(),
    this.uhr = const AppUhr(),
  });

  final AppSettings einstellungen;
  final AppState state;

  /// Dateiauswahl und Speichern; in Tests nachgestellt.
  final DateiDienst dateien;

  /// Uhr der Oberfläche; in Tests dieselbe wie die des Zustands.
  final AppUhr uhr;

  @override
  State<SchlafApp> createState() => _SchlafAppState();
}

class _SchlafAppState extends State<SchlafApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      widget.state.lebenszyklus(state);

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: <SingleChildWidget>[
      ChangeNotifierProvider<AppSettings>.value(value: widget.einstellungen),
      ChangeNotifierProvider<AppState>.value(value: widget.state),
      Provider<DateiDienst>.value(value: widget.dateien),
      Provider<AppUhr>.value(value: widget.uhr),
    ],
    child: MaterialApp(
      title: appTitel,
      debugShowCheckedModeBanner: false,
      theme: mhTheme(Brightness.light),
      darkTheme: mhTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      locale: const Locale('de'),
      supportedLocales: const <Locale>[Locale('de')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const StartScreen(),
    ),
  );
}

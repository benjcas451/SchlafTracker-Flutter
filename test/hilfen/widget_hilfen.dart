import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schlaf/theme/mh_theme.dart';

/// Lädt Figtree aus den Assets. Ohne das rechnet der Test mit einer
/// Ersatzschrift, in der jedes Zeichen ein Quadrat ist: Texte wären viel
/// breiter als auf dem Gerät und Prüfungen auf Überlauf sagten nichts aus.
Future<void> schriftLaden() async {
  final FontLoader lader = FontLoader(MhTypo.familie);
  for (final String schnitt in <String>['Regular', 'Medium', 'SemiBold']) {
    lader.addFont(
      File('assets/fonts/Figtree-$schnitt.ttf')
          .readAsBytes()
          .then((Uint8List bytes) => ByteData.sublistView(bytes)),
    );
  }
  await lader.load();
}

/// Kleines Handy im Hochformat (logische Pixel).
const Size handyKlein = Size(360, 720);

/// Stellt die Fläche des Tests auf die Größe eines Handys.
void handy(WidgetTester tester, [Size groesse = handyKlein]) {
  tester.view.physicalSize = groesse;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// App-Rahmen für Tests: Theme, deutsche Texte der Plattformdialoge und eine
/// einstellbare Schriftgröße.
Widget mhRahmen(
  Widget kind, {
  Brightness modus = Brightness.light,
  double schrift = 1,
  NavigatorObserver? beobachter,
}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: mhTheme(modus),
  locale: const Locale('de'),
  supportedLocales: const <Locale>[Locale('de')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  navigatorObservers: <NavigatorObserver>[?beobachter],
  builder: (BuildContext context, Widget? child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(schrift)),
    child: child!,
  ),
  home: kind,
);

/// Wie [mhRahmen], mit einer scrollbaren Seite um [kinder].
Widget mhSeite(
  List<Widget> kinder, {
  Brightness modus = Brightness.light,
  double schrift = 1,
}) => mhRahmen(
  Scaffold(
    body: SafeArea(
      child: ListView(padding: const EdgeInsets.all(Mh.rand), children: kinder),
    ),
  ),
  modus: modus,
  schrift: schrift,
);

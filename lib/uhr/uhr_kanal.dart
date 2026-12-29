import 'dart:async';

import 'package:flutter/services.dart';

import 'uhr_bruecke.dart';

/// Verbindet die [UhrBruecke] mit dem nativen Teil der App.
///
/// Dort nimmt auf Android ein `WearableListenerService` die Anfragen der
/// Wear-OS-App entgegen, auf iOS die `WCSession` die der Apple Watch. Beide
/// reichen den JSON-Text über diesen Kanal herein und schicken die Antwort
/// zurück. Läuft die App nicht, startet der native Teil sie ohne Oberfläche
/// (Einstieg `uhrMain` in `main.dart`).
abstract final class UhrKanal {
  /// Name des Kanals; steht genauso in `UhrZentrale.kt` und `UhrZentrale.swift`.
  static const String name = 'org.dwarftsch.schlaf/uhr';

  /// Eine Anfrage der Uhr: Argument und Antwort sind JSON-Text.
  static const String methodeAnfrage = 'anfrage';

  /// Meldet dem nativen Teil, dass ab jetzt Anfragen beantwortet werden.
  static const String methodeBereit = 'bereit';

  static const MethodChannel _kanal = MethodChannel(name);

  /// Nimmt ab jetzt Anfragen entgegen und sagt das dem nativen Teil.
  static Future<void> verbinden(UhrBruecke bruecke) async {
    _kanal.setMethodCallHandler((MethodCall aufruf) async {
      if (aufruf.method != methodeAnfrage) throw MissingPluginException();
      final Object? anfrage = aufruf.arguments;
      return bruecke.beantworteText(anfrage is String ? anfrage : '');
    });
    try {
      await _kanal.invokeMethod<void>(methodeBereit);
    } on MissingPluginException {
      // Kein nativer Teil (Tests, andere Plattform): Dann fragt auch niemand.
    }
  }
}

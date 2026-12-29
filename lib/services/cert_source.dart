import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'fehler.dart';

/// Client-Zertifikat für die Anmeldeart mTLS: `client.crt` und `client.key`
/// als PEM im privaten Speicher der App.
///
/// Die Dateiauswahl der Oberfläche liefert Bytes; [importieren] legt sie ab.
/// Im Repo und im Programm liegt kein Zertifikat.
class CertSource {
  CertSource({
    Future<Directory> Function()? ordner,
    @visibleForTesting this.vertrauteWurzeln,
  }) : _ordner = ordner ?? appOrdner;

  static const String zertifikatDatei = 'client.crt';
  static const String schluesselDatei = 'client.key';

  final Future<Directory> Function() _ordner;

  /// Nur für Tests: zusätzliche Wurzel (PEM), der beim Server vertraut wird.
  final List<int>? vertrauteWurzeln;

  SecurityContext? _kontext;

  /// Ablage im App-Speicher (nicht in „Dokumente“, also nicht über die
  /// Dateien-App sichtbar).
  static Future<Directory> appOrdner() async {
    final Directory basis = await getApplicationSupportDirectory();
    return Directory(p.join(basis.path, 'zertifikat'));
  }

  Future<File> _datei(String name) async =>
      File(p.join((await _ordner()).path, name));

  /// Welche der beiden Dateien liegen vor?
  Future<({bool zertifikat, bool schluessel})> vorhanden() async => (
    zertifikat: await (await _datei(zertifikatDatei)).exists(),
    schluessel: await (await _datei(schluesselDatei)).exists(),
  );

  /// Legt eine ausgewählte Datei als Zertifikat bzw. Schlüssel ab.
  /// Wirft [SchlafFehler], wenn der Inhalt kein passendes PEM ist.
  Future<void> importieren(List<int> bytes, {required bool schluessel}) async {
    final String text = utf8.decode(bytes, allowMalformed: true);
    if (schluessel) {
      if (text.contains('ENCRYPTED')) {
        throw const SchlafFehler.einstellung(
          'Der Schlüssel ist mit einem Passwort geschützt. '
          'Bitte eine Datei ohne Passwort wählen.',
        );
      }
      if (!RegExp(r'-----BEGIN [A-Z ]*PRIVATE KEY-----').hasMatch(text)) {
        throw const SchlafFehler.einstellung(
          'Die Datei enthält keinen Schlüssel im PEM-Format (client.key).',
        );
      }
    } else if (!text.contains('-----BEGIN CERTIFICATE-----')) {
      throw const SchlafFehler.einstellung(
        'Die Datei enthält kein Zertifikat im PEM-Format (client.crt).',
      );
    }
    final Directory ordner = await _ordner();
    await ordner.create(recursive: true);
    await File(
      p.join(ordner.path, schluessel ? schluesselDatei : zertifikatDatei),
    ).writeAsBytes(bytes, flush: true);
    _kontext = null;
  }

  /// Beide Dateien als Bytes, so wie sie ausgewählt wurden; `null`, wenn
  /// eine fehlt. Damit übernimmt die Uhr die Verbindung des Handys.
  Future<({List<int> zertifikat, List<int> schluessel})?> lesen() async {
    final File zertifikat = await _datei(zertifikatDatei);
    final File schluessel = await _datei(schluesselDatei);
    if (!await zertifikat.exists() || !await schluessel.exists()) return null;
    return (
      zertifikat: await zertifikat.readAsBytes(),
      schluessel: await schluessel.readAsBytes(),
    );
  }

  /// Entfernt Zertifikat und Schlüssel vom Gerät.
  Future<void> loeschen() async {
    for (final String name in <String>[zertifikatDatei, schluesselDatei]) {
      final File datei = await _datei(name);
      if (await datei.exists()) await datei.delete();
    }
    _kontext = null;
  }

  /// Lädt Zertifikat und Schlüssel beim ersten Aufruf und hält sie danach.
  /// Wirft [SchlafFehler], wenn etwas fehlt oder nicht zusammenpasst.
  Future<SecurityContext> securityContext() async {
    final SecurityContext? bekannt = _kontext;
    if (bekannt != null) return bekannt;

    final File zertifikat = await _datei(zertifikatDatei);
    final File schluessel = await _datei(schluesselDatei);
    if (!await zertifikat.exists() || !await schluessel.exists()) {
      throw const SchlafFehler.einstellung(
        'Das Client-Zertifikat fehlt. Bitte in den Einstellungen '
        'client.crt und client.key auswählen.',
      );
    }
    final SecurityContext kontext = SecurityContext(withTrustedRoots: true);
    try {
      final List<int>? wurzeln = vertrauteWurzeln;
      if (wurzeln != null) kontext.setTrustedCertificatesBytes(wurzeln);
      kontext.useCertificateChainBytes(await zertifikat.readAsBytes());
      kontext.usePrivateKeyBytes(await schluessel.readAsBytes());
    } on IOException {
      throw const SchlafFehler.einstellung(
        'Das Client-Zertifikat lässt sich nicht laden. Erwartet werden '
        'client.crt und client.key im PEM-Format, der Schlüssel ohne Passwort.',
      );
    }
    return _kontext = kontext;
  }

  /// Prüft, ob sich das abgelegte Paar laden lässt (für die Einstellungen).
  Future<void> pruefen() async {
    _kontext = null;
    await securityContext();
  }
}

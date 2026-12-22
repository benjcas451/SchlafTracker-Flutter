import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../services/fehler.dart';

/// Eine vom Menschen ausgewählte Datei.
class GewaehlteDatei {
  const GewaehlteDatei(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

/// Dateiauswahl und Speichern-Dialog des Geräts. Die Einstellungen sprechen
/// nur diese Schnittstelle an; Tests stellen sie nach.
abstract class DateiDienst {
  /// Lässt eine Datei auswählen und liest sie. `null`: abgebrochen. Wirft
  /// [SchlafFehler], wenn sie größer ist als [maxBytes] oder sich nicht
  /// lesen lässt.
  Future<GewaehlteDatei?> waehlen({String? titel, int maxBytes});

  /// Öffnet „Speichern unter“ mit dem vorgeschlagenen [name] und schreibt
  /// [bytes]. `false`: abgebrochen.
  Future<bool> speichern({
    required String name,
    required Uint8List bytes,
    String mimeType,
  });
}

/// Die Dateidialoge der Plattform über `file_picker` (Android: Storage Access
/// Framework, iOS: Dokumentauswahl). Dafür braucht die App keine
/// Berechtigung.
class GeraeteDateien implements DateiDienst {
  const GeraeteDateien();

  /// Zertifikate und Sicherungen sind klein; alles darüber ist ein Versehen.
  static const int standardMax = 16 * 1024 * 1024;

  @override
  Future<GewaehlteDatei?> waehlen({
    String? titel,
    int maxBytes = standardMax,
  }) async {
    final PlatformFile? datei = await FilePicker.pickFile(dialogTitle: titel);
    if (datei == null) return null;
    return lesen(
      name: datei.name,
      laenge: datei.length,
      bytes: datei.readAsBytes,
      maxBytes: maxBytes,
    );
  }

  /// Liest eine ausgewählte Datei, höchstens [maxBytes]. Meldet die Plattform
  /// die [laenge] vorab, wird eine zu große Datei gar nicht erst gelesen.
  @visibleForTesting
  static Future<GewaehlteDatei> lesen({
    required String name,
    required Future<int?> Function() laenge,
    required Future<Uint8List> Function() bytes,
    required int maxBytes,
  }) async {
    const SchlafFehler zuGross = SchlafFehler.hinweis('Die Datei ist zu groß.');
    try {
      final int? vorab = await laenge();
      if (vorab != null && vorab > maxBytes) throw zuGross;
      final Uint8List inhalt = await bytes();
      if (inhalt.length > maxBytes) throw zuGross;
      return GewaehlteDatei(name, inhalt);
    } on SchlafFehler {
      rethrow;
    } on Object {
      throw const SchlafFehler.hinweis('Die Datei lässt sich nicht lesen.');
    }
  }

  @override
  Future<bool> speichern({
    required String name,
    required Uint8List bytes,
    String mimeType = 'application/json',
  }) async {
    try {
      final Uri? ziel = await FilePicker.saveFile(
        fileName: name,
        bytes: bytes,
        mimeType: mimeType,
      );
      return ziel != null;
    } on Object {
      throw const SchlafFehler.hinweis('Die Datei ließ sich nicht speichern.');
    }
  }
}

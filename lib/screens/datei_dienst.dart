import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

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
    try {
      final int? laenge = await datei.length();
      if (laenge != null && laenge > maxBytes) {
        throw const SchlafFehler.hinweis('Die Datei ist zu groß.');
      }
      final Uint8List bytes = await datei.readAsBytes();
      if (bytes.length > maxBytes) {
        throw const SchlafFehler.hinweis('Die Datei ist zu groß.');
      }
      return GewaehlteDatei(datei.name, bytes);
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

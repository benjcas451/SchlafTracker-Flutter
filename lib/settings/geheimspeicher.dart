import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Ablage für Schlüssel und Token. In der App der Schlüsselspeicher des
/// Geräts ([SichererSpeicher]), in Tests ein Speicher im Arbeitsspeicher.
abstract class Geheimspeicher {
  Future<Map<String, String>> alle();

  Future<void> schreiben(String name, String wert);

  Future<void> loeschen(String name);
}

/// Android Keystore bzw. iOS-Schlüsselbund über `flutter_secure_storage`.
class SichererSpeicher implements Geheimspeicher {
  const SichererSpeicher([this._speicher = const FlutterSecureStorage()]);

  final FlutterSecureStorage _speicher;

  @override
  Future<Map<String, String>> alle() => _speicher.readAll();

  @override
  Future<void> schreiben(String name, String wert) =>
      _speicher.write(key: name, value: wert);

  @override
  Future<void> loeschen(String name) => _speicher.delete(key: name);
}

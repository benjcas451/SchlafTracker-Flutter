import 'package:schlaf/settings/geheimspeicher.dart';

/// Geheimspeicher im Arbeitsspeicher, für Tests.
class TestSpeicher implements Geheimspeicher {
  TestSpeicher([Map<String, String>? werte])
    : werte = werte ?? <String, String>{};

  final Map<String, String> werte;

  /// `true`: Jeder Zugriff scheitert (Gerät ohne nutzbaren Schlüsselspeicher).
  bool gestoert = false;

  void _pruefen() {
    if (gestoert) throw Exception('Schlüsselspeicher nicht verfügbar');
  }

  @override
  Future<Map<String, String>> alle() async {
    _pruefen();
    return Map<String, String>.of(werte);
  }

  @override
  Future<void> schreiben(String name, String wert) async {
    _pruefen();
    werte[name] = wert;
  }

  @override
  Future<void> loeschen(String name) async {
    _pruefen();
    werte.remove(name);
  }
}

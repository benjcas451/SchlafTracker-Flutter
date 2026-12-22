import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/models/verlauf.dart';
import 'package:schlaf/services/verlauf_beispiel.dart';

/// Stellt die Assets der App nach: liefert für jeden Pfad die Testdatei und
/// merkt sich, wonach gefragt wurde.
class _TestBundle extends CachingAssetBundle {
  final List<String> gefragt = <String>[];

  @override
  Future<ByteData> load(String key) async {
    gefragt.add(key);
    final Uint8List bytes = await File('test/daten/verlauf_beispiel.json')
        .readAsBytes();
    return ByteData.sublistView(bytes);
  }
}

void main() {
  test('Pfad der Beispieldateien je Zeitraum', () {
    expect(verlaufBeispielPfad('7t'), 'assets/verlauf/schlaf-7t.json');
    expect(verlaufBeispielPfad('1j'), 'assets/verlauf/schlaf-1j.json');
  });

  test('lädt die Beispielantwort aus den Assets', () async {
    final _TestBundle bundle = _TestBundle();
    final VerlaufLader lader = verlaufAusAssets(bundle);

    final Verlauf verlauf = Verlauf.ausText(await lader('30t'));

    expect(bundle.gefragt, <String>['assets/verlauf/schlaf-30t.json']);
    expect(verlauf.app, 'schlaf');
    expect(verlauf.diagramme.map((VerlaufDiagramm d) => d.id), <String>[
      'schlaf',
      'unterbrechungen',
      'laengster',
      'gruende',
    ]);
  });
}

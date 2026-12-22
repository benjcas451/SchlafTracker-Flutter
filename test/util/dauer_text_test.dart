import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/util/dauer_text.dart';

void main() {
  test('Dauer in Stunden und Minuten', () {
    expect(dauerText(580), '9 Std 40 Min');
    expect(dauerText(125), '2 Std 5 Min');
    expect(dauerText(635), '10 Std 35 Min');
  });

  test('unter einer Stunde nur Minuten', () {
    expect(dauerText(45), '45 Min');
    expect(dauerText(1), '1 Min');
    expect(dauerText(0), '0 Min');
  });

  test('volle Stunden ohne Minuten', () {
    expect(dauerText(60), '1 Std');
    expect(dauerText(120), '2 Std');
    expect(dauerText(1440), '24 Std');
  });

  test('negative Werte zählen als null', () {
    expect(dauerText(-5), '0 Min');
  });

  test('„seit …“', () {
    expect(seitText(125), 'seit 2 Std 5 Min');
    expect(seitText(0), 'seit 0 Min');
  });

  test('Minuten zwischen zwei Zeitpunkten, abgerundet und nie negativ', () {
    final DateTime von = DateTime.utc(2026, 12, 1, 19, 5);
    expect(minutenZwischen(von, DateTime.utc(2026, 12, 1, 21, 10, 59)), 125);
    expect(minutenZwischen(von, DateTime.utc(2026, 12, 1, 19)), 0);
  });

  test('Zeile „Heute“', () {
    expect(
      heuteText(minuten: 580, tagMinuten: 125, schlaefchen: 2),
      'Heute 9 Std 40 Min · davon am Tag 2 Std 5 Min (2 Schläfchen)',
    );
    expect(
      heuteText(minuten: 0, tagMinuten: 0, schlaefchen: 0),
      'Heute 0 Min · davon am Tag 0 Min (0 Schläfchen)',
    );
  });
}

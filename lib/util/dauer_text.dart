/// Texte für Dauern, im Wortlaut der Webseite.
library;

/// `9 Std 40 Min`, `45 Min`, `2 Std`. Negative Werte zählen als 0.
String dauerText(int minuten) {
  final int m = minuten < 0 ? 0 : minuten;
  if (m < 60) return '$m Min';
  final int rest = m % 60;
  return '${m ~/ 60} Std${rest == 0 ? '' : ' $rest Min'}';
}

/// `seit 2 Std 5 Min`.
String seitText(int minuten) => 'seit ${dauerText(minuten)}';

/// Volle Minuten von [von] bis [bis], nie negativ.
int minutenZwischen(DateTime von, DateTime bis) {
  final int minuten = bis.difference(von).inMinutes;
  return minuten < 0 ? 0 : minuten;
}

/// Die Zeile „Heute“ der Startseite:
/// `Heute 9 Std 40 Min · davon am Tag 2 Std 5 Min (2 Schläfchen)`.
String heuteText({
  required int minuten,
  required int tagMinuten,
  required int schlaefchen,
}) =>
    'Heute ${dauerText(minuten)} · davon am Tag ${dauerText(tagMinuten)} '
    '($schlaefchen Schläfchen)';

import 'package:material_ui/material_ui.dart';

import '../theme/mh_theme.dart';
import 'mh_knoepfe.dart';

/// Rückfrage vor einer Aktion, die sich nicht zurücknehmen lässt. Liefert
/// `true`, wenn bestätigt wurde.
///
/// [loeschen] färbt die Bestätigung rot (Löschen, Ersetzen).
Future<bool> mhRueckfrage(
  BuildContext context, {
  required String titel,
  required String text,
  required String bestaetigen,
  String abbrechen = 'Abbrechen',
  bool loeschen = false,
}) async {
  final bool? antwort = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialog) => AlertDialog(
      scrollable: true,
      title: Text(titel),
      content: Text(text),
      actionsOverflowButtonSpacing: Mh.abstand1,
      actions: <Widget>[
        MhTextKnopf(
          abbrechen,
          onPressed: () => Navigator.of(dialog).pop(false),
        ),
        if (loeschen)
          MhLoeschenKnopf(
            bestaetigen,
            onPressed: () => Navigator.of(dialog).pop(true),
          )
        else
          MhTextKnopf(
            bestaetigen,
            onPressed: () => Navigator.of(dialog).pop(true),
          ),
      ],
    ),
  );
  return antwort ?? false;
}

/// Kurze Meldung unten („Toast“), ohne Ausrufezeichen. Längere Meldungen
/// bleiben länger stehen.
void mhToast(BuildContext context, String text) {
  final ScaffoldMessengerState? bote = ScaffoldMessenger.maybeOf(context);
  if (bote == null) return;
  bote
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        duration: Duration(seconds: text.length > 60 ? 8 : 4),
      ),
    );
}

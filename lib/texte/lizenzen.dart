import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Ablage der Lizenz der Schrift Figtree (SIL Open Font License).
const String schriftLizenzPfad = 'assets/fonts/OFL.txt';

/// Die Lizenz der mitgelieferten Schrift, für „Einstellungen → Lizenzen“.
/// `main()` meldet sie bei `LicenseRegistry` an.
Stream<LicenseEntry> schriftLizenz([AssetBundle? bundle]) async* {
  yield LicenseEntryWithLineBreaks(const <String>[
    'Figtree',
  ], await (bundle ?? rootBundle).loadString(schriftLizenzPfad));
}

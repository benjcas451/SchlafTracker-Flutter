import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

/// Die Uhr der Oberfläche. In der App die Uhr des Geräts; Tests stellen
/// dieselbe Uhr wie für `AppState` bereit (`Provider<AppUhr>`).
class AppUhr {
  const AppUhr([this._jetzt]);

  final DateTime Function()? _jetzt;

  /// Jetzt als Zeitpunkt in UTC.
  DateTime get jetzt => (_jetzt ?? DateTime.now)().toUtc();

  /// Die Uhr aus dem Kontext; ohne Angabe die des Geräts.
  static AppUhr von(BuildContext context) =>
      Provider.of<AppUhr?>(context, listen: false) ?? const AppUhr();
}

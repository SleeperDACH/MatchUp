import '../../core/logic/vereins_kuerzel.dart';

/// **Vereinsnamen überall gleich** (04.11.2026, auf Ansage: „im Tippspiel,
/// Live-Tab und den Vereinsprofilen die Vereinsnamen immer komplett groß und
/// kursiv — die Vereinsnamen müssen überall gleich sein").
///
/// Ein Wort je Verein (`vereinsKurzname`, „Gladbach", „Hamburg") in
/// Versalien, ExtraBold. **Seit dem 16.12.2026 gerade** (auf Ansage, Punkt 3
/// der Designliste: kursiv nur noch für Überschriften und die Wortmarke).
/// Vorlese-Namen behalten den vollen Namen.
String vereinsName(String voll) => vereinsKurzname(voll).toUpperCase();

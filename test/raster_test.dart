import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// **Abstände und Ecken bleiben im Raster** (11.12.2026).
///
/// Abstände in `EdgeInsets` und kleine `SizedBox`-Lücken (bis 40) sind
/// Vielfache von 4; darunter sind Feinabstände erlaubt. Radien kommen aus
/// der Eckenleiter (8 · 12 · 16), dazu Striche bis 4 und Pillen/Kreise ab 20.
void main() {
  final zahl = RegExp(r'(?<![\w.])(\d+(?:\.\d+)?)(?![\w.])');

  Iterable<(String, String)> dateien() sync* {
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is File && f.path.endsWith('.dart')) {
        yield (f.path, f.readAsStringSync());
      }
    }
  }

  test('Abstände liegen auf dem 4er-Raster', () {
    final fehler = <String>[];
    for (final (pfad, t) in dateien()) {
      for (final m in RegExp(
        r'EdgeInsets\.(?:all|symmetric|only|fromLTRB)\(([^()]*)\)',
      ).allMatches(t)) {
        for (final z in zahl.allMatches(m.group(1)!)) {
          final v = double.parse(z.group(1)!);
          if (v >= 4 && v % 4 != 0) fehler.add('$pfad: ${m.group(0)}');
        }
      }
      for (final m in RegExp(
        r'SizedBox\((?:width|height): (\d+(?:\.\d+)?)\)',
      ).allMatches(t)) {
        final v = double.parse(m.group(1)!);
        if (v >= 4 && v <= 40 && v % 4 != 0) {
          fehler.add('$pfad: ${m.group(0)}');
        }
      }
    }
    expect(fehler, isEmpty);
  });

  test('Ecken kommen aus der Leiter', () {
    final fehler = <String>[];
    for (final (pfad, t) in dateien()) {
      for (final m in RegExp(
        r'(?:BorderRadius|Radius)\.circular\((\d+(?:\.\d+)?)\)',
      ).allMatches(t)) {
        final v = double.parse(m.group(1)!);
        final ok = v <= 4 || v >= 20 || v == 8 || v == 12 || v == 16;
        if (!ok) fehler.add('$pfad: ${m.group(0)}');
      }
    }
    expect(fehler, isEmpty);
  });
}

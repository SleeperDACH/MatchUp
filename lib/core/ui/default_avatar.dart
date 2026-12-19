import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/typografie.dart';

/// **Standard-Profilbild** für Konten ohne eigenes Bild/Emoji.
///
/// Seit 19.12.2026 (auf Ansage: „sieht für die aktuelle App echt nicht cool
/// aus") **kein buntes Chevron-Gesicht mehr**, sondern die Sprache der App:
/// dunkle Fläche, die Nutzerfarbe als **Hauch aus der oberen Ecke** und als
/// feiner Ring, darin die **Initialen schräg in ExtraBold** wie die
/// Überschriften. Die Farbe kommt weiter deterministisch aus [seed], damit
/// ein Nutzer überall gleich aussieht; die Initialen aus [name] (ohne Namen
/// aus [seed]).
class DefaultAvatar extends StatelessWidget {
  const DefaultAvatar({
    super.key,
    required this.seed,
    this.name,
    this.size = 44,
    this.cornerRadius,
  });

  /// Stabiler Schlüssel je Nutzer (User-ID bevorzugt, sonst Anzeigename).
  final String seed;

  /// Anzeigename für die Initialen.
  final String? name;
  final double size;

  /// `null` → Kreis (Profile); ein Wert → abgerundetes Quadrat.
  final double? cornerRadius;

  @override
  Widget build(BuildContext context) {
    final farbe = defaultAvatarColor(seed);
    final form = cornerRadius == null
        ? const CircleBorder()
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(cornerRadius!),
          );
    final ring = math.max(1.0, size * 0.035);
    final kuerzel = avatarInitialen(name ?? seed);
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: form,
          gradient: RadialGradient(
            center: const Alignment(-0.7, -0.8),
            radius: 1.3,
            colors: [
              Color.alphaBlend(
                farbe.withValues(alpha: 0.42),
                const Color(0xFF161616),
              ),
              const Color(0xFF101010),
            ],
          ),
        ),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: cornerRadius == null
                ? CircleBorder(
                    side: BorderSide(
                      color: farbe.withValues(alpha: 0.55),
                      width: ring,
                    ),
                  )
                : RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(cornerRadius!),
                    side: BorderSide(
                      color: farbe.withValues(alpha: 0.55),
                      width: ring,
                    ),
                  ),
          ),
          child: Center(
            child: Padding(
              padding: EdgeInsets.only(right: size * 0.03),
              child: Text(
                kuerzel,
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: Schrift.familie,
                  // Anzeigegröße aus dem Platz, keine Leiterstufe.
                  fontSize: size * (kuerzel.length > 1 ? 0.38 : 0.46),
                  height: 1,
                  fontWeight: Schrift.ueberschriftGewicht,
                  fontStyle: Schrift.ueberschriftStil,
                  letterSpacing: -size * 0.01,
                  color: Color.lerp(farbe, Colors.white, 0.55),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Initialen: bei zwei Wörtern („Lennart Ruepke") je der erste Buchstabe,
/// sonst nur der erste („Schulle8" → S). Ziffern als zweites Zeichen ergaben
/// Kürzel wie „S0" für SFV03 — das liest sich nicht als Name.
String avatarInitialen(String roh) {
  final woerter = roh
      .trim()
      .split(RegExp(r'[\s._\-]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (woerter.isEmpty) return '?';
  String erstes(String w) => w.characters.first.toUpperCase();
  if (woerter.length >= 2) return erstes(woerter[0]) + erstes(woerter[1]);
  return erstes(woerter.first);
}

/// Farbpalette für das Standard-Avatar — kräftig, damit Hauch und Ring auf
/// der dunklen Fläche tragen.
const List<Color> kDefaultAvatarPalette = [
  Color(0xFF2E7DF6), // Blau
  Color(0xFF7C5CFF), // Violett
  Color(0xFFFF4FA3), // Pink
  Color(0xFFF51D1D), // Rot (Marke)
  Color(0xFFFF6A1A), // Orange
  Color(0xFF0FC5A6), // Türkis
  Color(0xFF22C55E), // Grün
  Color(0xFFF5A310), // Bernstein
  Color(0xFFFF3D77), // Rosé
  Color(0xFF12A9F0), // Himmel
  Color(0xFF9B2BFF), // Lila
  Color(0xFF4F46E5), // Indigo
];

/// Deterministische Farbwahl aus [seed] (FNV-1a-Hash über die Codepunkte),
/// damit dieselbe Person überall dieselbe Farbe bekommt.
Color defaultAvatarColor(String seed) {
  var h = 0x811c9dc5;
  for (final u in seed.codeUnits) {
    h ^= u;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return kDefaultAvatarPalette[h % kDefaultAvatarPalette.length];
}

import 'package:flutter/material.dart';

/// **Die schräge Kante** — links und rechts um [neigung] geneigt wie die
/// kursive Schrift der Überschriften, Ecken leicht gerundet.
///
/// Zuerst für die Chatblasen gebaut (12.12.2026, auf Ansage: „die Chatboxen
/// so kursiv designen"), danach auf Ansage für alle Spielerkarten: Kader,
/// Rasen-Schilder, MatchUp-Zeilen. Als `ShapeBorder` taugt sie für
/// `ShapeDecoration`, `Material(shape:)` und `ShapeBorderClipper`.
///
/// Als `OutlinedBorder` taugt sie auch für Knöpfe (`ButtonStyle.shape`).
///
/// [strich] malt die Positionsfarbe **entlang** der schrägen Außenkante
/// ([strichLinks] = links, sonst rechts) — der gerade `PositionsStrich`
/// stünde an einer schrägen Kante quer.
class SchraegeKante extends OutlinedBorder {
  const SchraegeKante({
    this.neigung = 8,
    this.radius = 4,
    super.side,
    this.strich,
    this.strichLinks = true,
  });

  final double neigung;
  final double radius;
  final Color? strich;
  final bool strichLinks;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  List<Offset> _ecken(Rect rect) {
    final n = neigung.clamp(0.0, rect.width / 3).toDouble();
    return [
      Offset(rect.left + n, rect.top),
      Offset(rect.right, rect.top),
      Offset(rect.right - n, rect.bottom),
      Offset(rect.left, rect.bottom),
    ];
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final punkte = _ecken(rect);
    final pfad = Path();
    for (var i = 0; i < 4; i++) {
      final vor = punkte[(i + 3) % 4];
      final ecke = punkte[i];
      final nach = punkte[(i + 1) % 4];
      Offset hin(Offset von, Offset zu) {
        final d = zu - von;
        final l = d.distance;
        if (l == 0) return von;
        final r = radius.clamp(0.0, l / 2).toDouble();
        return von + d * (r / l);
      }

      final a = hin(ecke, vor);
      final b = hin(ecke, nach);
      if (i == 0) {
        pfad.moveTo(a.dx, a.dy);
      } else {
        pfad.lineTo(a.dx, a.dy);
      }
      pfad.quadraticBezierTo(ecke.dx, ecke.dy, b.dx, b.dy);
    }
    return pfad..close();
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final umriss = getOuterPath(rect);
    final farbe = strich;
    if (farbe != null) {
      // Entlang der Kante, oben und unten je 10 Punkte frei wie beim
      // geraden Strich; doppelt so breit gemalt und auf die Form geschnitten,
      // damit innen genau 3 Punkte stehen.
      final p = _ecken(rect);
      final oben = strichLinks ? p[0] : p[1];
      final unten = strichLinks ? p[3] : p[2];
      final d = unten - oben;
      final frei = (10 / d.distance).clamp(0.0, 0.4).toDouble();
      canvas
        ..save()
        ..clipPath(umriss)
        ..drawLine(
          oben + d * frei,
          oben + d * (1 - frei),
          Paint()
            ..color = farbe
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round,
        )
        ..restore();
    }
    if (side.style != BorderStyle.none && side.width > 0) {
      canvas.drawPath(
        umriss,
        Paint()
          ..color = side.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = side.width,
      );
    }
  }

  @override
  SchraegeKante copyWith({BorderSide? side}) => SchraegeKante(
    neigung: neigung,
    radius: radius,
    side: side ?? this.side,
    strich: strich,
    strichLinks: strichLinks,
  );

  @override
  ShapeBorder scale(double t) => SchraegeKante(
    neigung: neigung * t,
    radius: radius * t,
    side: side.scale(t),
    strich: strich,
    strichLinks: strichLinks,
  );

  @override
  bool operator ==(Object other) =>
      other is SchraegeKante &&
      other.neigung == neigung &&
      other.radius == radius &&
      other.side == side &&
      other.strich == strich &&
      other.strichLinks == strichLinks;

  @override
  int get hashCode => Object.hash(neigung, radius, side, strich, strichLinks);
}

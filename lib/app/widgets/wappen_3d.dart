import 'dart:math' as math;

import 'package:flutter/material.dart';

/// **Ein Wappen als Körper statt als Aufkleber** (11.12.2026, auf Ansage:
/// „oben in der Karte mit dem MatchUp die Vereinswappen in so einer 3D
/// Ansicht erscheinen lassen").
///
/// Vier Dinge machen aus dem flachen Bild ein Objekt im Raum:
///
/// - **Perspektive und Neigung** zur Mitte hin ([zurMitte]: das Heimwappen
///   dreht sich nach rechts, das Gastwappen nach links — beide schauen auf
///   die Anstoßzeit zwischen ihnen).
/// - **Dicke:** Hinter dem Wappen liegen einige abgedunkelte Kopien, je einen
///   Bruchteil versetzt. Durch die Neigung sieht man sie als Kante, wie bei
///   einer Münze.
/// - **Ein Schatten auf dem Boden** — eine weiche Ellipse darunter, die mit
///   dem Wiegen mitwandert.
/// - **Ein Glanz**, der über die Oberfläche läuft, beschnitten auf die Form
///   des Wappens selbst (`ShaderMask` mit `srcATop`, also nur, wo das Bild
///   deckt — ein Wappen ist kein Rechteck).
///
/// Dazu wiegt es langsam hin und her. Wer im System „Bewegung reduzieren"
/// gewählt hat, bekommt das Wappen still in seiner Neigung.
class Wappen3D extends StatefulWidget {
  const Wappen3D({
    super.key,
    required this.child,
    required this.size,
    this.zurMitte = 1,
    this.tiefe = 6,
    this.neigung = 0.42,
    this.bodenschatten = true,
  });

  /// Das flache Wappen (z. B. `TeamBadge`), genau [size] groß.
  final Widget child;
  final double size;

  /// `1`: steht links und dreht sich nach rechts, `-1`: umgekehrt.
  final double zurMitte;

  /// Wie viele Schichten die Kante bilden.
  final int tiefe;

  /// Grundneigung zur Mitte (Bogenmaß).
  final double neigung;

  /// Ellipse auf dem Boden — aus, wenn ein [WappenPodest] den Schatten wirft.
  final bool bodenschatten;

  @override
  State<Wappen3D> createState() => _Wappen3DState();
}

class _Wappen3DState extends State<Wappen3D>
    with SingleTickerProviderStateMixin {
  late final AnimationController _takt = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still == _still && (_takt.isAnimating || still)) return;
    _still = still;
    if (_still) {
      _takt.stop();
      _takt.value = 0;
    } else {
      _takt.repeat();
    }
  }

  @override
  void dispose() {
    _takt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return AnimatedBuilder(
      animation: _takt,
      child: widget.child,
      builder: (context, flach) {
        // Grundneigung zur Mitte, darauf ein ruhiges Wiegen. Die beiden
        // Wappen laufen gegenläufig (Vorzeichen aus [zurMitte]).
        final t = _takt.value * 2 * math.pi;
        final wiegen = math.sin(t) * 0.10;
        final y = widget.zurMitte * (widget.neigung + wiegen);
        final x = -0.10 + math.cos(t) * 0.04;

        final raum = Matrix4.identity()
          ..setEntry(3, 2, 0.0016)
          ..rotateX(x)
          ..rotateY(y);

        // Die Kante liegt auf der Seite, die von der Mitte wegzeigt.
        final kante = -widget.zurMitte * s * 0.012;
        final glanzX = -1.6 + (_takt.value * 3.2);

        return SizedBox(
          width: s,
          height: s * 1.18,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              // Schatten auf dem Boden.
              if (widget.bodenschatten)
                Positioned(
                  bottom: 0,
                  left: s * 0.14 + wiegen * s * 0.25 * widget.zurMitte,
                  width: s * 0.72,
                  height: s * 0.14,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.all(
                        Radius.elliptical(s * 0.36, s * 0.07),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.65),
                          blurRadius: s * 0.12,
                          spreadRadius: s * 0.01,
                        ),
                      ],
                    ),
                  ),
                ),
              Transform(
                alignment: Alignment.center,
                transform: raum,
                child: SizedBox(
                  width: s,
                  height: s,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (var i = widget.tiefe; i >= 1; i--)
                        Positioned.fill(
                          child: Transform.translate(
                            offset: Offset(kante * i, s * 0.004 * i),
                            child: ColorFiltered(
                              colorFilter: ColorFilter.mode(
                                Color.lerp(
                                  const Color(0xFF2A2A2A),
                                  const Color(0xFF0A0A0A),
                                  i / widget.tiefe,
                                )!,
                                BlendMode.srcATop,
                              ),
                              child: flach,
                            ),
                          ),
                        ),
                      Positioned.fill(
                        child: ShaderMask(
                          blendMode: BlendMode.srcATop,
                          shaderCallback: (rect) => LinearGradient(
                            begin: Alignment(glanzX - 0.6, -1),
                            end: Alignment(glanzX + 0.6, 1),
                            colors: [
                              Colors.white.withValues(alpha: 0),
                              Colors.white.withValues(alpha: 0.38),
                              Colors.white.withValues(alpha: 0),
                            ],
                            stops: const [0.35, 0.5, 0.65],
                          ).createShader(rect),
                          child: flach,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// **Ein Wappen, das über einem beleuchteten Podest schwebt** (11.12.2026, auf
/// Ansage: „dass die Wappen quasi auf so einem Podest stehen, das von unten
/// beleuchtet wird, und dann so schweben").
///
/// Von unten nach oben: ein Lichthof unter dem Sockel (die Lampe sitzt
/// darunter), der Sockel als kurzer Zylinder mit leuchtender Oberseite in der
/// Vereinsfarbe, ein Lichtkegel, der von dort nach oben steigt, der Schatten
/// des Wappens auf der Oberseite — kleiner und blasser, je höher es schwebt —
/// und darüber das Wappen selbst als [Wappen3D], das langsam auf und ab geht.
class WappenPodest extends StatefulWidget {
  const WappenPodest({
    super.key,
    required this.wappen,
    this.farbe,
    this.zurMitte = 1,
    this.groesse = 64,
  });

  /// Das flache Wappen, [groesse] groß.
  final Widget wappen;

  /// Farbe des Lichts; ohne Vereinsfarbe ein neutrales Weiß.
  final Color? farbe;
  final double zurMitte;
  final double groesse;

  /// Gesamtmaße für das Layout drumherum.
  static double breiteFuer(double groesse) => groesse * 1.45;
  static double hoeheFuer(double groesse) => groesse + 16 + 40;

  @override
  State<WappenPodest> createState() => _WappenPodestState();
}

class _WappenPodestState extends State<WappenPodest>
    with SingleTickerProviderStateMixin {
  late final AnimationController _takt = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3400),
  );
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still == _still && (_takt.isAnimating || still)) return;
    _still = still;
    if (_still) {
      _takt.stop();
      _takt.value = 0.5;
    } else {
      // Heim und Gast versetzt, sonst hüpfen beide im Gleichschritt.
      _takt.value = widget.zurMitte > 0 ? 0 : 0.5;
      _takt.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _takt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.groesse;
    final licht = widget.farbe ?? const Color(0xFFE8ECF2);
    final breite = WappenPodest.breiteFuer(g);
    final hoehe = WappenPodest.hoeheFuer(g);
    const sockelHoehe = 40.0;
    final sockelBreite = breite * 0.78;
    return SizedBox(
      width: breite,
      height: hoehe,
      child: AnimatedBuilder(
        animation: _takt,
        builder: (context, _) {
          // 0 = unten, 1 = oben; weich an den Umkehrpunkten.
          final hub = Curves.easeInOut.transform(_takt.value);
          final schweben = 4 + hub * 9;
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              // Lichtkegel von der Oberseite nach oben.
              Positioned(
                bottom: sockelHoehe - 14,
                width: breite,
                height: hoehe - sockelHoehe + 6,
                child: CustomPaint(
                  painter: _Lichtkegel(
                    farbe: licht,
                    unten: sockelBreite * 0.86,
                    staerke: 0.42 + hub * 0.10,
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                width: sockelBreite,
                height: sockelHoehe,
                child: CustomPaint(painter: _Sockel(farbe: licht)),
              ),
              // Schatten des Wappens auf der Oberseite.
              Positioned(
                bottom: sockelHoehe - 16,
                width: sockelBreite * (0.62 - hub * 0.16),
                height: 9,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.all(
                      Radius.elliptical(40, 5),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.55 - hub * 0.2),
                        blurRadius: 6 + hub * 4,
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                bottom: sockelHoehe - 10 - g * 0.18 + schweben,
                child: Wappen3D(
                  size: g,
                  zurMitte: widget.zurMitte,
                  neigung: 0.24,
                  tiefe: 5,
                  bodenschatten: false,
                  child: widget.wappen,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Ein kurzer Zylinder: dunkler Körper, leuchtende Oberseite, unten ein
/// Lichthof — die Lampe sitzt unter dem Sockel.
class _Sockel extends CustomPainter {
  _Sockel({required this.farbe});

  final Color farbe;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    const eh = 14.0; // Höhe der Ellipsen
    final koerper = size.height - eh;
    final oben = Rect.fromLTWH(0, 0, w, eh);
    final unten = Rect.fromLTWH(0, koerper, w, eh);

    // Lichthof unter dem Sockel.
    canvas.drawOval(
      unten.inflate(10).translate(0, 4),
      Paint()
        ..color = farbe.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );

    // Körper: Seiten dunkel, Mitte etwas heller; unten vom Licht gestreift.
    final mantel = Path()
      ..moveTo(0, eh / 2)
      ..lineTo(0, koerper + eh / 2)
      ..arcTo(unten, math.pi, -math.pi, false)
      ..lineTo(w, eh / 2)
      ..arcTo(oben, 0, math.pi, false)
      ..close();
    canvas.drawPath(
      mantel,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF0C0C0C), Color(0xFF2B2B2B), Color(0xFF0C0C0C)],
          stops: [0, 0.5, 1],
        ).createShader(Rect.fromLTWH(0, 0, w, size.height)),
    );
    canvas.drawPath(
      mantel,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [farbe.withValues(alpha: 0.38), farbe.withValues(alpha: 0)],
          stops: const [0, 0.7],
        ).createShader(Rect.fromLTWH(0, 0, w, size.height)),
    );
    // Lichtkante unten.
    canvas.drawArc(
      unten,
      0,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = farbe.withValues(alpha: 0.9)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );

    // Oberseite: leuchtende Scheibe mit hellem Rand.
    canvas.drawOval(
      oben,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.lerp(farbe, Colors.white, 0.55)!.withValues(alpha: 0.95),
            farbe.withValues(alpha: 0.55),
            const Color(0xFF151515),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(oben),
    );
    canvas.drawOval(
      oben,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(_Sockel alt) => alt.farbe != farbe;
}

/// Weicher Lichtkegel, unten so breit wie die Oberseite, nach oben breiter
/// und blasser.
class _Lichtkegel extends CustomPainter {
  _Lichtkegel({
    required this.farbe,
    required this.unten,
    required this.staerke,
  });

  final Color farbe;
  final double unten;
  final double staerke;

  @override
  void paint(Canvas canvas, Size size) {
    final m = size.width / 2;
    final kegel = Path()
      ..moveTo(m - unten / 2, size.height)
      ..lineTo(m + unten / 2, size.height)
      ..lineTo(size.width, 0)
      ..lineTo(0, 0)
      ..close();
    canvas.drawPath(
      kegel,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            farbe.withValues(alpha: staerke),
            farbe.withValues(alpha: 0),
          ],
          // Schon bei 60 % verklungen: über der Karte liegt reines Schwarz,
          // dort zeichnete sich sonst die Oberkante als Linie ab.
          stops: const [0, 0.6],
        ).createShader(Offset.zero & size)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
  }

  @override
  bool shouldRepaint(_Lichtkegel alt) =>
      alt.farbe != farbe || alt.staerke != staerke || alt.unten != unten;
}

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
  });

  /// Das flache Wappen (z. B. `TeamBadge`), genau [size] groß.
  final Widget child;
  final double size;

  /// `1`: steht links und dreht sich nach rechts, `-1`: umgekehrt.
  final double zurMitte;

  /// Wie viele Schichten die Kante bilden.
  final int tiefe;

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
        final y = widget.zurMitte * (0.42 + wiegen);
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

import '../../../app/farben.dart';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/util/club_logos.dart';
import '../models/fantasy_models.dart';

/// Positionsfarben: TW blau, ABW gelb, MF grün, ST rot.
///
/// [farben] ist die Fassung des aktuellen Themes (`context.farben`). Ohne
/// Angabe die dunkle — richtig für das **Spielfeld**, das in beiden Modi ein
/// dunkler Rasen bleibt. Auf einer hellen Fläche muss die helle Fassung
/// übergeben werden, sonst steht dort Gelb auf Weiß.
Color positionColor(
  PlayerPosition pos, [
  MatchUpFarben farben = MatchUpFarben.dunkel,
]) => switch (pos) {
  PlayerPosition.gk => farben.blau,
  PlayerPosition.def => farben.gold,
  PlayerPosition.mid => farben.gruen,
  PlayerPosition.fwd => farben.rot,
};

/// Vereinslogo als flächenfüllender Hintergrund (BoxFit.cover). Ohne Logo
/// bleibt der Bereich leer (der darunterliegende Karten-Hintergrund zeigt sich).
/// [blurSigma] > 0 zeichnet das Logo weich — so wirken auch niedrig aufgelöste
/// oder quadratisch beschnittene Wappen als sauberer Farb-Backdrop.
class ClubLogoBackground extends StatelessWidget {
  const ClubLogoBackground({
    super.key,
    required this.club,
    this.iconUrl,
    this.blurSigma = 0,
  });

  final String club;
  final String? iconUrl;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    final url = clubLogoUrl(club, iconUrl);
    if (url == null) return const SizedBox.expand();
    // Key an die URL binden: Wird derselbe Slot mit einem anderen Verein neu
    // belegt (z. B. Aufstellung bearbeiten), erzwingt der geänderte Key ein
    // frisches Element — sonst behält der Web-<img>-Fallback das alte Logo.
    final Widget logo = url.toLowerCase().endsWith('.svg')
        ? SvgPicture.network(
            url,
            key: ValueKey(url),
            fit: BoxFit.cover,
            placeholderBuilder: (_) => const SizedBox.expand(),
          )
        : Image.network(
            url,
            key: ValueKey(url),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.high,
            // Web: Cross-Origin-Logos (ohne CORS) per HTML-<img> laden.
            webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
            errorBuilder: (_, _, _) => const SizedBox.expand(),
          );
    if (blurSigma <= 0) return logo;
    // Etwas über die Kante skalieren, damit der Weichzeichner keine
    // durchscheinenden Ränder erzeugt; der Rest wird von der Karte geclippt.
    return ClipRect(
      child: ImageFiltered(
        imageFilter: ui.ImageFilter.blur(
          sigmaX: blurSigma,
          sigmaY: blurSigma,
          tileMode: TileMode.clamp,
        ),
        child: Transform.scale(scale: 1.2, child: logo),
      ),
    );
  }
}

/// Kleine, farbige Positions-Pille (TW/ABW/MF/ST).
class PositionPill extends StatelessWidget {
  const PositionPill({super.key, required this.pos});

  final PlayerPosition pos;

  @override
  Widget build(BuildContext context) {
    // **Ein Punkt in der Positionsfarbe, das Kürzel in Grau** (Design-Ideen
    // Punkt 3, 15.10.2026). Die Pille war eine volle Farbfläche — in einer
    // Liste mit zwanzig Spielern zwanzig bunte Klötze, die nichts anderes
    // sagten als die Spalte daneben.
    final color = positionColor(pos, context.farben);
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          pos.short,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 9,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
          ),
        ),
      ],
    );
  }
}

/// Vereinslogo eines Spielers anhand des (kanonischen OpenLigaDB-)Vereinsnamens.
/// [iconUrl] ist die vom Feed gelieferte Team-Icon-URL (aus der Tabelle
/// aufgelöst, siehe `clubIconsProvider`); ohne Treffer greifen die Overrides
/// aus [clubLogoUrl], sonst die Vereinsinitialen.
/// **Das Wappen ist hier kein Link.** Es hat sich früher selbst auf die
/// Vereinsseite verlinkt — und schluckte damit den Tipp, der eigentlich dem
/// Spieler galt: Wer im Kader auf den Namen tippte, bekam das Spielerprofil,
/// wer zwei Millimeter daneben aufs Wappen traf, die Vereinsseite. Zwei Ziele
/// in einer Zeile, ohne dass man sieht, wo die Grenze verläuft.
///
/// Innerhalb der Fantasy-Liga gilt deshalb: **Ein Tipp auf einen Spieler
/// öffnet sein Profil**, Wappen eingeschlossen. Das Wappen ist Bild, nicht
/// Schaltfläche; die umgebende Zeile entscheidet, was passiert. (Alle
/// Verwendungen dieses Widgets liegen in `features/fantasy/ui/` — außerhalb
/// führt weiterhin `ClubLink` auf die Vereinsseite, etwa im Live-Tab.)
class ClubBadge extends StatelessWidget {
  const ClubBadge({
    super.key,
    required this.club,
    this.iconUrl,
    this.size = 28,
  });

  final String club;
  final String? iconUrl;
  final double size;

  @override
  Widget build(BuildContext context) => _badge(context);

  Widget _badge(BuildContext context) {
    final url = clubLogoUrl(club, iconUrl);
    if (url != null) {
      final logo = url.toLowerCase().endsWith('.svg')
          ? SvgPicture.network(
              url,
              key: ValueKey(url),
              fit: BoxFit.contain,
              placeholderBuilder: (_) => _initials(context),
            )
          : Image.network(
              url,
              key: ValueKey(url),
              fit: BoxFit.contain,
              // Web: Cross-Origin-Logos (ohne CORS) per HTML-<img> laden.
              webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
              errorBuilder: (_, _, _) => _initials(context),
            );
      return SizedBox(
        width: size,
        height: size,
        child: Padding(padding: EdgeInsets.all(size * 0.06), child: logo),
      );
    }
    return _initials(context);
  }

  Widget _initials(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scheme.primary.withValues(alpha: 0.15),
      ),
      child: Text(
        _abbrev(club),
        style: TextStyle(
          fontSize: size * 0.3,
          color: scheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  /// Kürzel aus dem Vereinsnamen: aus zwei Wörtern die Anfangsbuchstaben
  /// (z. B. „Borussia Dortmund" → „BD"), sonst die ersten Buchstaben.
  static String _abbrev(String club) {
    final words = club
        .replaceAll(RegExp(r'[0-9.]'), '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.length >= 2) {
      return (words[0][0] + words[1][0]).toUpperCase();
    }
    if (words.isNotEmpty) {
      final w = words.first;
      return w.substring(0, w.length < 3 ? w.length : 3).toUpperCase();
    }
    return '?';
  }
}

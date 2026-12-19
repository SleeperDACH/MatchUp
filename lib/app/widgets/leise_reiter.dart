import 'package:flutter/material.dart';

import '../theme.dart';
import '../typografie.dart';

/// Reiterleiste als **leise Textumschaltung**.
///
/// Gegenstück zur `SegmentedTabBar`, die ihr aktives Segment in eine grüne
/// Fläche legt. Grün heißt in dieser App „hier läuft etwas" — ein Reiter läuft
/// nicht, und als ganze Zeile Signalfarbe war er auf mehreren Schirmen das
/// lauteste Element. Wo die Reiter nur gliedern (Favoriten, Fantasy-Liga),
/// steht deshalb diese Fassung; wo eine echte Auswahl getroffen wird, bleibt
/// die gefüllte Pille sinnvoll.
///
/// **Die Leiste nimmt die volle Breite ein**, jeder Reiter denselben Anteil.
/// Vorher standen die Wörter links zusammengedrängt in einer waagerecht
/// scrollbaren Zeile, und rechts blieb Leere — die Leiste sah aus wie ein
/// angefangener Satz. Damit ist auch das Scrollen weg: Passt ein Wort nicht,
/// schrumpft es (`FittedBox`), wie überall sonst in dieser App.
///
/// **Die Marke unter dem aktiven Wort** ist kurz und gerundet, kein Rahmen über
/// die volle Wortbreite, und sie wächst hinein statt umzuspringen. Darunter
/// liegen Luft und eine Haarlinie über die volle Breite — dieselbe Trennung wie
/// bei den Kapitelmarken. Ohne die klebte der Strich im `AppBar.bottom` an der
/// ersten Karte darunter und sah aus, als gehöre er zu ihr.
///
/// Braucht einen [DefaultTabController] darüber — wie eine `TabBar` auch.
class LeiseReiter extends StatelessWidget implements PreferredSizeWidget {
  const LeiseReiter({
    super.key,
    required this.titel,
    this.horizontal = 14,
    this.mitLinie = true,
    this.zeichen = const {},
    this.symbole = const {},
    this.versalien = false,
    this.kompakt = false,
  });

  final List<String> titel;

  /// Kleinere Versalien (`Schrift.label`) — für vier lange Wörter in einer
  /// Reihe, die sonst aneinanderkleben (Spiel-Detail, 19.12.2026).
  final bool kompakt;

  /// Wörter in **Großbuchstaben**, leicht gesperrt — die Schreibweise der
  /// Kapitelmarken. Die Liga-Leiste trägt sie seit dem 14.10.2026 statt
  /// Symbolen über den Wörtern (auf Ansage). Die Vorlesehilfe bekommt
  /// weiterhin das Wort aus [titel]; Versalien liest VoiceOver sonst gern
  /// Buchstabe für Buchstabe.
  final bool versalien;

  /// Seitlicher Abstand; im `AppBar.bottom` sitzt die Leiste weiter außen als
  /// mitten in einem Schirm.
  final double horizontal;

  /// Haarlinie am unteren Rand — trennt die Leiste vom Inhalt darunter.
  final bool mitLinie;

  /// Reiter, die statt des Wortes ein **Zeichen** tragen: Index → Bauplan.
  ///
  /// Der Bauplan bekommt gesagt, ob sein Reiter aktiv ist und welche Farbe der
  /// Text an dieser Stelle hätte — so kann ein Logo im Ruhezustand mitgedämpft
  /// werden, ohne dass die Leiste die Marke kennen muss.
  ///
  /// **Der Text aus [titel] bleibt trotzdem stehen** — als Beschriftung für die
  /// Vorlesehilfe. Ein Logo ohne Namen ist für VoiceOver eine stumme
  /// Schaltfläche.
  final Map<int, Widget Function(bool aktiv, Color farbe)> zeichen;

  /// Symbol **über** dem Wort, je Reiter: Index → Zeichen.
  ///
  /// **Entweder alle oder keiner** — das erzwingt die Zusicherung im
  /// Konstruktor. Ein einzelner Reiter, der aus der Reihe tanzt, war der
  /// Anlass: Die Liga-Leiste trug an zweiter Stelle das Markenlogo statt eines
  /// Wortes und brach damit den Fluss der übrigen drei.
  ///
  /// Der Bauplan bekommt gesagt, ob sein Reiter aktiv ist und welche Farbe an
  /// dieser Stelle gilt — so kann ein Logo im Ruhezustand mitgedämpft werden.
  final Map<int, Widget Function(bool aktiv, Color farbe)> symbole;

  /// Breite der Marke unter dem aktiven Reiter.
  static const _markeBreite = 20.0;

  static const _hoehe = 52.0;

  /// Mit Symbolen wird die Leiste höher — Zeichen, Luft, Wort.
  static const _hoeheMitSymbol = 74.0;

  @override
  Size get preferredSize =>
      Size.fromHeight(symbole.isEmpty ? _hoehe : _hoeheMitSymbol);

  @override
  Widget build(BuildContext context) {
    assert(
      symbole.isEmpty || symbole.length == titel.length,
      'Eine Leiste trägt Symbole entweder überall oder nirgends — gemischt '
      'bricht sie den Rhythmus, und genau das war die Kritik am Logo-Reiter.',
    );
    final scheme = Theme.of(context).colorScheme;
    final controller = DefaultTabController.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => SizedBox(
        height: preferredSize.height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontal),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < titel.length; i++)
                      Expanded(
                        child: _Reiter(
                          text: titel[i],
                          zeichen: zeichen[i],
                          symbol: symbole[i],
                          versalien: versalien,
                          kompakt: kompakt,
                          aktiv: controller.index == i,
                          onTap: () => controller.animateTo(i),
                          scheme: scheme,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            // Luft zwischen Marke und Inhalt — ohne sie klebte der Strich an
            // der ersten Karte darunter.
            const SizedBox(height: 8),
            if (mitLinie)
              Container(height: 1, color: Theme.of(context).dividerColor),
          ],
        ),
      ),
    );
  }
}

class _Reiter extends StatelessWidget {
  const _Reiter({
    required this.text,
    required this.aktiv,
    required this.onTap,
    required this.scheme,
    this.zeichen,
    this.symbol,
    this.versalien = false,
    this.kompakt = false,
  });

  final String text;
  final bool versalien;
  final bool kompakt;
  final bool aktiv;
  final VoidCallback onTap;
  final ColorScheme scheme;
  final Widget Function(bool aktiv, Color farbe)? zeichen;
  final Widget Function(bool aktiv, Color farbe)? symbol;

  @override
  Widget build(BuildContext context) {
    final farbe = aktiv
        ? scheme.onSurface
        : MatchUpColors.gedaempft(
            Theme.of(context).brightness == Brightness.dark,
          );
    return Semantics(
      button: true,
      selected: aktiv,
      label: text,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Das Symbol steht **über** dem Wort, nicht an seiner Stelle.
            if (symbol != null) ...[
              SizedBox(height: 20, child: Center(child: symbol!(aktiv, farbe))),
              const SizedBox(height: 3),
            ],
            SizedBox(
              // Feste Zeilenhöhe, damit ein Zeichen die Marke nicht gegen die
              // Wörter der Nachbarreiter verschiebt.
              height: 22,
              child: Center(
                child: zeichen != null
                    ? zeichen!(aktiv, farbe)
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 160),
                          curve: Curves.easeOut,
                          // **Aus dem Theme abgeleitet, nicht neu gebaut.**
                          // `AnimatedDefaultTextStyle` *ersetzt* den Stil, es
                          // ergänzt ihn nicht — ein blankes `TextStyle`
                          // verliert damit die `fontFamily`, und die Reiter
                          // fielen stumm auf Roboto zurück statt der
                          // App-Schrift zu benutzen. Dieselbe Falle wie bei
                          // `ListTileThemeData` in den Fantasy-Einstellungen.
                          style:
                              (Theme.of(context).textTheme.titleSmall ??
                                      const TextStyle())
                                  .copyWith(
                                    // Versalien laufen breiter; eine Stufe kleiner
                                    // und gesperrt, wie bei den Kapitelmarken.
                                    fontSize: kompakt
                                        ? Schrift.label
                                        : Schrift.text,
                                    letterSpacing: versalien ? 0.8 : null,
                                    // Das Gewicht trägt die Auskunft mit; die Marke
                                    // allein wäre bei vier Reitern zu wenig.
                                    // **Versalien kursiv wie die Überschriften**
                                    // (31.10.2026, auf Ansage). Kursiv liegt nur als
                                    // ExtraBold-Schnitt bei; ruhende Reiter trennt
                                    // dann allein die gedämpfte Farbe.
                                    fontWeight: versalien
                                        ? Schrift.ueberschriftGewicht
                                        : (aktiv
                                              ? FontWeight.w800
                                              : FontWeight.w600),
                                    fontStyle: versalien
                                        ? Schrift.ueberschriftStil
                                        : null,
                                    color: farbe,
                                  ),
                          child: Text(
                            versalien ? text.toUpperCase() : text,
                            maxLines: 1,
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              height: 3,
              width: aktiv ? LeiseReiter._markeBreite : 0,
              decoration: BoxDecoration(
                color: scheme.onSurface,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

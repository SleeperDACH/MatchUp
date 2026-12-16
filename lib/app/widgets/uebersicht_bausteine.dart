import 'package:flutter/material.dart';

import '../../core/ui/app_avatar.dart';
import '../farben.dart';
import '../theme.dart';
import '../typografie.dart';
import 'karte.dart';

/// **Bausteine der Liga-Übersichten** (05.12.2026, auf Ansage: die
/// Fantasy-Übersicht „etwas an die Übersicht beim Tippspiel anpassen").
///
/// Entstanden mit dem Redesign „A + B" der Tippspiel-Übersicht (27.11.2026)
/// und hierher gezogen, damit Tippspiel und Fantasy **dieselben** Formen
/// benutzen: jeder Bereich eine eigene Form — Anzeigetafel, Balken, Podest,
/// Kacheln —, statt dass alles als gleiche Zeile untereinander steht.

/// Eine Zahl der Anzeigetafel.
class TafelWert {
  const TafelWert({
    required this.titel,
    required this.wert,
    this.zusatz,
    this.farbe,
  });

  final String titel;
  final String wert;

  /// Kleiner Nachsatz, z. B. „/5" hinter dem Platz.
  final String? zusatz;
  final Color? farbe;
}

/// **Die Anzeigetafel**: der eigene Stand wie auf einer Stadiontafel, bis zu
/// drei große Zahlen nebeneinander; darunter optional eine Zeile mit dem
/// einen Auftrag (offene Tipps, das laufende Duell).
class AnzeigeTafel extends StatelessWidget {
  const AnzeigeTafel({
    super.key,
    required this.werte,
    this.unten,
    this.kasten = true,
  });

  final List<TafelWert> werte;
  final Widget? unten;

  /// `false`: die Zahlen stehen ohne Fläche auf dem Grund, nur die
  /// Haarlinien trennen sie (Fantasy-Übersicht seit 11.12.2026).
  final bool kasten;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final linie = kasten
        ? scheme.outlineVariant
        : scheme.onSurface.withValues(alpha: 0.12);
    return Container(
      clipBehavior: kasten ? Clip.antiAlias : Clip.none,
      decoration: kasten ? kartenDeko(context, radius: 20) : null,
      child: Column(
        children: [
          if (werte.isNotEmpty)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: !kasten
                    ? null
                    : LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                          Colors.transparent,
                        ],
                      ),
              ),
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    for (final (i, w) in werte.indexed) ...[
                      if (i > 0 && kasten)
                        VerticalDivider(width: 1, thickness: 1, color: linie),
                      Expanded(child: TafelZahl(wert: w)),
                    ],
                  ],
                ),
              ),
            ),
          if (werte.isNotEmpty && unten != null)
            Divider(height: 1, thickness: 1, color: linie),
          ?unten,
        ],
      ),
    );
  }
}

class TafelZahl extends StatelessWidget {
  const TafelZahl({super.key, required this.wert});

  final TafelWert wert;

  @override
  Widget build(BuildContext context) {
    final grau = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 12),
      child: Column(
        children: [
          Text(
            wert.titel,
            style: TextStyle(
              fontSize: Schrift.label,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
              color: grau,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                text: wert.wert,
                children: [
                  if (wert.zusatz != null)
                    TextSpan(
                      text: wert.zusatz,
                      style: TextStyle(
                        fontSize: Schrift.titel,
                        fontWeight: FontWeight.w700,
                        color: grau,
                      ),
                    ),
                ],
              ),
              style: TextStyle(
                fontSize: Schrift.anzeige,
                fontWeight: FontWeight.w900,
                height: 1.1,
                color: wert.farbe,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Eine Zeile der Spieltagsbalken.
class BalkenEintrag {
  const BalkenEintrag({
    required this.name,
    required this.wert,
    required this.text,
    this.ich = false,
    this.fuehrend = false,
  });

  final String name;

  /// Länge des Balkens im Verhältnis zum höchsten Wert.
  final double wert;

  /// Die Zahl rechts daneben, fertig formatiert.
  final String text;
  final bool ich;

  /// Gold: der Führende des Spieltags (nur, wenn er etwas hat).
  final bool fuehrend;
}

/// **Der Spieltag als Balken** (27.11.2026): je Teilnehmer ein Balken, gold
/// der Führende, grün ich, sonst gedämpft.
class SpieltagBalken extends StatelessWidget {
  const SpieltagBalken({super.key, required this.eintraege});

  final List<BalkenEintrag> eintraege;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final farben = context.farben;
    final hoechst = eintraege.fold<double>(
      0,
      (m, e) => e.wert > m ? e.wert : m,
    );
    return Column(
      children: [
        for (final e in eintraege)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 104,
                  child: Text(
                    e.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Schrift.text,
                      fontWeight: e.ich ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    height: 14,
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: FractionallySizedBox(
                      widthFactor: hoechst <= 0
                          ? 0
                          : (e.wert / hoechst).clamp(0.0, 1.0),
                      child: Container(
                        decoration: BoxDecoration(
                          color: e.ich
                              ? farben.gruen
                              : (e.fuehrend
                                    ? farben.gold
                                    : scheme.onSurface.withValues(alpha: 0.28)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    e.text,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: Schrift.text,
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Ein Platz auf dem Podest (oder die eigene Zeile darunter).
class PodestPlatz {
  const PodestPlatz({
    required this.rang,
    required this.name,
    required this.wertText,
    required this.seed,
    this.ich = false,
    this.avatarUrl,
    this.avatarEmoji,
    this.avatarColor,
  });

  final int rang;
  final String name;

  /// Unter der Platzzahl, z. B. „12 Pkt." oder „4-1".
  final String wertText;
  final String seed;
  final bool ich;
  final String? avatarUrl;
  final String? avatarEmoji;
  final String? avatarColor;
}

/// **Die Tabelle als Podest** (27.11.2026): die ersten drei mit Bild auf
/// Stufen (2 · 1 · 3), Gold, Silber, Bronze. Steht man selbst nicht darauf,
/// folgt darunter die eigene Zeile ([ich]). Die ganze Fläche führt in die
/// Tabelle.
class Podest extends StatelessWidget {
  const Podest({super.key, required this.oben, this.ich, required this.onTap});

  /// Die ersten drei, beste zuerst.
  final List<PodestPlatz> oben;

  /// Die eigene Zeile, falls man nicht unter den ersten drei steht.
  final PodestPlatz? ich;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ich = this.ich;
    // Reihenfolge auf dem Podest: 2 · 1 · 3.
    final stufen = <(PodestPlatz, int)>[
      if (oben.length > 1) (oben[1], 1),
      if (oben.isNotEmpty) (oben[0], 0),
      if (oben.length > 2) (oben[2], 2),
    ];
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (p, i) in stufen)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: _Stufe(platz: p, stufe: i),
                    ),
                  ),
              ],
            ),
            if (ich != null)
              Container(
                margin: const EdgeInsets.only(top: 8),
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: kartenDeko(context, radius: 12),
                child: Row(
                  children: [
                    SizedBox(
                      width: 30,
                      child: Text(
                        '${ich.rang}.',
                        style: const TextStyle(
                          fontSize: Schrift.text,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        ich.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: Schrift.text,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      ich.wertText,
                      style: TextStyle(
                        fontSize: Schrift.text,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            SizedBox(
              height: 40,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Ganze Tabelle',
                    style: TextStyle(
                      fontSize: Schrift.text,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stufe extends StatelessWidget {
  const _Stufe({required this.platz, required this.stufe});

  final PodestPlatz platz;

  /// 0 = höchste Stufe (Platz 1), 1 und 2 darunter.
  final int stufe;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final farben = context.farben;
    final medaille = switch (platz.rang) {
      1 => farben.gold,
      2 => farben.silber,
      3 => farben.bronze,
      _ => scheme.onSurfaceVariant,
    };
    final bild = const [52.0, 44.0, 40.0][stufe];
    final hoehe = const [96.0, 74.0, 58.0][stufe];
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: platz.ich ? farben.gruen : medaille,
              width: 2,
            ),
          ),
          child: AppAvatar(
            imageUrl: platz.avatarUrl,
            emoji: platz.avatarEmoji,
            colorHex: platz.avatarColor,
            fallbackText: platz.name,
            seed: platz.seed,
            size: bild,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          platz.ich ? 'Du' : platz.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: Schrift.text,
            fontWeight: platz.ich ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          height: hoehe,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(12),
              bottom: Radius.circular(4),
            ),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                medaille.withValues(alpha: stufe == 0 ? 0.28 : 0.16),
                Theme.of(context).cardColor,
              ],
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${platz.rang}',
                style: TextStyle(
                  fontSize: Schrift.gross,
                  fontWeight: FontWeight.w900,
                  color: medaille,
                ),
              ),
              Text(
                platz.wertText,
                style: TextStyle(
                  fontSize: Schrift.label,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Ein Weg der Liga als Kachel.
class WegKachel {
  const WegKachel({
    required this.label,
    required this.icon,
    required this.onTap,
    this.farbe,
    this.neu = false,
    this.zahl = 0,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final Color? farbe;

  /// Roter Punkt oben rechts (z. B. ungelesener Chat).
  final bool neu;

  /// Roter Zähler oben rechts; über 0 ersetzt er den Punkt.
  final int zahl;
}

/// **Die Wege der Liga als Kacheln** (27.11.2026): drei je Reihe, Symbol
/// oben, Wort unten — statt einer weiteren Zeilenliste.
class WegKacheln extends StatelessWidget {
  const WegKacheln({super.key, required this.kacheln});

  final List<WegKachel> kacheln;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const proReihe = 3;
    final reihen = <List<WegKachel?>>[];
    for (var i = 0; i < kacheln.length; i += proReihe) {
      final r = <WegKachel?>[...kacheln.skip(i).take(proReihe)];
      while (r.length < proReihe) {
        r.add(null);
      }
      reihen.add(r);
    }
    return Column(
      children: [
        for (final (ri, r) in reihen.indexed)
          Padding(
            padding: EdgeInsets.only(top: ri == 0 ? 0 : 8),
            child: Row(
              children: [
                for (final (i, k) in r.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: k == null
                        ? const SizedBox()
                        : AspectRatio(
                            aspectRatio: 1.15,
                            child: Material(
                              color: Colors.transparent,
                              child: Ink(
                                decoration: kartenDeko(context),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: k.onTap,
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              k.icon,
                                              size: 26,
                                              color:
                                                  k.farbe ??
                                                  scheme.onSurfaceVariant,
                                            ),
                                            const Spacer(),
                                            if (k.zahl > 0)
                                              Container(
                                                constraints:
                                                    const BoxConstraints(
                                                      minWidth: 20,
                                                    ),
                                                height: 20,
                                                alignment: Alignment.center,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: context.farben.rot,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  '${k.zahl}',
                                                  style: const TextStyle(
                                                    fontSize: Schrift.label,
                                                    fontWeight: FontWeight.w800,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              )
                                            else if (k.neu)
                                              Container(
                                                width: 8,
                                                height: 8,
                                                decoration: BoxDecoration(
                                                  color: context.farben.rot,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                          ],
                                        ),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            k.label,
                                            style: const TextStyle(
                                              fontSize: Schrift.text,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Ein Eintrag der [AktionsLeiste].
class Aktion {
  const Aktion({
    required this.label,
    required this.icon,
    required this.onTap,
    this.farbe,
    this.zahl = 0,
    this.neu = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  /// Farbe des Symbolkreises; ohne Farbe neutral.
  final Color? farbe;

  /// Roter Zähler am Kreis; über 0 ersetzt er den Punkt.
  final int zahl;
  final bool neu;
}

/// **Wege als Leiste** (05.12.2026, auf Ansage: „cleaner und moderner"):
/// eine Fläche in der Form der Anzeigetafel, die Einträge nebeneinander,
/// getrennt durch Haarlinien — je ein getönter Symbolkreis und ein Wort
/// darunter. Ersetzt die einzelnen quadratischen Kacheln.
class AktionsLeiste extends StatelessWidget {
  const AktionsLeiste({super.key, required this.aktionen, this.kasten = true});

  final List<Aktion> aktionen;

  /// `false`: ohne Fläche, nur die Haarlinien zwischen den Feldern.
  final bool kasten;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Bis vier in einer Reihe; darüber gleichmäßig auf zwei Reihen verteilt
    // (5 → 3 + 2, 6 → 3 + 3, 7 → 4 + 3).
    final n = aktionen.length;
    // Ohne Kasten (Richtung C): alles in einer Reihe, ohne Linien.
    final erste = !kasten || n <= 4 ? n : (n + 1) ~/ 2;
    final reihen = [
      aktionen.take(erste).toList(),
      if (n > erste) aktionen.skip(erste).toList(),
    ];
    final linie = kasten
        ? scheme.outlineVariant
        : scheme.onSurface.withValues(alpha: 0.12);
    return Container(
      clipBehavior: kasten ? Clip.antiAlias : Clip.none,
      decoration: kasten ? kartenDeko(context, radius: 20) : null,
      child: Column(
        children: [
          for (final (ri, reihe) in reihen.indexed) ...[
            if (ri > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 14,
                endIndent: 14,
                color: linie,
              ),
            IntrinsicHeight(
              child: Row(
                children: [
                  for (final (i, a) in reihe.indexed) ...[
                    if (i > 0 && kasten)
                      VerticalDivider(
                        width: 1,
                        thickness: 1,
                        indent: 14,
                        endIndent: 14,
                        color: linie,
                      ),
                    Expanded(
                      child: _AktionsFeld(aktion: a, klein: !kasten),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AktionsFeld extends StatelessWidget {
  const _AktionsFeld({required this.aktion, this.klein = false});

  final Aktion aktion;

  /// Eine Reihe ohne Kasten: Symbol 24 statt 30, weniger Luft.
  final bool klein;

  @override
  Widget build(BuildContext context) {
    final farben = context.farben;
    final ton = aktion.farbe ?? farben.vorne;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: aktion.onTap,
        child: Padding(
          padding: klein
              ? const EdgeInsets.fromLTRB(2, 8, 2, 8)
              : const EdgeInsets.fromLTRB(4, 16, 4, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  // **Ohne farbigen Kreis** (05.12.2026, auf Ansage): das
                  // Symbol allein, kräftig in Vordergrundfarbe.
                  SizedBox(
                    width: 40,
                    height: klein ? 28 : 34,
                    child: Icon(aktion.icon, size: klein ? 24 : 30, color: ton),
                  ),
                  if (aktion.zahl > 0)
                    Positioned(
                      right: -8,
                      top: -6,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 18),
                        height: 18,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: farben.rot,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Theme.of(context).cardColor,
                            width: 2,
                          ),
                        ),
                        child: Text(
                          '${aktion.zahl}',
                          style: const TextStyle(
                            fontSize: Schrift.mikro,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    )
                  else if (aktion.neu)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: farben.rot,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Theme.of(context).cardColor,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  aktion.label.toUpperCase(),
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: Schrift.label,
                    fontWeight: Schrift.ueberschriftGewicht,
                    fontStyle: Schrift.ueberschriftStil,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Bausteine der Übersichten „Richtung C" (Fantasy und Tippspiel).

/// Große Überschrift eines Bereichs der Übersicht (Richtung C).
class BereichsTitel extends StatelessWidget {
  const BereichsTitel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 32, 16, 12),
    child: Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: Schrift.gross,
          fontWeight: Schrift.ueberschriftGewicht,
          fontStyle: Schrift.ueberschriftStil,
        ),
      ),
    ),
  );
}

/// Zeile zwischen Haarlinien: Titel, Zusatz, Pfeil — führt in die Tabelle
/// oder klappt den Spieltag auf.
class WegZeile extends StatelessWidget {
  const WegZeile({
    super.key,
    required this.titel,
    required this.zusatz,
    required this.onTap,
    this.offen,
  });

  final String titel;
  final String zusatz;
  final VoidCallback onTap;

  /// `null`: führt woandershin (Pfeil nach rechts); sonst klappt auf.
  final bool? offen;

  @override
  Widget build(BuildContext context) {
    final linie = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.12);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: linie)),
            ),
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Text(
                  titel,
                  style: const TextStyle(
                    fontSize: Schrift.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    zusatz,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: Schrift.text,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                AnimatedRotation(
                  turns: offen == true ? 0.25 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.chevron_right, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kleine, gedämpfte Versal-Marke ohne Linie (Richtung C).
class LeiseMarke extends StatelessWidget {
  const LeiseMarke(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: Schrift.label,
        fontWeight: Schrift.ueberschriftGewicht,
        fontStyle: Schrift.ueberschriftStil,
        letterSpacing: 1,
        color: MatchUpColors.gedaempft(!context.istHell),
      ),
    ),
  );
}

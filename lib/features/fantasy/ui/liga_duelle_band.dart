import '../../../app/farben.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/typografie.dart';
import '../../../app/widgets/karte.dart';
import '../../../app/widgets/punktzahl.dart';
import '../../../core/logic/round_robin.dart';
import '../../../core/models/models.dart';
import '../../../core/ui/app_avatar.dart';
import '../../auth/providers.dart';
import '../logic/fantasy_scoring_engine.dart';
import '../logic/h2h_grundlage.dart';
import '../logic/saisonverlauf.dart';
import '../models/fantasy_models.dart';
import '../providers.dart';
import 'fantasy_league_screen.dart' show LigaReiter;
import 'matchup_hero.dart';
import 'matchup_lineups.dart';
import 'matchups_screen.dart'
    show matchupKarussellSeiteProvider, matchupSprungProvider;

/// **Alle Duelle des Spieltags auf einen Blick** — oben im Tabellen-Reiter,
/// nach dem Vorbild Sleeper (auf Ansage, 16.10.2026).
///
/// Eine waagerecht wischbare Reihe kompakter Karten, die eigene vorn:
/// je Seite Bild, Name, Platz · Bilanz · Serie, groß der Stand (vor dem
/// Anpfiff die Prognose, gedämpft) und die Siegchance. Ein Tipp springt in den
/// MatchUp-Reiter, auf genau diese Paarung.
///
/// **Dieselben Zahlen wie im MatchUp-Tab**, nicht eine zweite Rechnung:
/// Paarungen aus `roundPairings` über `h2hGrundlage.ids`, Stände aus
/// `effectiveTotalsForRound`, Prognose und Chance aus `duellPrognose`,
/// Bilanz aus `bannerBilanz`, die Reihenfolge (eigene zuerst) wie im
/// Karussell — sonst führte der Tipp auf ein anderes Duell.
class LigaDuelleBand extends ConsumerWidget {
  const LigaDuelleBand({super.key, required this.league});

  final FantasyLeague league;

  static const kartenBreite = 252.0;
  static const kartenHoehe = 150.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final duelle = _ligaDuelle(ref, league);
    final karten = <Widget>[
      for (final d in duelle)
        _DuellKarte(
          heim: d.heim,
          gast: d.gast,
          started: d.started,
          beendet: d.beendet,
          live: d.live,
          onTap: () {
            // Auf genau diese Paarung im MatchUp-Reiter: Seite merken, Sprung
            // auslösen (setzt den Spieltag zurück auf den aktuellen), Reiter
            // wechseln.
            ref.read(matchupKarussellSeiteProvider(league.id).notifier).state =
                d.index;
            ref.read(matchupSprungProvider(league.id).notifier).state++;
            DefaultTabController.maybeOf(
              context,
            )?.animateTo(LigaReiter.matchup);
          },
        ),
    ];
    if (karten.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: kartenHoehe,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: karten.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => karten[i],
      ),
    );
  }
}

/// Ein Duell des Spieltags, fertig gerechnet — für das Band und für die
/// eigene Zeile auf dem Startbildschirm ([MeinDuellZeile]).
typedef _Duell = ({
  int index,
  _DuellSeite heim,
  _DuellSeite gast,
  bool started,
  bool beendet,
  bool live,
});

/// **Die Rechnung des Bandes, an einer Stelle.** Eigene Paarung zuerst, bei
/// ihr stehe ich als Heim. Leer, solange etwas fehlt.
List<_Duell> _ligaDuelle(WidgetRef ref, FantasyLeague league) {
  final managers = ref.watch(fantasyManagersProvider(league.id)).valueOrNull;
  final pool = ref.watch(playerPoolProvider).valueOrNull;
  final round = ref.watch(fantasyCurrentRoundProvider).valueOrNull;
  if (managers == null || pool == null || round == null) return const [];
  if (managers.length < 2) return const [];
  final roster =
      ref.watch(leagueRosterProvider(league.id)).valueOrNull ??
      const <RosterEntry>[];
  final lineups =
      ref.watch(leagueLineupsProvider(league.id)).valueOrNull ??
      const <FantasyLineup>[];
  final weekStats =
      ref.watch(roundStatsProvider(round)).valueOrNull ?? const {};
  final seasonStats = ref.watch(seasonStatsProvider).valueOrNull ?? const {};
  final allFx =
      ref.watch(fantasySeasonFixturesProvider).valueOrNull ?? const <Fixture>[];
  final myId = ref.watch(currentUserProvider)?.id;
  final abgepfiffen = ref.watch(abgepfiffeneRundenProvider);
  final ausfaelle = ref.watch(absencesProvider).valueOrNull ?? const {};
  final wochenStreuung = ref.watch(fantasyWochenStreuungProvider(league.id));

  final playerById = {for (final p in pool) p.id: p};
  final byId = {for (final m in managers) m.userId: m};
  final grundlage = h2hGrundlage(
    league: league,
    managers: managers,
    roster: roster,
    lineups: lineups,
    playerById: playerById,
    seasonStats: seasonStats,
    abgepfiffen: abgepfiffen,
  );
  final fertig = gewerteteRunden(abgepfiffen, seasonStats.keys);
  final saisonGewertet = {
    for (final e in seasonStats.entries)
      if (fertig.contains(e.key)) e.key: e.value,
  };
  final totals = effectiveTotalsForRound(
    stats: weekStats,
    round: round,
    managers: managers,
    roster: roster,
    playerById: playerById,
    lineups: lineups,
    scoring: league.scoring,
    rosterConfig: league.roster,
  );

  final roundFx = [
    for (final f in allFx)
      if (f.round == round) f,
  ];
  final jetzt = DateTime.now();
  final live = roundIsLive(roundFx, jetzt);
  final started =
      live ||
      (roundFx.isNotEmpty &&
          roundFx.every((f) => f.status == FixtureStatus.finished));
  final beendet = started && !live;

  final pairings = roundPairings(grundlage.ids, round);
  final mine = myId == null
      ? null
      : pairings.where((m) => m.home == myId || m.away == myId).firstOrNull;
  final ordered = <Matchup>[
    ?mine,
    for (final m in pairings)
      if (mine == null || !identical(m, mine)) m,
  ];

  MatchupSideData seite(String id) => computeSideData(
    league: league,
    round: round,
    managerId: id,
    byId: playerById,
    roster: roster,
    lineups: lineups,
    stats: weekStats,
  );

  final duelle = <_Duell>[];
  for (final (i, p) in ordered.indexed) {
    if (p.isBye) continue;
    // Wie im Karussell: Bei der eigenen Paarung stehe ich oben.
    final (hId, aId) = p.away == myId ? (p.away!, p.home) : (p.home, p.away!);
    final prognose = duellPrognose(
      round: round,
      heim: seite(hId),
      gast: seite(aId),
      spiele: allFx,
      saisonGewertet: saisonGewertet,
      regeln: league.scoring,
      ausfaelle: ausfaelle,
      wochenStreuung: wochenStreuung,
      jetzt: jetzt,
    );
    final chance = prognose.siegchanceHeim;
    final entschieden = prognose.heimFertig && prognose.gastFertig;
    _DuellSeite daten(String id, double? erwartet, double? c, double gegner) =>
        _DuellSeite(
          manager: byId[id],
          bilanz: bannerBilanz(grundlage, id),
          punkte: totals[id] ?? 0,
          gegnerPunkte: gegner,
          erwartet: erwartet,
          chance: c,
          ich: id == myId,
          remisGrenze: league.remisGrenze ?? 0,
        );
    duelle.add((
      index: i,
      heim: daten(hId, prognose.heimErwartet, chance, totals[aId] ?? 0),
      gast: daten(
        aId,
        prognose.gastErwartet,
        chance == null ? null : 1 - chance,
        totals[hId] ?? 0,
      ),
      // Sind alle 22 durch, ist dieses Duell entschieden — auch wenn der
      // Spieltag noch läuft (siehe `elfDurch`).
      started: started,
      beendet: beendet || (started && entschieden),
      live: live && !entschieden,
    ));
  }
  return duelle;
}

class _DuellSeite {
  const _DuellSeite({
    required this.manager,
    required this.bilanz,
    required this.punkte,
    required this.gegnerPunkte,
    required this.erwartet,
    required this.chance,
    required this.ich,
    required this.remisGrenze,
  });

  final num remisGrenze;
  final FantasyManager? manager;
  final BannerBilanz bilanz;
  final double punkte;
  final double gegnerPunkte;
  final double? erwartet;
  final double? chance;
  final bool ich;
}

class _DuellKarte extends StatelessWidget {
  const _DuellKarte({
    required this.heim,
    required this.gast,
    required this.started,
    required this.beendet,
    required this.live,
    required this.onTap,
  });

  final _DuellSeite heim;
  final _DuellSeite gast;
  final bool started;
  final bool beendet;
  final bool live;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final meins = heim.ich || gast.ich;
    return SizedBox(
      width: LigaDuelleBand.kartenBreite,
      child: Karte(
        // Der Hauch gehört der Karte, in der du vorkommst — dieselbe Regel
        // wie bei den Duellen im Tippspiel und im Rückblick.
        hauch: meins ? scheme.primary : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _Zeile(seite: heim, started: started, beendet: beendet, live: live),
            Row(
              children: [
                Expanded(
                  child: Divider(
                    height: 1,
                    color: scheme.onSurface.withValues(alpha: 0.08),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    live ? 'LIVE' : 'VS',
                    style: TextStyle(
                      fontSize: Schrift.label,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                      color: live
                          ? context.farben.rot
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: Divider(
                    height: 1,
                    color: scheme.onSurface.withValues(alpha: 0.08),
                  ),
                ),
              ],
            ),
            _Zeile(seite: gast, started: started, beendet: beendet, live: live),
          ],
        ),
      ),
    );
  }
}

/// Eine Seite der Karte: Bild, Name, Bilanz — rechts Stand und Chance.
class _Zeile extends StatelessWidget {
  const _Zeile({
    required this.seite,
    required this.started,
    required this.beendet,
    required this.live,
  });

  final _DuellSeite seite;
  final bool started;
  final bool beendet;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final m = seite.manager;
    final ausgang = duellErgebnis(
      seite.punkte,
      seite.gegnerPunkte,
      remisGrenze: seite.remisGrenze,
    );
    final verloren = beendet && ausgang < 0;

    // Groß: der Stand, vor dem Anpfiff die Prognose gedämpft, sonst ein
    // Strich — dieselbe Regel wie im MatchUp-Kasten.
    final double? gross = started ? seite.punkte : seite.erwartet;
    final grossFarbe = !started
        ? scheme.onSurface.withValues(alpha: 0.55)
        : verloren
        ? scheme.onSurface.withValues(alpha: 0.6)
        : scheme.onSurface;

    // Klein darunter: Ausgang, Chance oder nichts.
    final String? klein;
    final Color kleinFarbe;
    if (beendet) {
      final sieg = ausgang > 0;
      klein = sieg ? 'SIEG' : (verloren ? 'NIEDERLAGE' : 'REMIS');
      kleinFarbe = sieg
          ? context.farben.gruen
          : (verloren ? context.farben.rot : context.farben.neutral);
    } else if (seite.chance != null) {
      final prozent = (seite.chance! * 100).round().clamp(0, 100);
      klein = '$prozent % SIEG';
      kleinFarbe = chanceFarben(prozent.clamp(1, 99), context.farben).$1;
    } else {
      klein = null;
      kleinFarbe = scheme.onSurfaceVariant;
    }

    final serie = seite.bilanz.serie;
    final (pfeil, buchstabe, serieFarbe) = switch (serie?.ausgang) {
      DuellAusgang.sieg => ('▲', 'S', context.farben.gruen),
      DuellAusgang.niederlage => ('▼', 'N', context.farben.rot),
      _ => ('■', 'U', context.farben.neutral),
    };

    return Row(
      children: [
        AppAvatar(
          imageUrl: m?.avatarUrl,
          emoji: m?.avatarEmoji,
          colorHex: m?.avatarColor,
          fallbackText: m?.display,
          size: 32,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  m?.display ?? '?',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: Schrift.text,
                    fontWeight: seite.ich ? FontWeight.w800 : FontWeight.w700,
                  ),
                ),
              ),
              if (seite.bilanz.zeile != null)
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: seite.bilanz.zeile),
                      if (serie != null) ...[
                        const TextSpan(text: ' · '),
                        TextSpan(
                          text: '$pfeil${serie.anzahl}$buchstabe',
                          style: TextStyle(
                            color: serieFarbe,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Schrift.label,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (gross == null)
              Text(
                '–',
                style: TextStyle(
                  fontSize: Schrift.titel,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              Punktzahl(
                gross,
                stil: TextStyle(
                  fontSize: Schrift.titel,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                  color: grossFarbe,
                ),
              ),
            if (klein != null)
              Text(
                klein,
                style: TextStyle(
                  fontSize: Schrift.label,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  color: kleinFarbe,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// **Das eigene Duell als Zeile für den Startbildschirm** — nach dem Vorbild
/// Sleeper (11.12.2026, auf Ansage): oben ich und der Gegner mit Bilanz,
/// darunter je Seite Bild, Stand und Prognose, in der Mitte meine Siegchance
/// mit Balken. Dieselben Zahlen wie im Band und im MatchUp-Reiter
/// ([_ligaDuelle]). Ohne eigenes Duell (vor dem Draft, spielfrei) leer.
class MeinDuellZeile extends ConsumerWidget {
  const MeinDuellZeile({super.key, required this.league});

  final FantasyLeague league;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = _ligaDuelle(ref, league).firstOrNull;
    if (d == null || !d.heim.ich) return const SizedBox.shrink();
    final ich = d.heim;
    final gegner = d.gast;
    final ausgang = duellErgebnis(
      ich.punkte,
      gegner.punkte,
      remisGrenze: ich.remisGrenze,
    );

    final klein = TextStyle(
      fontSize: Schrift.label,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final gross = const TextStyle(
      fontSize: Schrift.titel,
      fontWeight: FontWeight.w800,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    Widget name(_DuellSeite s, {required bool rechts}) {
      final bilanz = s.bilanz.zeile;
      return Text.rich(
        TextSpan(
          children: [
            if (rechts && bilanz != null)
              TextSpan(text: '($bilanz) ', style: klein),
            TextSpan(
              text: s.manager?.display ?? '?',
              style: const TextStyle(
                fontSize: Schrift.text,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (!rechts && bilanz != null)
              TextSpan(text: ' ($bilanz)', style: klein),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: rechts ? TextAlign.right : TextAlign.left,
      );
    }

    Widget bild(_DuellSeite s) => AppAvatar(
      imageUrl: s.manager?.avatarUrl,
      emoji: s.manager?.avatarEmoji,
      colorHex: s.manager?.avatarColor,
      fallbackText: s.manager?.display,
      size: 26,
    );

    // Groß der Stand ab Anpfiff, vorher ein Strich; klein die Prognose,
    // solange das Duell nicht entschieden ist.
    String stand(_DuellSeite s) => d.started ? formatPoints(s.punkte) : '–';
    String? prognose(_DuellSeite s) =>
        d.beendet || s.erwartet == null ? null : formatPoints(s.erwartet!);

    // Mitte: Ausgang nach dem Abpfiff, sonst meine Chance mit Balken.
    final Widget mitte;
    if (d.beendet) {
      final (wort, farbe) = ausgang > 0
          ? ('SIEG', context.farben.gruen)
          : ausgang < 0
          ? ('NIEDERLAGE', context.farben.rot)
          : ('REMIS', context.farben.neutral);
      mitte = Text(
        wort,
        style: TextStyle(
          fontSize: Schrift.label,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: farbe,
        ),
      );
    } else if (ich.chance != null) {
      final prozent = (ich.chance! * 100).round().clamp(0, 100);
      final farbe = chanceFarben(prozent.clamp(1, 99), context.farben).$1;
      mitte = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$prozent%',
            style: TextStyle(
              fontSize: Schrift.label,
              fontWeight: FontWeight.w800,
              color: farbe,
            ),
          ),
          const SizedBox(width: Abstand.s),
          SizedBox(
            width: 56,
            height: 5,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: prozent / 100,
                color: farbe,
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.15),
              ),
            ),
          ),
        ],
      );
    } else {
      mitte = const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: name(ich, rechts: false)),
            const SizedBox(width: Abstand.s),
            Expanded(child: name(gegner, rechts: true)),
          ],
        ),
        const SizedBox(height: Abstand.halb),
        Row(
          children: [
            bild(ich),
            const SizedBox(width: Abstand.s),
            Text(stand(ich), style: gross),
            if (prognose(ich) case final p?) ...[
              const SizedBox(width: Abstand.halb + 2),
              Text(p, style: klein),
            ],
            Expanded(child: Center(child: mitte)),
            if (prognose(gegner) case final p?) ...[
              Text(p, style: klein),
              const SizedBox(width: Abstand.halb + 2),
            ],
            Text(stand(gegner), style: gross),
            const SizedBox(width: Abstand.s),
            bild(gegner),
          ],
        ),
      ],
    );
  }
}

/// **Das Duell in einer Zeile** (Fantasy-Übersicht, Richtung C,
/// 11.12.2026): „Du 68,4 · LIVE · 54 % · 61,2 Gegner" — Stände groß, mein
/// Stand grün, in der Mitte Zustand und meine Chance bzw. der Ausgang.
/// Dieselbe Rechnung wie `MeinDuellZeile` (`_ligaDuelle`).
class KompaktDuell extends ConsumerWidget {
  const KompaktDuell({super.key, required this.league});

  final FantasyLeague league;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = _ligaDuelle(ref, league).firstOrNull;
    if (d == null || !d.heim.ich) return const SizedBox.shrink();
    final ich = d.heim;
    final gegner = d.gast;
    final farben = context.farben;

    const zahl = TextStyle(
      fontSize: Schrift.gross,
      fontWeight: FontWeight.w900,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    const name = TextStyle(fontSize: Schrift.text, fontWeight: FontWeight.w800);
    String stand(_DuellSeite s) => d.started ? formatPoints(s.punkte) : '–';

    final String mitte;
    Color? mitteFarbe;
    if (d.beendet) {
      final a = duellErgebnis(
        ich.punkte,
        gegner.punkte,
        remisGrenze: ich.remisGrenze,
      );
      (mitte, mitteFarbe) = a > 0
          ? ('SIEG', farben.gruen)
          : a < 0
          ? ('NIEDERLAGE', farben.rot)
          : ('REMIS', null);
    } else {
      final c = ich.chance == null ? null : '${(ich.chance! * 100).round()} %';
      mitte = [if (d.live) 'LIVE', ?c].join(' · ');
      mitteFarbe = d.live ? farben.rot : null;
    }

    return Row(
      children: [
        const Text('Du', style: name),
        const SizedBox(width: 8),
        Text(
          stand(ich),
          style: zahl.copyWith(
            color: d.started && ich.punkte > 0 ? farben.gruen : null,
          ),
        ),
        Expanded(
          child: Text(
            mitte,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: Schrift.label,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: mitteFarbe,
            ),
          ),
        ),
        Text(stand(gegner), style: zahl),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 96),
          child: Text(
            gegner.manager?.display ?? '?',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: name,
          ),
        ),
      ],
    );
  }
}

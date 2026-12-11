import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/farben.dart';
import '../../../app/home_tip_status.dart' show kurzeFrist;
import '../../../app/typografie.dart';
import '../../../app/widgets/kapitelmarke.dart';
import '../../../app/widgets/skelett.dart';
import '../../../app/widgets/uebersicht_bausteine.dart';
import '../../../core/models/models.dart';
import '../../auth/providers.dart';
import '../logic/tip_weeks.dart';
import '../logic/tipp_uebersicht.dart';
import '../models/tip_round.dart';
import '../providers.dart';
import 'bonus_tips_screen.dart';
import 'bonus_tips_table_screen.dart';
import 'league_hub_screen.dart';

/// Positionen der Reiter einer Tipprunde — eine Stelle, damit ein
/// Umsortieren nicht still einen Sprung ins falsche Ziel schickt (wie
/// `LigaReiter` bei Fantasy).
abstract final class TippReiter {
  static const uebersicht = 0;
  static const tippen = 1;
  static const tabelle = 2;
  static const duelle = 3;
}

/// **Die Übersicht einer Tipprunde** (09.11.2026, „Richtung B" aus dem
/// Redesign, auf Ansage: „Ich mag B").
///
/// Vorher öffnete die Runde auf der Tabelle, die Tippabgabe lag einen Reiter
/// daneben, und Bonustipps, Regeln und Einladen steckten über drei Orte
/// verteilt (Tabelle, Liga-Reiter, Zahnrad). Jetzt der Aufbau der
/// Fantasy-Übersicht: oben der eine Auftrag (offene Tipps, gold), darunter der
/// eigene Stand als drei Zahlen ohne Kasten, eine Kurztabelle und die Wege der
/// Liga als Zeilen.
class TippUebersichtTab extends ConsumerWidget {
  const TippUebersichtTab({super.key, required this.round});

  final TipRound round;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Globales Tippspiel: nur der Ausschnitt vom Server (0169), nicht alle
    // Tipps aller Mitspieler.
    final ausschnittAsync = round.istGlobal
        ? ref.watch(globalerAusschnittProvider((roundId: round.id, vor: null)))
        : null;
    final ausschnitt = ausschnittAsync?.valueOrNull;
    final membersAsync = round.istGlobal
        ? ausschnittAsync!.whenData((a) => a.members)
        : ref.watch(roundMembersProvider(round.id));
    final tipsAsync = round.istGlobal
        ? ausschnittAsync!.whenData((a) => a.tips)
        : ref.watch(allRoundTipsProvider(round.id));
    final seasonAsyncs = [
      for (final id in round.competitions)
        ref.watch(leagueSeasonFixturesProvider(id)),
    ];
    final members = membersAsync.valueOrNull;
    final tips = tipsAsync.valueOrNull;
    if (members == null ||
        tips == null ||
        seasonAsyncs.any((a) => a.valueOrNull == null)) {
      final fehler =
          membersAsync.error ??
          tipsAsync.error ??
          seasonAsyncs.map((a) => a.error).nonNulls.firstOrNull;
      if (fehler != null) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Übersicht konnte nicht geladen werden.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () {
                    ref.invalidate(roundMembersProvider(round.id));
                    ref.invalidate(allRoundTipsProvider(round.id));
                    ref.invalidate(globalerAusschnittProvider);
                  },
                  child: const Text('Erneut laden'),
                ),
              ],
            ),
          ),
        );
      }
      return const Skelett();
    }

    final alleSpiele = [
      for (final a in seasonAsyncs) ...(a.valueOrNull ?? const <Fixture>[]),
    ];
    // Globales Tippspiel: Spieltag vom Server (0171). Fehlt er (lädt oder
    // Fehler), bleibt der Abschnitt weg wie bisher.
    final stWoche = round.istGlobal
        ? aktuelleSpieltagWoche(buildWeeks(alleSpiele), DateTime.now())
        : null;
    final spieltagServer = stWoche == null
        ? null
        : ref
              .watch(
                globalerSpieltagProvider((
                  roundId: round.id,
                  stand: spieltagStand(stWoche.fixtures),
                )),
              )
              .valueOrNull;

    final daten = TippUebersicht.berechnen(
      members: members,
      tips: tips,
      seasonFixtures: alleSpiele,
      rules: round.scoring,
      myId: ref.watch(currentUserProvider)?.id,
      jetzt: DateTime.now(),
      frozenOdds: ref.watch(frozenOddsProvider).valueOrNull ?? const {},
      raenge: ausschnitt == null
          ? null
          : {for (final z in ausschnitt.zeilen) z.userId: z.platz},
      mitgliederGesamt: ausschnitt?.mitglieder,
      spieltagServer: spieltagServer?.zeilen,
      spieltagMitglieder: spieltagServer?.members ?? const [],
    );

    void go(Widget screen) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    void reiter(int i) => DefaultTabController.of(context).animateTo(i);

    final linked = round.isFantasyLinked || round.istGlobal;
    final chatNeu = !linked && ref.watch(unreadChatProvider(round.id));

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(roundMembersProvider(round.id));
        ref.invalidate(allRoundTipsProvider(round.id));
        ref.invalidate(globalerAusschnittProvider);
        ref.invalidate(globalerSpieltagProvider);
        for (final id in round.competitions) {
          ref.invalidate(leagueSeasonFixturesProvider(id));
        }
      },
      child: ListView(
        padding: const EdgeInsets.only(top: 14, bottom: 24),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (daten.rang != null || daten.anstehend > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: _Anzeigetafel(
                daten: daten,
                onTippen: () => reiter(TippReiter.tippen),
              ),
            ),
          if (daten.spieltag.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Kapitelmarke(
                spieltagTitel(daten.spieltagWoche!),
                info: const (
                  'Spieltag',
                  'Die Punkte aller Teilnehmer aus den Spielen dieser '
                      'Woche, laufende Spiele eingerechnet. 24 Stunden vor '
                      'dem ersten Spiel des nächsten Spieltags beginnt die '
                      'Anzeige wieder bei null.',
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SpieltagBalken(
                eintraege: [
                  for (final p in daten.spieltag)
                    BalkenEintrag(
                      // Im Globalen Tippspiel ist es ein Ausschnitt (erste
                      // fünf und ich) — der Platz steht davor.
                      name:
                          '${round.istGlobal ? '${p.rang}. ' : ''}'
                          '${p.ich ? 'Du' : p.mitglied.display}',
                      wert: p.punkte.toDouble(),
                      text: '${p.punkte}',
                      ich: p.ich,
                      fuehrend: p.rang == 1 && p.punkte > 0,
                    ),
                ],
              ),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Kapitelmarke('Tabelle'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Podest(
              oben: [for (final p in daten.kurztabelle.take(3)) _podest(p)],
              ich: daten.kurztabelle.length > 3
                  ? _podest(daten.kurztabelle[3])
                  : null,
              onTap: () => reiter(TippReiter.tabelle),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Kapitelmarke('Liga'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: WegKacheln(
              kacheln: [
                if (round.scoring.bonusTips.isNotEmpty) ...[
                  WegKachel(
                    label: 'Bonustipps',
                    icon: Icons.emoji_events_outlined,
                    farbe: context.farben.gold,
                    onTap: () => go(BonusTipsScreen(round: round)),
                  ),
                  WegKachel(
                    label: 'Prognosen',
                    icon: Icons.leaderboard_outlined,
                    onTap: () => go(BonusTipsTableScreen(round: round)),
                  ),
                ],
                WegKachel(
                  label: 'Regeln',
                  icon: Icons.rule_outlined,
                  onTap: () => showTipRoundRules(
                    context,
                    round.scoring,
                    ref.read(selectedLeagueProvider),
                  ),
                ),
                if (!linked)
                  WegKachel(
                    label: 'Liga-Chat',
                    icon: Icons.forum_outlined,
                    neu: chatNeu,
                    onTap: () => go(TipRundenChat(round: round)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// **Die Anzeigetafel** (27.11.2026, Redesign „A + B" auf Ansage: „alles
/// eine Farbe, so grau … wenig Abwechslung"). Oben der eigene Stand wie auf
/// einer Stadiontafel — Platz in Gold, Spieltagspunkte in Grün —, darunter
/// der eine Auftrag: offene Tipps mit Fortschrittsring und goldenem Knopf.
/// Löst die „Als nächstes"-Karte und die drei Zahlen ohne Kasten ab.
class _Anzeigetafel extends StatelessWidget {
  const _Anzeigetafel({required this.daten, required this.onTippen});

  final TippUebersicht daten;
  final VoidCallback onTippen;

  @override
  Widget build(BuildContext context) {
    final farben = context.farben;
    final woche = daten.wochePunkte;
    return AnzeigeTafel(
      werte: [
        if (daten.rang != null) ...[
          TafelWert(
            titel: 'PLATZ',
            wert: '${daten.rang}',
            zusatz: '/${daten.mitglieder}',
            farbe: farben.gold,
          ),
          TafelWert(titel: 'PUNKTE', wert: '${daten.punkte}'),
          TafelWert(
            titel: 'SPIELTAG',
            wert: woche > 0 ? '+$woche' : '$woche',
            farbe: woche > 0 ? farben.gruen : null,
          ),
        ],
      ],
      unten: daten.anstehend > 0
          ? _TippZeile(daten: daten, onTippen: onTippen)
          : null,
    );
  }
}

/// Untere Zeile der Tafel: offene Tipps mit Ring. Gold, solange etwas zu tun
/// ist; ist alles getippt, grau mit leisem Knopf.
class _TippZeile extends StatelessWidget {
  const _TippZeile({required this.daten, required this.onTippen});

  final TippUebersicht daten;
  final VoidCallback onTippen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final gold = context.farben.gold;
    final offen = daten.offen;
    final getippt = daten.anstehend - offen;
    final fertig = offen == 0;
    final titel = fertig
        ? 'Alles getippt'
        : (offen == 1 ? '1 Tipp offen' : '$offen Tipps offen');
    final unter = fertig
        ? (daten.anstehend == 1
              ? 'Ein Spiel steht diese Woche noch an'
              : '${daten.anstehend} Spiele stehen diese Woche noch an')
        // Frist zuerst: Sie ist die Auskunft, den Fortschritt zeigt der Ring.
        : '${kurzeFrist(daten.frist!, DateTime.now())} · '
              '$getippt von ${daten.anstehend}';
    final farbe = fertig ? scheme.onSurfaceVariant : gold;
    return Material(
      color: fertig ? Colors.transparent : gold.withValues(alpha: 0.08),
      child: InkWell(
        onTap: onTippen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                height: 34,
                child: CircularProgressIndicator(
                  value: daten.anstehend == 0 ? 1 : getippt / daten.anstehend,
                  strokeWidth: 4,
                  strokeCap: StrokeCap.round,
                  backgroundColor: scheme.onSurface.withValues(alpha: 0.1),
                  color: farbe,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: Schrift.text,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      unter,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: Schrift.label,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 38,
                child: fertig
                    ? OutlinedButton(
                        onPressed: onTippen,
                        child: const Text('Ansehen'),
                      )
                    : FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: gold,
                          foregroundColor: context.istHell
                              ? Colors.white
                              : Colors.black,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          textStyle: const TextStyle(
                            fontFamily: Schrift.familie,
                            fontSize: Schrift.text,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        onPressed: onTippen,
                        child: const Text('Jetzt tippen'),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

PodestPlatz _podest(UebersichtPlatz p) => PodestPlatz(
  rang: p.rang,
  name: p.mitglied.display,
  wertText: '${p.punkte} Pkt.',
  seed: p.mitglied.userId,
  ich: p.ich,
  avatarUrl: p.mitglied.avatarUrl,
  avatarEmoji: p.mitglied.avatarEmoji,
  avatarColor: p.mitglied.avatarColor,
);

/// Kapitelmarke des Spieltags mit seinen Tagen, z. B. „Spieltag · 27.–30.11."
/// — damit man sieht, welches Wochenende gerade zählt.
String spieltagTitel(TipWeek w) {
  final von = w.fixtures.first.kickoff.toLocal();
  final bis = w.fixtures.last.kickoff.toLocal();
  final tag = DateFormat('d.M.', 'de_DE');
  if (von.year == bis.year && von.month == bis.month && von.day == bis.day) {
    return 'Spieltag · ${tag.format(von)}';
  }
  final links = von.month == bis.month ? '${von.day}.' : tag.format(von);
  return 'Spieltag · $links–${tag.format(bis)}';
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/farben.dart';
import '../../../app/theme.dart';
import '../../../app/home_tip_status.dart' show kurzeFrist;
import '../../../app/typografie.dart';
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
      oben: round.istGlobal ? 3 : members.length,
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
      // **Aufbau wie die Fantasy-Übersicht, Richtung C** (16.12.2026, auf
      // Ansage: „die Übersicht im Tippspiel übersichtlicher"): „Diese Woche"
      // (offene Tipps, Spieltag), dann die Tabelle offen (global: eine Zeile
      // in den Reiter), unten die Wege als Symbolreihe.
      child: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (daten.anstehend > 0 || daten.spieltag.isNotEmpty)
            const BereichsTitel('Diese Woche'),
          if (daten.anstehend > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Ecke.mittel),
                child: _TippZeile(
                  daten: daten,
                  onTippen: () => reiter(TippReiter.tippen),
                ),
              ),
            ),
          if (daten.spieltag.isNotEmpty) ...[
            LeiseMarke(spieltagTitel(daten.spieltagWoche!)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SpieltagBalken(
                eintraege: [
                  for (final (i, p) in daten.spieltag.indexed)
                    // Wie bei Fantasy: die ersten vier und ich. Im Globalen
                    // Tippspiel ist es schon ein Ausschnitt vom Server.
                    if (round.istGlobal || i < 4 || p.ich)
                      BalkenEintrag(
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
          // **Tabelle direkt** (16.12.2026, auf Ansage): in eigenen Runden
          // steht sie offen da; im Globalen Tippspiel (Tausende) bleibt es
          // bei der Zeile in den Tabellen-Reiter.
          if (round.istGlobal) ...[
            const LeiseMarke('Saison'),
            WegZeile(
              titel: 'Tabelle',
              zusatz: daten.rang != null
                  ? 'Platz ${daten.rang}/${daten.mitglieder} · '
                        '${daten.punkte} Pkt.'
                  : [
                      for (final p in daten.kurztabelle.take(3))
                        '${p.rang}. ${p.ich ? 'Du' : p.mitglied.display}',
                    ].join(' · '),
              onTap: () => reiter(TippReiter.tabelle),
            ),
          ] else if (daten.kurztabelle.isNotEmpty) ...[
            const LeiseMarke('Tabelle'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _Tabelle(plaetze: daten.kurztabelle),
            ),
          ],
          // Die Wege stehen seit 16.12.2026 unten (auf Ansage: „Diese Woche"
          // ist die oberste Zeile).
          if (round.scoring.bonusTips.isNotEmpty || !linked)
            const SizedBox(height: 16),
          if (round.scoring.bonusTips.isNotEmpty || !linked)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
              child: AktionsLeiste(
                kasten: false,
                aktionen: [
                  if (round.scoring.bonusTips.isNotEmpty) ...[
                    Aktion(
                      label: 'Bonustipps',
                      icon: Icons.emoji_events_outlined,
                      onTap: () => go(BonusTipsScreen(round: round)),
                    ),
                    Aktion(
                      label: 'Prognosen',
                      icon: Icons.leaderboard_outlined,
                      onTap: () => go(BonusTipsTableScreen(round: round)),
                    ),
                  ],
                  if (!linked)
                    Aktion(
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

/// Die ganze Tabelle einer eigenen Runde: Platz, Name, Punkte — ich grün.
class _Tabelle extends StatelessWidget {
  const _Tabelle({required this.plaetze});

  final List<UebersichtPlatz> plaetze;

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final leise = MatchUpColors.gedaempft(!context.istHell);
    return Column(
      children: [
        for (final p in plaetze)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '${p.rang}.',
                    style: TextStyle(
                      fontSize: Schrift.text,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: p.rang == 1 ? f.gold : leise,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    p.ich ? 'Du' : p.mitglied.display,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Schrift.text,
                      fontWeight: p.ich ? FontWeight.w800 : FontWeight.w600,
                      color: p.ich ? f.gruen : null,
                    ),
                  ),
                ),
                Text(
                  '${p.punkte}',
                  style: TextStyle(
                    fontSize: Schrift.text,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: p.ich ? f.gruen : null,
                  ),
                ),
              ],
            ),
          ),
      ],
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
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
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
              const SizedBox(width: 8),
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
                          padding: const EdgeInsets.symmetric(horizontal: 16),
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

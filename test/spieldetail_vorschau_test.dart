import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matchup/app/match_detail_screen.dart';
import 'package:matchup/app/theme.dart';
import 'package:matchup/core/models/match_detail.dart';
import 'package:matchup/core/models/models.dart';
import 'package:matchup/features/tippspiel/providers.dart';

import 'support/schrift.dart';

/// Vorschau des **Spiel-Details** in allen drei Reitern: Übersicht,
/// Aufstellung, Statistik (19.12.2026, Redesign auf Ansage: „sehen nicht
/// mehr der App gerecht aus").
void main() {
  setUpAll(ladeSchrift);

  const heim = TeamRef(id: 'fcb', name: 'FC Bayern München', shortName: 'FCB');
  const gast = TeamRef(id: 'bvb', name: 'Borussia Dortmund', shortName: 'BVB');

  LineupPlayer sp(
    String name,
    bool h,
    int nr, {
    int? row,
    int? col,
    int? pos,
    bool start = true,
    int? id,
  }) => LineupPlayer(
    name: name,
    forHomeTeam: h,
    starting: start,
    number: nr,
    row: row,
    col: col,
    position: pos,
    playerId: id ?? (h ? 100 : 200) + nr,
  );

  final aufstellung = <LineupPlayer>[
    // Bayern 4-2-3-1
    sp('Manuel Neuer', true, 1, row: 1, col: 1, pos: 1),
    sp('Konrad Laimer', true, 27, row: 2, col: 1, pos: 2),
    sp('Dayot Upamecano', true, 2, row: 2, col: 2, pos: 3),
    sp('Jonathan Tah', true, 4, row: 2, col: 3, pos: 4),
    sp('Alphonso Davies', true, 19, row: 2, col: 4, pos: 5),
    sp('Joshua Kimmich', true, 6, row: 3, col: 1, pos: 6),
    sp('Aleksandar Pavlović', true, 45, row: 3, col: 2, pos: 7),
    sp('Michael Olise', true, 17, row: 4, col: 1, pos: 8),
    sp('Jamal Musiala', true, 10, row: 4, col: 2, pos: 9),
    sp('Luis Díaz', true, 14, row: 4, col: 3, pos: 10),
    sp('Harry Kane', true, 9, row: 5, col: 1, pos: 11),
    sp('Serge Gnabry', true, 7, start: false),
    sp('Leon Goretzka', true, 8, start: false),
    sp('Sven Ulreich', true, 26, start: false),
    // Dortmund 3-4-3
    sp('Gregor Kobel', false, 1, row: 1, col: 1, pos: 1),
    sp('Waldemar Anton', false, 3, row: 2, col: 1, pos: 2),
    sp('Nico Schlotterbeck', false, 4, row: 2, col: 2, pos: 3),
    sp('Ramy Bensebaini', false, 5, row: 2, col: 3, pos: 4),
    sp('Julian Ryerson', false, 26, row: 3, col: 1, pos: 5),
    sp('Pascal Groß', false, 13, row: 3, col: 2, pos: 6),
    sp('Felix Nmecha', false, 8, row: 3, col: 3, pos: 7),
    sp('Daniel Svensson', false, 24, row: 3, col: 4, pos: 8),
    sp('Julian Brandt', false, 10, row: 4, col: 1, pos: 9),
    sp('Serhou Guirassy', false, 9, row: 4, col: 2, pos: 10),
    sp('Karim Adeyemi', false, 27, row: 4, col: 3, pos: 11),
    sp('Maximilian Beier', false, 14, start: false),
    sp('Emre Can', false, 23, start: false),
  ];

  final detail = MatchDetail(
    id: 'sportmonks:1',
    home: heim,
    away: gast,
    kickoff: DateTime(2026, 12, 19, 18, 30),
    status: FixtureStatus.finished,
    homeScore: 3,
    awayScore: 2,
    halfTime: (2, 0),
    goals: const [],
    stadium: 'Allianz Arena',
    city: 'München',
    leagueKey: '82',
    homeFormation: '4-2-3-1',
    awayFormation: '3-4-3',
    lineups: aufstellung,
    events: const [
      MatchEvent(
        minute: 12,
        type: 'Goal',
        forHomeTeam: true,
        player: 'Harry Kane',
        playerId: 109,
        related: 'Michael Olise',
        result: '1:0',
      ),
      MatchEvent(
        minute: 31,
        type: 'Yellowcard',
        forHomeTeam: false,
        player: 'Pascal Groß',
        playerId: 213,
      ),
      MatchEvent(
        minute: 44,
        type: 'Penalty',
        forHomeTeam: true,
        player: 'Harry Kane',
        playerId: 109,
        result: '2:0',
      ),
      MatchEvent(
        minute: 58,
        type: 'Goal',
        forHomeTeam: false,
        player: 'Serhou Guirassy',
        playerId: 209,
        related: 'Julian Brandt',
        result: '2:1',
      ),
      MatchEvent(
        minute: 63,
        type: 'Substitution',
        forHomeTeam: true,
        player: 'Serge Gnabry',
        playerId: 107,
        related: 'Luis Díaz',
        relatedPlayerId: 114,
      ),
      MatchEvent(
        minute: 71,
        type: 'Own Goal',
        forHomeTeam: false,
        player: 'Dayot Upamecano',
        result: '2:2',
      ),
      MatchEvent(
        minute: 90,
        extra: 2,
        type: 'Goal',
        forHomeTeam: true,
        player: 'Jamal Musiala',
        playerId: 110,
        related: 'Serge Gnabry',
        result: '3:2',
      ),
    ],
    stats: const [
      MatchStat(label: 'Ballbesitz %', home: 58, away: 42),
      MatchStat(label: 'Torschüsse', home: 17, away: 9),
      MatchStat(label: 'Schüsse aufs Tor', home: 7, away: 4),
      MatchStat(label: 'Ecken', home: 6, away: 6),
      MatchStat(label: 'Fouls', home: 9, away: 14),
      MatchStat(label: 'Gelbe Karten', home: 0, away: 1),
      MatchStat(label: 'Pässe', home: 612, away: 441),
    ],
  );

  Future<void> zeige(WidgetTester tester, String? reiter, String datei) async {
    tester.view.physicalSize = const Size(402 * 3, 1100 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          matchDetailProvider.overrideWith((ref, id) async => detail),
          liveLeagueTableProvider.overrideWith(
            (ref, id) => AsyncValue.data([
              for (var i = 0; i < 6; i++)
                StandingRow(
                  rank: i + 1,
                  team: [
                    heim,
                    const TeamRef(
                      id: 'lev',
                      name: 'Bayer 04 Leverkusen',
                      shortName: 'B04',
                    ),
                    gast,
                    const TeamRef(
                      id: 'rbl',
                      name: 'RB Leipzig',
                      shortName: 'RBL',
                    ),
                    const TeamRef(
                      id: 'vfb',
                      name: 'VfB Stuttgart',
                      shortName: 'VFB',
                    ),
                    const TeamRef(
                      id: 'sge',
                      name: 'Eintracht Frankfurt',
                      shortName: 'SGE',
                    ),
                  ][i],
                  points: 40 - i * 3,
                  played: 15,
                  won: 12 - i,
                  draw: 4,
                  lost: i,
                  goalsFor: 40 - i * 2,
                  goalsAgainst: 12 + i,
                ),
            ]),
          ),
          leagueSeasonFixturesProvider.overrideWith(
            (ref, id) async => const <Fixture>[],
          ),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const MatchDetailScreen(fixtureId: 'sportmonks:1'),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    if (reiter != null) {
      final roh = find.text(reiter);
      final ziel = roh.evaluate().isNotEmpty
          ? roh
          : find.text(reiter.toUpperCase());
      await tester.tap(ziel.first);
      await tester.pumpAndSettle();
    }
    await expectLater(
      find.byType(MatchDetailScreen),
      matchesGoldenFile('goldens/$datei'),
    );
  }

  testWidgets('Vorschau: Spiel-Detail Übersicht', (tester) async {
    await zeige(tester, null, 'spieldetail_uebersicht.png');
  });

  testWidgets('Vorschau: Spiel-Detail Aufstellung', (tester) async {
    await zeige(tester, 'Aufstellung', 'spieldetail_aufstellung.png');
  });

  testWidgets('Vorschau: Spiel-Detail Statistik', (tester) async {
    await zeige(tester, 'Statistik', 'spieldetail_statistik.png');
  });

  testWidgets('Vorschau: Spiel-Detail Tabelle', (tester) async {
    await zeige(tester, 'Tabelle', 'spieldetail_tabelle.png');
  });
}

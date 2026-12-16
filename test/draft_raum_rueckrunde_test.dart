import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matchup/app/theme.dart';
import 'package:matchup/features/fantasy/logic/draft_rechte.dart';
import 'package:matchup/features/fantasy/logic/fantasy_scoring_rules.dart';
import 'package:matchup/features/fantasy/models/fantasy_models.dart';
import 'package:matchup/features/fantasy/providers.dart';
import 'package:matchup/features/fantasy/data/draft_repository.dart';
import 'package:matchup/features/fantasy/ui/draft_room_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/schrift.dart';

/// **Draft-Raum der Rückrunde in der Hinrunde** (16.12.2026, 0175): Board
/// nach aktueller Tabelle, alle Spieler verfügbar, Warteschlange bearbeitbar,
/// kein Pick.
///   flutter test --update-goldens test/draft_raum_rueckrunde_test.dart
void main() {
  setUpAll(ladeSchrift);

  testWidgets('Vorschau: Draft-Raum Rückrunde in der Hinrunde', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final liga = FantasyLeague(
      id: 'l1',
      name: 'MatchUp! #1',
      mode: FantasyMode.liga,
      season: 2026,
      pickTime: DraftPickTime.h2,
      scoring: const FantasyScoringRules(),
      roster: RosterConfig.standard,
      inviteCode: 'ABC',
      draftStatus: DraftStatus.done,
      createdBy: 'ich',
      maxTeams: 4,
      draftPhase: 'startup',
      resetAktiv: true,
    );
    const manager = [
      FantasyManager(userId: 'ich', username: 'SFV03', draftPosition: 1),
      FantasyManager(userId: 'b', username: 'ana', draftPosition: 2),
      FantasyManager(userId: 'c', username: 'Majusch', draftPosition: 3),
    ];
    FantasyPlayer p(String id, String name, PlayerPosition pos, String club) =>
        FantasyPlayer(
          id: id,
          name: name,
          position: pos,
          club: club,
          birthDate: DateTime(1998),
          nationality: 'DE',
        );
    final pool = [
      p('1', 'Harry Kane', PlayerPosition.fwd, 'FC Bayern München'),
      p('2', 'Florian Wirtz', PlayerPosition.mid, 'Bayer 04 Leverkusen'),
      p('3', 'Gregor Kobel', PlayerPosition.gk, 'Borussia Dortmund'),
    ];
    // Kane wurde im ersten Draft gezogen — für die Rückrunde ist er frei.
    final ersterDraft = [
      DraftPick(
        phase: 'startup',
        pickNumber: 1,
        round: 1,
        managerId: 'b',
        playerId: '1',
        isAuto: false,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // Der Raum liest das Repository beim Öffnen; im Vorbereitungs-Modus
          // ruft er es nicht (kein Anwesend/Abwesend).
          draftRepositoryProvider.overrideWithValue(
            DraftRepository(
              SupabaseClient(
                'http://localhost',
                'anon',
                authOptions: const AuthClientOptions(autoRefreshToken: false),
              ),
            ),
          ),
          draftLeagueProvider.overrideWith((ref, id) => Stream.value(liga)),
          fantasyManagersProvider.overrideWith(
            (ref, id) => Stream.value(manager),
          ),
          draftPicksProvider.overrideWith(
            (ref, id) => Stream.value(ersterDraft),
          ),
          playerPoolProvider.overrideWith((ref) async => pool),
          leagueRosterProvider.overrideWith(
            (ref, id) => Stream.value(const <RosterEntry>[]),
          ),
          draftQueueProvider.overrideWith(
            (ref, id) => Stream.value(const ['2']),
          ),
          draftRechteProvider.overrideWith(
            (ref, id) => Stream.value(const <PickKey, String>{}),
          ),
          resetReihenfolgeProvider.overrideWith(
            (ref, id) => [manager[2], manager[1], manager[0]],
          ),
          fantasyUnreadChatProvider.overrideWith((ref, id) => false),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: DraftRoomScreen(league: liga),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.textContaining('Draft Rückrunde'), findsOneWidget);
    expect(find.text('Draft abgeschlossen'), findsNothing);

    await tester.tap(find.text('Spieler'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(
      find.textContaining(RegExp('kane', caseSensitive: false)),
      findsWidgets,
      reason: 'im ersten Draft gezogen, für die Rückrunde frei',
    );

    await expectLater(
      find.byType(DraftRoomScreen),
      matchesGoldenFile('goldens/draft_raum_rueckrunde.png'),
    );
  });
}

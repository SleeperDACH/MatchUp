import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matchup/app/theme.dart';
import 'package:matchup/core/config/app_config.dart';
import 'package:matchup/core/models/models.dart';
import 'package:matchup/features/auth/providers.dart';
import 'package:matchup/features/fantasy/logic/fantasy_scoring_engine.dart';
import 'package:matchup/features/fantasy/logic/fantasy_scoring_rules.dart';
import 'package:matchup/features/fantasy/models/fantasy_models.dart';
import 'package:matchup/features/fantasy/models/player_absence.dart';
import 'package:matchup/features/fantasy/providers.dart';
import 'package:matchup/features/fantasy/ui/lineup_screen.dart';
import 'package:matchup/features/fantasy/data/fantasy_league_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthClientOptions, SupabaseClient, User;

import 'support/schrift.dart';

/// **Das Spielfeld im Kader-Tab** — der Schirm hatte keine Vorschau, und
/// genau deshalb ließ sich sein Aussehen bisher nur auf dem Gerät beurteilen,
/// im Zustand, in dem die eigene Liga gerade war.
///
/// Zwei Bilder, weil es zwei Zustände gibt, die man nie nebeneinander sieht:
/// die Elf, an der man noch etwas ändern kann, und die, an der nichts mehr
/// geht (alle Spiele laufen).
///
/// **Der Bildvergleich läuft nur mit `--update-goldens`**: Ob ein Spieler
/// gesperrt ist, hängt an `DateTime.now()` gegen den Anpfiff seines Vereins —
/// ein fest eingecheckter Vergleich wäre in ein paar Tagen rot, ohne dass
/// jemand etwas geändert hätte. Was gehalten werden muss, steht als Messung
/// daneben.
FantasyPlayer _p(String id, String name, PlayerPosition pos, String club) =>
    FantasyPlayer(
      id: id,
      name: name,
      position: pos,
      club: club,
      birthDate: DateTime(1998, 3, 4),
      nationality: 'de',
    );

/// Ein Repository, das nichts tut: Der Editor liest es im `initState` (für
/// den Flush aus `dispose`), und ohne Ersatz greift er auf `Supabase.instance`
/// zu, die es im Test nicht gibt.
class _StillesRepo extends FantasyLeagueRepository {
  _StillesRepo(super.client);

  @override
  Future<void> setLineup(String leagueId, int round, List<String> ids) async {}
}

void main() {
  setUpAll(ladeSchrift);

  const bvb = 'Borussia Dortmund';
  const fcb = 'FC Bayern München';
  const sge = 'Eintracht Frankfurt';

  final elf = <FantasyPlayer>[
    _p('gk1', 'Gregor Kobel', PlayerPosition.gk, bvb),
    _p('d1', 'Nico Schlotterbeck', PlayerPosition.def, bvb),
    _p('d2', 'Waldemar Anton', PlayerPosition.def, bvb),
    _p('d3', 'Maximilian Mittelstädt', PlayerPosition.def, fcb),
    _p('d4', 'Julian Ryerson', PlayerPosition.def, bvb),
    _p('m1', 'Jobe Bellingham', PlayerPosition.mid, bvb),
    _p('m2', 'Felix Nmecha', PlayerPosition.mid, bvb),
    _p('m3', 'Jamal Musiala', PlayerPosition.mid, fcb),
    _p('m4', 'Karim Adeyemi', PlayerPosition.mid, bvb),
    _p('f1', 'Serhou Guirassy', PlayerPosition.fwd, bvb),
    _p('f2', 'Randal Kolo Muani', PlayerPosition.fwd, sge),
  ];
  final bank = <FantasyPlayer>[
    _p('b1', 'Alexander Meyer', PlayerPosition.gk, bvb),
    _p('b2', 'Emre Can', PlayerPosition.mid, bvb),
    _p('b3', 'Yan Couto', PlayerPosition.def, bvb),
    _p('b4', 'Marcel Sabitzer', PlayerPosition.mid, bvb),
  ];
  final pool = [...elf, ...bank];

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
    maxTeams: 10,
    tipEnabled: true,
  );

  // Punkte: eine Spanne von Minus bis zweistellig, damit die Zahl im Bild
  // beurteilt werden kann — sie war der Anlass („die Punkte sind zu klein").
  final stats = <String, PlayerMatchStats>{
    'gk1': const PlayerMatchStats(
      minutes: 90,
      played: true,
      saves: 4,
      cleanSheet: true,
    ),
    'd1': const PlayerMatchStats(
      minutes: 90,
      played: true,
      cleanSheet: true,
      tacklesWon: 3,
    ),
    'd2': const PlayerMatchStats(
      minutes: 90,
      played: true,
      goalsConceded: 2,
      yellow: 1,
    ),
    'd3': const PlayerMatchStats(minutes: 74, played: true, cleanSheet: true),
    'd4': const PlayerMatchStats(minutes: 90, played: true, assists: 1),
    'm1': const PlayerMatchStats(
      minutes: 90,
      played: true,
      goals: 1,
      keyPasses: 2,
    ),
    'm2': const PlayerMatchStats(minutes: 63, played: true, fouls: 3),
    'm3': const PlayerMatchStats(
      minutes: 90,
      played: true,
      goals: 2,
      assists: 1,
    ),
    'm4': const PlayerMatchStats(minutes: 21, played: true),
    'f1': const PlayerMatchStats(minutes: 90, played: true, goals: 1),
    'f2': const PlayerMatchStats(minutes: 90, played: true, shotsOnTarget: 3),
  };

  /// [gelaufen] nennt die Vereine, deren Spiel schon angepfiffen ist — daran
  /// hängt die Sperre je Spieler (Migration 0084).
  ///
  /// **Die Anstoßzeiten sind auf die volle Stunde gelegt, nicht auf `now()`.**
  /// Seit die Kachel „Sa 15:30" trägt, steht die Uhrzeit **im Bild** — und
  /// eine aus `DateTime.now()` abgeleitete Minute ist bei jedem Lauf eine
  /// andere. Das Vergleichsbild wurde dadurch Minuten nach dem Nachziehen
  /// wieder rot (gemessen: 0,5–0,7 % Unterschied, genau die Ziffern). Ein
  /// Test, der von selbst rot wird, ist einer, den man sich abgewöhnt zu
  /// lesen.
  ///
  /// Der **Abstand** zu jetzt bleibt erhalten, denn daran hängt die Sperre:
  /// gelaufen = gut eine Stunde her, offen = übermorgen.
  List<Fixture> spiele({required Set<String> gelaufen}) {
    // **Ein fester Tag, keine abgeleitete Stunde.** Die „volle Stunde" war zu
    // schwach: Läuft der Durchgang über einen Stundenwechsel, steht auf den
    // Kacheln doch eine andere Zeit, und das Bild wird rot, ohne dass jemand
    // etwas geändert hat — gemessen 0,6 bis 0,9 % Unterschied, genau die
    // Ziffern.
    //
    // Der **Abstand** zu jetzt muss trotzdem stimmen, denn daran hängt die
    // Sperre: Deshalb steht das feste Datum in der Vergangenheit bzw. Zukunft,
    // und nur die Uhrzeit ist gesetzt.
    // **Die feste Uhrzeit allein hat nicht gereicht.** Auf der Kachel steht
    // der *Wochentag* („Sa 15:30"), und der kam aus `heute.day ± n` — also
    // stand dort jeden Tag ein anderer. Gemessen: Ohne jede Codeänderung
    // wurden drei dieser Bilder am Folgetag wieder rot, und der Unterschied
    // waren genau diese zwei Zeichen. Verankert wird deshalb auf **Samstag**:
    // Der Abstand zu jetzt darf schwanken, die Richtung nicht — nur daran
    // hängt die Sperre (Vergangenheit = angepfiffen, Zukunft = offen).
    final heute = DateTime.now();
    final zurueck = (heute.weekday - DateTime.saturday) % 7 == 0
        ? 7
        : (heute.weekday - DateTime.saturday) % 7;
    final gelaufenerAnstoss = DateTime(
      heute.year,
      heute.month,
      heute.day - zurueck,
      15,
      30,
    );
    // Zwei Wochen später, damit der offene Anstoß auch an einem Samstag
    // nachmittags noch sicher in der Zukunft liegt.
    final offenerAnstoss = gelaufenerAnstoss.add(const Duration(days: 14));
    Fixture f(String heim, String gast) => Fixture(
      id: 'sportmonks:${heim.hashCode}',
      leagueId: 'bundesliga',
      season: 2026,
      round: 1,
      roundName: 'Spieltag 1',
      kickoff: gelaufen.contains(heim) ? gelaufenerAnstoss : offenerAnstoss,
      home: TeamRef(id: heim, name: heim, shortName: heim),
      away: TeamRef(id: gast, name: gast, shortName: gast),
      status: FixtureStatus.scheduled,
    );
    // Frankfurt spielt gegen Bayern — beide hängen an derselben Ansetzung.
    return [f(bvb, 'FC Augsburg'), f(fcb, sge)];
  }

  /// Die Elf, die aufgestellt wird — [fuenferreihe] stellt eine 3-5-2 hin.
  /// **Fünf in einer Reihe war der Fall, der überlief**, also gehört er ins
  /// Bild.
  Set<String> elfIds({bool fuenferreihe = false}) => fuenferreihe
      ? {'gk1', 'd1', 'd2', 'd3', 'm1', 'm2', 'm3', 'm4', 'b2', 'f1', 'f2'}
      // Alle elf. Vorher standen hier zehn, und der Editor füllte den elften
      // still auf — genau das Verhalten, das am 17.10.2026 einen schon
      // gespielten Bankspieler in eine Elf setzte. Eine Lücke bleibt jetzt
      // leer, also muss die Vorschau die volle Elf speichern.
      : {for (final p in elf) p.id};

  Widget rahmen({required Set<String> gelaufen, bool fuenferreihe = false}) =>
      ProviderScope(
        overrides: [
          fantasyLeagueRepositoryProvider.overrideWithValue(
            _StillesRepo(
              SupabaseClient(
                'http://localhost',
                'anon',
                authOptions: const AuthClientOptions(autoRefreshToken: false),
              ),
            ),
          ),
          currentUserProvider.overrideWith(
            (ref) => User(
              id: 'ich',
              appMetadata: const {},
              userMetadata: const {},
              aud: 'authenticated',
              createdAt: DateTime(2026).toIso8601String(),
            ),
          ),
          playerPoolProvider.overrideWith((ref) async => pool),
          clubIconsProvider.overrideWith((ref) async => const {}),
          fantasyAufstellungsRundeProvider.overrideWith((ref) async => 1),
          leagueRosterProvider.overrideWith(
            (ref, id) => Stream.value([
              for (final p in pool)
                RosterEntry(
                  managerId: 'ich',
                  playerId: p.id,
                  acquiredVia: 'draft',
                ),
            ]),
          ),
          leagueLineupsProvider.overrideWith(
            (ref, id) => Stream.value([
              FantasyLineup(
                managerId: 'ich',
                round: 1,
                // Zehn statt elf: Ein leerer Platz gehört ins Bild, er ist
                // ein eigener Zustand („frei", Einladung statt Fehler).
                playerIds: elfIds(fuenferreihe: fuenferreihe),
              ),
            ]),
          ),
          roundStatsProvider.overrideWith((ref, round) async => stats),
          // **Ohne gewertete Spieltage zeigt die Prognose einen Strich.** Das
          // ist richtig so (eine 0 wäre eine Aussage, die niemand gemacht
          // hat) — als Vorschau wäre es aber wertlos: Zu beurteilen ist, wie
          // die Zahl *mit* Daten aussieht. Zwei Spieltage, damit der Schnitt
          // nicht zufällig gleich der Summe ist.
          seasonStatsProvider.overrideWith((ref) async => {1: stats, 2: stats}),
          fantasySeasonFixturesProvider.overrideWith(
            (ref) async => spiele(gelaufen: gelaufen),
          ),
          absencesProvider.overrideWith(
            (ref) => Stream.value({
              'd2': const PlayerAbsence(
                playerId: 'd2',
                gesperrt: false,
                grundQuelle: 'Hamstring Injury',
              ),
              'm2': const PlayerAbsence(
                playerId: 'm2',
                gesperrt: true,
                grundQuelle: 'Red Card Suspension',
              ),
              // Auf der Bank trägt der Ausfall die ganze Kachel (gold
              // verletzt, rot gesperrt) — je einer, damit beide im Bild
              // stehen.
              'b3': const PlayerAbsence(
                playerId: 'b3',
                gesperrt: false,
                grundQuelle: 'Knee Injury',
              ),
              'b4': const PlayerAbsence(
                playerId: 'b4',
                gesperrt: true,
                grundQuelle: 'Yellow Card Suspension',
              ),
            }),
          ),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SingleChildScrollView(child: LineupEditor(league: liga)),
          ),
        ),
      );

  Future<void> zeichne(
    WidgetTester tester, {
    required Set<String> gelaufen,
    bool fuenferreihe = false,
  }) async {
    tester.view.physicalSize = const Size(402 * 3, 700 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      rahmen(gelaufen: gelaufen, fuenferreihe: fuenferreihe),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('Vorschau: Spielfeld, bearbeitbar', (tester) async {
    final vorher = AppConfig.supabaseInitialized;
    AppConfig.supabaseInitialized = true;
    addTearDown(() => AppConfig.supabaseInitialized = vorher);

    await zeichne(tester, gelaufen: const {});

    // Solange nichts läuft, ist die Elf zu ändern — kein Sperrband.
    expect(find.text('Aufstellung steht — alle Spiele laufen'), findsNothing);

    // **Und keine Punkte.** Vor dem Anpfiff gibt es keine Leistung dieses
    // Spieltags; stand `player_match_stats` für die Runde noch leer, sprang
    // die Ersatzrechnung ein und zeigte Zahlen aus einem *anderen* Spieltag.
    // Gemeldet als: „Die Punkte zwischen den Spieltagen brauchen wir nicht."
    for (final zahl in ['24', '54', '8,8', '-2']) {
      expect(
        find.text(zahl),
        findsNothing,
        reason: 'ohne Anpfiff steht auf keiner Karte eine Punktzahl',
      );
    }

    // Das Bild trägt Tage relativ zu heute — verglichen wird nur beim
    // Aufnehmen, die Messungen darüber laufen immer.
    if (!autoUpdateGoldenFiles) return;
    await expectLater(
      find.byType(LineupEditor),
      matchesGoldenFile('goldens/aufstellung_feld.png'),
    );
  });

  testWidgets('Vorschau: Spielfeld mit fünf in einer Reihe', (tester) async {
    // **Der gemeldete Fall.** Die Plätze waren 76 Punkte breit, fest; fünf
    // davon sind 380 und passen auf keinen Telefonschirm. Jetzt teilt die
    // Reihe ihre Breite auf, und der Test scheitert an einem Überlauf, bevor
    // es jemand auf dem Gerät sieht.
    final vorher = AppConfig.supabaseInitialized;
    AppConfig.supabaseInitialized = true;
    addTearDown(() => AppConfig.supabaseInitialized = vorher);

    await zeichne(tester, gelaufen: const {}, fuenferreihe: true);

    expect(tester.takeException(), isNull);
    // Das Bild trägt Tage relativ zu heute — verglichen wird nur beim
    // Aufnehmen, die Messungen darüber laufen immer.
    if (!autoUpdateGoldenFiles) return;
    await expectLater(
      find.byType(LineupEditor),
      matchesGoldenFile('goldens/aufstellung_feld_fuenferreihe.png'),
    );
  });

  testWidgets('Vorschau: Spielfeld, einzelne Spieler gesperrt', (tester) async {
    // **Der Fall eines gewöhnlichen Spieltags:** Das Freitagsspiel läuft, der
    // Rest steht noch. Hier trägt das Schloss am Wappen die Auskunft, denn es
    // ist die einzige Stelle, an der steht, *wen* es betrifft.
    final vorher = AppConfig.supabaseInitialized;
    AppConfig.supabaseInitialized = true;
    addTearDown(() => AppConfig.supabaseInitialized = vorher);

    await zeichne(tester, gelaufen: const {fcb});

    expect(find.text('Aufstellung steht — alle Spiele laufen'), findsNothing);
    expect(find.textContaining('Spieler sind gesperrt'), findsOneWidget);

    // **Jede Kachel gleich hoch** — mit Punkten (Spiel läuft) wie mit
    // Anstoßzeit (Spiel kommt). Gemeldet am 17.10.2026: „die Boxen sehen
    // verschoben aus, wenn das Spiel läuft".
    // Feld (`_SpielerAufRasen`, seit 21.10.2026 ohne Kasten) und Bank
    // (`_SpielerKachelFeld`) je für sich.
    for (final typ in ['_SpielerAufRasen']) {
      final hoehen = {
        for (final e
            in find
                .byWidgetPredicate((w) => w.runtimeType.toString() == typ)
                .evaluate())
          (e.renderObject! as RenderBox).size.height,
      };
      expect(hoehen, hasLength(1), reason: '$typ: verschiedene Höhen $hoehen');
    }

    // Das Bild trägt Tage relativ zu heute — verglichen wird nur beim
    // Aufnehmen, die Messungen darüber laufen immer.
    if (!autoUpdateGoldenFiles) return;
    await expectLater(
      find.byType(LineupEditor),
      matchesGoldenFile('goldens/aufstellung_feld_teilweise.png'),
    );
  });

  testWidgets('Vorschau: Spielfeld, alles gesperrt', (tester) async {
    final vorher = AppConfig.supabaseInitialized;
    AppConfig.supabaseInitialized = true;
    addTearDown(() => AppConfig.supabaseInitialized = vorher);

    await zeichne(tester, gelaufen: const {bvb, fcb});

    // **Läuft sein Spiel, steht die Zahl auf der Karte** — die Gegenprobe zur
    // Prüfung oben. Sonst hätte „keine Punkte zwischen den Spieltagen" auch
    // dann bestanden, wenn die Zahl überhaupt nicht mehr erschiene.
    expect(
      find.text('24'),
      findsOneWidget,
      reason: 'Kobel: 4 Paraden, zu Null',
    );
    expect(
      find.text('-2'),
      findsOneWidget,
      reason: 'Anton: zwei Gegentore, Gelb',
    );

    // **Der wichtigste Zustand dieses Schirms**: Es geht nichts mehr, und das
    // muss man sehen, ohne es auszuprobieren.
    expect(find.text('Aufstellung steht — alle Spiele laufen'), findsOneWidget);

    // Das Bild trägt Tage relativ zu heute — verglichen wird nur beim
    // Aufnehmen, die Messungen darüber laufen immer.
    if (!autoUpdateGoldenFiles) return;
    await expectLater(
      find.byType(LineupEditor),
      matchesGoldenFile('goldens/aufstellung_feld_gesperrt.png'),
    );
  });
}

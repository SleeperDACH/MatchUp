import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matchup/app/theme.dart';
import 'package:matchup/core/config/app_config.dart';
import 'package:matchup/core/models/models.dart';
import 'package:matchup/features/auth/providers.dart';
import 'package:matchup/features/fantasy/logic/aufstellungs_prognose.dart';
import 'package:matchup/features/fantasy/logic/fantasy_scoring_engine.dart';
import 'package:matchup/features/fantasy/logic/fantasy_scoring_rules.dart';
import 'package:matchup/features/fantasy/models/fantasy_models.dart';
import 'package:matchup/features/fantasy/models/player_absence.dart';
import 'package:matchup/features/fantasy/providers.dart';
import 'package:matchup/features/fantasy/ui/player_profile_sheet.dart';
import 'package:matchup/features/tippspiel/providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

import 'support/schrift.dart';
import 'package:matchup/features/fantasy/ui/trade_screen.dart';

/// Vorschau des **Spielerprofils**.
///
/// Seit das Wappen nicht mehr auf die Vereinsseite führt, muss das Profil
/// hergeben, wofür man dorthin ging: Leistung, Spielplan und Tabelle. Die drei
/// Reiter stehen hier nebeneinander — auf dem Gerät sieht man immer nur einen.
FantasyPlayer _p(String id, String name, PlayerPosition pos, String club) =>
    FantasyPlayer(
      id: id,
      name: name,
      position: pos,
      club: club,
      birthDate: DateTime(1999, 4, 12),
      nationality: 'DE',
    );

/// **Eine gestellte Uhr für alle Vorschauen dieses Schirms.**
///
/// Der Standard-Ausfall im Rahmen trägt ein Rückkehrdatum, und die Zeile
/// darunter rechnet „in N Tagen" gegen *heute*. Vier Bilder liefen ohne feste
/// Uhr und wurden damit jeden Tag von selbst rot — gemessen 0,08 % Unterschied,
/// und das waren genau diese Ziffern. Dasselbe Datum wie in den übrigen Tests
/// dieser Datei, damit alle Bilder denselben Tag zeigen.
final _festeUhr = DateTime(2026, 9, 7, 12);

void main() {
  setUpAll(() async {
    await ladeSchrift();
    await initializeDateFormatting('de_DE');
  });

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
    tipEnabled: true,
  );

  const club = 'Borussia Dortmund';

  /// **Eine kleine, echte Tabelle für den Tabellen-Reiter.**
  ///
  /// Sie ersetzt seit dem 19.09.2026 den Vereinskader im Profil. Ohne Daten
  /// stünde dort „Tabelle konnte nicht geladen werden" — ein Vergleichsbild,
  /// das nur den Fehlerfall festhält, sichert nichts. Dortmund ist dabei, weil
  /// der Spieler des Profils dort spielt: Nur so ist im Bild zu sehen, dass
  /// die eigene Mannschaft hervorgehoben wird.
  const tabelle = <StandingRow>[
    StandingRow(
      rank: 1,
      team: TeamRef(id: 'fcb', name: 'FC Bayern München', shortName: 'FCB'),
      points: 12,
      played: 4,
      won: 4,
      draw: 0,
      lost: 0,
      goalsFor: 14,
      goalsAgainst: 3,
    ),
    StandingRow(
      rank: 2,
      team: TeamRef(id: 'bvb', name: club, shortName: 'BVB'),
      points: 10,
      played: 4,
      won: 3,
      draw: 1,
      lost: 0,
      goalsFor: 9,
      goalsAgainst: 4,
    ),
    StandingRow(
      rank: 3,
      team: TeamRef(id: 'sge', name: 'Eintracht Frankfurt', shortName: 'SGE'),
      points: 7,
      played: 4,
      won: 2,
      draw: 1,
      lost: 1,
      goalsFor: 8,
      goalsAgainst: 6,
    ),
  ];
  final held = _p('p1', 'Nico Schlotterbeck', PlayerPosition.def, club);
  final pool = [
    held,
    _p('p2', 'Gregor Kobel', PlayerPosition.gk, club),
    _p('p3', 'Julian Brandt', PlayerPosition.mid, club),
    _p('p4', 'Serhou Guirassy', PlayerPosition.fwd, club),
    // Vier, die in keiner der Prognosen stehen — sonst wäre die Liste
    // „Nicht in der Startelf" leer, und genau die soll das Bild zeigen.
    _p('p5', 'Alexander Meyer', PlayerPosition.gk, club),
    _p('p6', 'Yan Couto', PlayerPosition.def, club),
    _p('p7', 'Emre Can', PlayerPosition.mid, club),
    _p('p8', 'Marcel Sabitzer', PlayerPosition.mid, club),
    _p('p9', 'Jamal Musiala', PlayerPosition.mid, 'FC Bayern München'),
  ];

  final saison = <int, Map<String, PlayerMatchStats>>{
    1: {
      'p1': const PlayerMatchStats(
        minutes: 90,
        played: true,
        cleanSheet: true,
        tacklesWon: 4,
      ),
    },
    2: {
      'p1': const PlayerMatchStats(
        minutes: 74,
        played: true,
        goalsConceded: 3,
        yellow: 1,
      ),
      // Damit unter dem Feld Zahlen stehen: Wer zuletzt wie lange spielte,
      // ordnet die Liste — und ein Neunzig-Minuten-Mann, den die Prognose
      // vergisst, steht damit oben.
      'p6': const PlayerMatchStats(minutes: 90, played: true),
      'p7': const PlayerMatchStats(minutes: 63, played: true),
      'p8': const PlayerMatchStats(minutes: 8, played: true),
    },
    3: {'p1': const PlayerMatchStats()},
  };

  final spiele = [
    for (var r = 1; r <= 3; r++)
      Fixture(
        id: 'sportmonks:$r',
        leagueId: 'bundesliga',
        season: 2026,
        round: r,
        roundName: 'Spieltag $r',
        kickoff: DateTime(2026, 8, 14 + r * 7, 15, 30),
        home: r.isOdd
            ? const TeamRef(id: 'bvb', name: club, shortName: 'BVB')
            : const TeamRef(
                id: 'fcb',
                name: 'FC Bayern München',
                shortName: 'FCB',
              ),
        away: r.isOdd
            ? const TeamRef(
                id: 'fcb',
                name: 'FC Bayern München',
                shortName: 'FCB',
              )
            : const TeamRef(id: 'bvb', name: club, shortName: 'BVB'),
        status: r < 3 ? FixtureStatus.finished : FixtureStatus.scheduled,
        homeScore: r < 3 ? 2 : null,
        awayScore: r < 3 ? 1 : null,
      ),
  ];

  // Die voraussichtliche Elf fuer Spieltag 3 — eine vollstaendige 4-2-3-1 mit
  // Rasterplaetzen, denn erst an elf Spielern sieht man, ob die Formation
  // steht. Der Held (p1) ist ein Innenverteidiger und wird hervorgehoben.
  final prognose = PrognoseElf(
    club: club,
    formation: '4-2-3-1',
    stand: DateTime(2026, 8, 29, 11, 20),
    elf: [
      const PrognoseSpieler(
        playerId: 'p2',
        name: 'Gregor Kobel',
        nummer: 1,
        formationsPosition: 1,
        reihe: 1,
        spalte: 1,
      ),
      const PrognoseSpieler(
        playerId: 'sm:d1',
        name: 'Julian Ryerson',
        nummer: 26,
        formationsPosition: 2,
        reihe: 2,
        spalte: 1,
      ),
      const PrognoseSpieler(
        playerId: 'p1',
        name: 'Nico Schlotterbeck',
        nummer: 4,
        formationsPosition: 3,
        reihe: 2,
        spalte: 2,
      ),
      const PrognoseSpieler(
        playerId: 'sm:d3',
        name: 'Waldemar Anton',
        nummer: 3,
        formationsPosition: 4,
        reihe: 2,
        spalte: 3,
      ),
      const PrognoseSpieler(
        playerId: 'sm:d4',
        name: 'Daniel Svensson',
        nummer: 24,
        formationsPosition: 5,
        reihe: 2,
        spalte: 4,
      ),
      const PrognoseSpieler(
        playerId: 'sm:m1',
        name: 'Jobe Bellingham',
        nummer: 7,
        formationsPosition: 6,
        reihe: 3,
        spalte: 1,
      ),
      const PrognoseSpieler(
        playerId: 'sm:m2',
        name: 'Felix Nmecha',
        nummer: 8,
        formationsPosition: 7,
        reihe: 3,
        spalte: 2,
      ),
      const PrognoseSpieler(
        playerId: 'p3',
        name: 'Julian Brandt',
        nummer: 19,
        formationsPosition: 8,
        reihe: 4,
        spalte: 1,
      ),
      const PrognoseSpieler(
        playerId: 'sm:m4',
        name: 'Karim Adeyemi',
        nummer: 27,
        formationsPosition: 9,
        reihe: 4,
        spalte: 2,
      ),
      const PrognoseSpieler(
        playerId: 'sm:m5',
        name: 'Maximilian Beier',
        nummer: 14,
        formationsPosition: 10,
        reihe: 4,
        spalte: 3,
      ),
      const PrognoseSpieler(
        playerId: 'p4',
        name: 'Serhou Guirassy',
        nummer: 9,
        formationsPosition: 11,
        reihe: 5,
        spalte: 1,
      ),
    ],
  );

  Widget rahmen(
    Widget kind, {
    PrognoseElf? elf,
    List<Fixture>? spielplan,
    PlayerAbsence? ausfall,
    Map<String, PlayerAbsence>? ausfaelle,
    // Prognose je Spieltag. Braucht der Fall „Elf der Vorwoche": Fuer
    // den kommenden Spieltag gibt es keine, fuer den gelaufenen die
    // gemeldete — genau aus diesem Unterschied entsteht die
    // Fortschreibung.
    PrognoseElf? Function(int runde)? elfJeRunde,
    List<FantasyManager> managers = const [],
  }) => ProviderScope(
    overrides: [
      prognoseElfProvider.overrideWith(
        (ref, k) async => elfJeRunde == null ? elf : elfJeRunde(k.runde),
      ),
      // **Ein Ausfall im Bild.** Sonst sieht man weder das Symbol an der
      // Kachel noch den Grund im Profil — und beides ist der Punkt.
      absencesProvider.overrideWith(
        (ref) => Stream.value(
          ausfaelle ??
              {
                'p1':
                    ausfall ??
                    PlayerAbsence(
                      playerId: 'p1',
                      gesperrt: false,
                      grundQuelle: 'Hamstring Injury',
                      seit: DateTime(2026, 8, 24),
                      // Mit Rückkehrdatum, damit die Zeile im Bild steht.
                      // Die Quelle füllt es nur bei jedem fünften Ausfall.
                      bis: DateTime(2026, 9, 30),
                      spieleVerpasst: 2,
                    ),
              },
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
      seasonStatsProvider.overrideWith((ref) async => saison),
      leagueRosterProvider.overrideWith(
        (ref, id) => Stream.value([
          RosterEntry(managerId: 'ich', playerId: 'p1', acquiredVia: 'draft'),
        ]),
      ),
      fantasyManagersProvider.overrideWith((ref, id) => Stream.value(managers)),
      fantasySeasonFixturesProvider.overrideWith(
        (ref) async => spielplan ?? spiele,
      ),
      // **Der Tabellen-Reiter braucht eine Tabelle.** Ohne diese beiden
      // Quellen zeigt er „Tabelle konnte nicht geladen werden" — ein
      // Vergleichsbild, das nur den Fehlerfall festhält, sichert nichts.
      // `liveLeagueTableProvider` rechnet aus beiden: Standings plus
      // Spielplan, damit laufende Spiele überlagert werden.
      leagueTableProvider.overrideWith((ref, id) async => tabelle),
      leagueSeasonFixturesProvider.overrideWith(
        (ref, id) async => spielplan ?? spiele,
      ),
      // Für den Pick-up-Knopf im Profil eines freien Spielers.
      waiverPlayersProvider.overrideWith(
        (ref, id) => Stream.value(const <String>{}),
      ),
      myWaiverClaimsProvider.overrideWith(
        (ref, id) => Stream.value(const <WaiverClaim>[]),
      ),
    ],
    child: MaterialApp(theme: buildAppTheme(), home: kind),
  );

  testWidgets('Vorschau: Spielerprofil', (tester) async {
    final vorher = AppConfig.supabaseInitialized;
    AppConfig.supabaseInitialized = true;
    addTearDown(() => AppConfig.supabaseInitialized = vorher);

    tester.view.physicalSize = const Size(402 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      rahmen(
        elf: prognose,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPlayerProfile(
                context,
                league: liga,
                player: held,
                clubIcon: null,
                isMine: true,
                // Feste Uhr: Die Rückkehrzeile rechnet gegen heute, sonst wäre
                // das Bild morgen ein anderes.
                jetzt: DateTime(2026, 9, 7, 12),
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('öffnen'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/spielerprofil_leistung.png'),
    );

    // **Die voraussichtliche Aufstellung.** Der Reiter, wegen dem man das
    // Profil vor dem Aufstellen ueberhaupt oeffnet.
    await tester.tap(find.text('Elf'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/spielerprofil_aufstellung.png'),
    );

    // Spielplan und Tabelle — die beiden Reiter, die es ohne den Wegfall der
    // Vereinsseite gar nicht bräuchte.
    await tester.tap(find.text('Spiele'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/spielerprofil_spielplan.png'),
    );

    // **Tabelle statt Kader** (Ansage vom 19.09.2026): Wo der Verein des
    // Spielers steht, sucht man im Profil eher als die Liste seiner
    // Mitspieler. Es ist dieselbe Tabelle wie auf der Vereinsseite —
    // `LigaTabelle`, ein Widget für beide Schirme.
    await tester.tap(find.text('Tabelle'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/spielerprofil_tabelle.png'),
    );

    await tester.tap(find.text('Leistung'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    // Ein Spieltag mit gemischter Bilanz: 74 Minuten, drei Gegentore, Gelb.
    // Genau da sagt die Punktzahl allein nichts.
    await tester.tap(find.text('2.'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await expectLater(
      find.byType(BottomSheet).last,
      matchesGoldenFile('goldens/spielerprofil_aufschluesselung.png'),
    );
  });

  testWidgets('Vorschau: verletzt ausgewechselt, Rückkehr unbekannt', (
    tester,
  ) async {
    // **Der gemeldete Fall.** Filippo Mane ging am 2. Spieltag in der 32.
    // Minute verletzt vom Platz; die Ausfallliste der Quelle kannte ihn nicht.
    // Zwei Dinge müssen hier im Bild stehen und sich unterscheiden lassen:
    // dass es eine **Beobachtung** ist („Vermutlich verletzt“), und dass
    // niemand weiß, wann er wiederkommt.
    final vorher = AppConfig.supabaseInitialized;
    AppConfig.supabaseInitialized = true;
    addTearDown(() => AppConfig.supabaseInitialized = vorher);

    tester.view.physicalSize = const Size(402 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      rahmen(
        elf: prognose,
        ausfall: PlayerAbsence.fromJson(const {
          'player_id': 'p1',
          'kategorie': 'injury',
          'grund_quelle': 'Substituted Off Injured',
          'quelle': 'ausgewechselt',
          'seit': '2026-09-05',
          'runde': 2,
          'minute': 32,
        }),
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPlayerProfile(
                context,
                league: liga,
                player: held,
                clubIcon: null,
                isMine: true,
                jetzt: DateTime(2026, 9, 7, 12),
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('öffnen'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    // Messungen neben dem Bild: Ein Golden zeigt, wie es aussieht, nicht, dass
    // es stimmt.
    expect(find.textContaining('Vermutlich verletzt'), findsOneWidget);
    expect(find.textContaining('in der 32. Minute'), findsOneWidget);
    expect(find.text('Rückkehr unbekannt'), findsOneWidget);

    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/spielerprofil_ausgewechselt.png'),
    );
  });

  testWidgets('Vorschau: Spielerprofil ohne Prognose', (tester) async {
    // **Der Zustand, den es die meiste Woche gibt.** Sportmonks liefert die
    // Elf erst ein bis zwei Tage vor Anpfiff; zwischen Abpfiff und naechster
    // Prognose liegen mehrere Tage. Eine leere Liste saehe hier aus wie
    // „keiner spielt" — deshalb hat der Zustand ein eigenes Bild.
    final vorher = AppConfig.supabaseInitialized;
    AppConfig.supabaseInitialized = true;
    addTearDown(() => AppConfig.supabaseInitialized = vorher);

    tester.view.physicalSize = const Size(402 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      rahmen(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPlayerProfile(
                context,
                league: liga,
                player: held,
                clubIcon: null,
                isMine: true,
                jetzt: _festeUhr,
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('öffnen'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(find.text('Elf'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/spielerprofil_ohne_prognose.png'),
    );
  });

  testWidgets('Vorschau: Elf der Vorwoche, Ausfall ersetzt', (tester) async {
    // **Der Zustand, der die Luecke schliesst.** Zwischen Abpfiff und
    // Prognose lagen drei bis fuenf Tage ohne jede Auskunft; jetzt steht dort
    // die zuletzt gemeldete Elf, Ausfaelle durch den nominellen Ersatz
    // getauscht. Julian Brandt (p3) faellt aus, Emre Can (p7) rueckt auf
    // seinen Platz — er hat von den freien Mittelfeldspielern die meisten
    // Minuten.
    final vorher = AppConfig.supabaseInitialized;
    AppConfig.supabaseInitialized = true;
    addTearDown(() => AppConfig.supabaseInitialized = vorher);

    tester.view.physicalSize = const Size(402 * 3, 860 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final gemeldet = PrognoseElf(
      club: prognose.club,
      elf: prognose.elf,
      formation: prognose.formation,
      stand: prognose.stand,
      bestaetigt: true,
    );

    await tester.pumpWidget(
      rahmen(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPlayerProfile(
                context,
                league: liga,
                player: held,
                clubIcon: null,
                isMine: true,
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
        // Spieltag 3 hat keine Prognose, Spieltag 2 die gemeldete Elf.
        elfJeRunde: (runde) => runde == 2 ? gemeldet : null,
        ausfaelle: {
          'p3': PlayerAbsence(
            playerId: 'p3',
            gesperrt: false,
            grundQuelle: 'Hamstring Injury',
            seit: DateTime(2026, 9, 7),
          ),
        },
      ),
    );
    await tester.tap(find.text('öffnen'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(find.text('Elf'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    // **Zusicherungen neben dem Bild.** Ein Golden zeigt, wie es aussah, nicht
    // dass die Regel greift: Der Ausgefallene darf nicht mehr auf dem Feld
    // stehen, sein Ersatz schon, und der Hinweis muss sagen, woher die Elf
    // kommt.
    expect(find.text('Elf des 2. Spieltags'), findsOneWidget);
    expect(find.text('J. BRANDT'), findsNothing);
    expect(find.text('E. CAN'), findsOneWidget);

    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/spielerprofil_vorwoche.png'),
    );
  });

  testWidgets('Vorschau: Spielerprofil nicht in der Elf', (tester) async {
    // **Der Fall, der etwas von einem will.** Steht der eigene Spieler nicht
    // in der voraussichtlichen Elf, muss die Aufstellung geaendert werden —
    // deshalb traegt nur dieser Zustand Farbe, nicht der ruhige Normalfall.
    final vorher = AppConfig.supabaseInitialized;
    AppConfig.supabaseInitialized = true;
    addTearDown(() => AppConfig.supabaseInitialized = vorher);

    tester.view.physicalSize = const Size(402 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final ohneIhn = PrognoseElf(
      club: club,
      formation: '4-2-3-1',
      elf: [
        for (final s in prognose.elf)
          if (s.playerId != held.id) s,
      ],
    );

    await tester.pumpWidget(
      rahmen(
        elf: ohneIhn,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPlayerProfile(
                context,
                league: liga,
                player: held,
                clubIcon: null,
                isMine: true,
                // **Feste Uhr.** Der Standard-Ausfall trägt ein Rückkehrdatum,
                // und die Zeile darunter rechnet „in N Tagen" gegen heute —
                // ohne gestellte Uhr war dieses Bild jeden Tag ein anderes
                // (gemessen: 0,08 %, genau die Ziffern).
                jetzt: _festeUhr,
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('öffnen'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(find.text('Elf'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/spielerprofil_nicht_in_elf.png'),
    );
  });

  testWidgets('Vorschau: gemeldete Aufstellung, wer sonst da ist', (
    tester,
  ) async {
    // Zwei Dinge in einem Bild.
    //
    // **Unter dem Feld steht, wer nicht in der Startelf steht** — der Kader
    // des Vereins aus unserem Pool, nicht die gemeldete Ersatzbank. Die wäre
    // die kleinere Auskunft: neun Namen, erst kurz vor Anpfiff, und wer gar
    // nicht im Spieltagskader steht, fehlte darin ganz.
    //
    // **Und das Urteil kennt „Auf der Bank"** (Migration 0118): Sobald der
    // Verein gemeldet hat, fällt das „voraussichtlich" weg, und draußen zu
    // sitzen ist etwas anderes als nicht dabei zu sein — er kann
    // eingewechselt werden.
    final vorher = AppConfig.supabaseInitialized;
    AppConfig.supabaseInitialized = true;
    addTearDown(() => AppConfig.supabaseInitialized = vorher);

    tester.view.physicalSize = const Size(402 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final gemeldet = PrognoseElf(
      club: club,
      formation: '4-2-3-1',
      stand: DateTime(2026, 9, 5, 14, 30),
      bestaetigt: true,
      elf: [
        for (final s in prognose.elf)
          if (s.playerId != held.id) s,
      ],
      bank: const [
        // Der Held sitzt draussen — deshalb ist er im Bild hervorgehoben.
        PrognoseSpieler(
          playerId: 'p1',
          name: 'Nico Schlotterbeck',
          nummer: 4,
          formationsPosition: 12,
          bank: true,
        ),
        PrognoseSpieler(
          playerId: 'sm:b1',
          name: 'Alexander Meyer',
          nummer: 33,
          formationsPosition: 13,
          bank: true,
        ),
        PrognoseSpieler(
          playerId: 'sm:b2',
          name: 'Emre Can',
          nummer: 23,
          formationsPosition: 14,
          bank: true,
        ),
        PrognoseSpieler(
          playerId: 'sm:b3',
          name: 'Yan Couto',
          nummer: 2,
          formationsPosition: 15,
          bank: true,
        ),
        PrognoseSpieler(
          playerId: 'sm:b4',
          name: 'Marcel Sabitzer',
          nummer: 20,
          formationsPosition: 16,
          bank: true,
        ),
      ],
    );

    await tester.pumpWidget(
      rahmen(
        elf: gemeldet,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPlayerProfile(
                context,
                league: liga,
                player: held,
                clubIcon: null,
                isMine: true,
                jetzt: _festeUhr,
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('öffnen'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(find.text('Elf'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(
      find.text('Auf der Bank'),
      findsOneWidget,
      reason: 'Gemeldet und draussen ist nicht dasselbe wie „nicht dabei"',
    );

    // Die Liste steht unter dem Feld — ohne Scrollen waere sie ausserhalb des
    // Bildes, und genau sie ist hier der Gegenstand.
    await tester.drag(find.byType(ListView).last, const Offset(0, -260));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Nicht in der Startelf'), findsOneWidget);
    expect(find.text('Minuten zuletzt'), findsOneWidget);
    expect(
      find.text('63'),
      findsOneWidget,
      reason: 'Neben dem Namen stehen die Minuten aus dem letzten Spiel',
    );
    // Ein Ersatzspieler, der auf keiner gemeldeten Bank steht, gehoert
    // trotzdem in die Liste — das ist der ganze Unterschied.
    expect(find.text('YAN COUTO'), findsOneWidget);
    expect(find.text('MARCEL SABITZER'), findsOneWidget);
    // Wer in der Elf steht, steht nicht darunter.
    expect(find.text('JULIAN BRANDT'), findsNothing);

    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/spielerprofil_uebrige.png'),
    );
  });

  testWidgets('Vorschau: freier Spieler mit Pick-up', (tester) async {
    // **Der Fall, den es bisher nicht gab.** Das Profil eines freien Spielers
    // endete ohne jede Aktion: Man sah, dass er frei ist, und musste zurück in
    // die Free Agency, um ihn zu holen.
    final vorher = AppConfig.supabaseInitialized;
    AppConfig.supabaseInitialized = true;
    addTearDown(() => AppConfig.supabaseInitialized = vorher);

    tester.view.physicalSize = const Size(402 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      rahmen(
        elf: prognose,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPlayerProfile(
                context,
                league: liga,
                player: held,
                clubIcon: null,
                // Frei: gehört niemandem, also weder „Traden" noch „Droppen".
                isMine: false,
                // **Feste Uhr, vor dem dritten Spieltag der Vorschau.** Ohne sie
                // hängt das Bild am Kalender: Am 04.09.2026 war dessen Anpfiff
                // erreicht, der Spieler rutschte auf den Waiver, und aus
                // „Holen" wurde „Antrag" — ohne dass jemand Code angefasst
                // hätte.
                jetzt: DateTime(2026, 9, 2, 12),
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('öffnen'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(
      find.text('Holen'),
      findsOneWidget,
      reason: 'Ein freier Spieler muss von hier aus zu holen sein',
    );

    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/spielerprofil_frei.png'),
    );
  });

  testWidgets('Vorschau: Spieltag gelaufen, Aufstellung bleibt stehen', (
    tester,
  ) async {
    // **Bis zum Ende des Spieltags bleibt die Elf des Spieltags stehen**
    // (auf Ansage, 05.09.2026). Vorher sprang die Anzeige nach dem Abpfiff
    // sofort auf den nächsten Spieltag — und für den gibt es Tage vorher
    // keine Prognose, also stand hier „Noch keine Aufstellung", obwohl die
    // gerade gespielte Elf verfügbar war.
    //
    // Der Spielplan hier: Das Spiel des Vereins in Runde 3 ist **abgepfiffen**,
    // eine andere Partie derselben Runde steht noch aus. Die Runde läuft also,
    // und genau dann muss sein gespieltes Spiel stehen bleiben.
    final vorher = AppConfig.supabaseInitialized;
    AppConfig.supabaseInitialized = true;
    addTearDown(() => AppConfig.supabaseInitialized = vorher);

    tester.view.physicalSize = const Size(402 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final laufenderSpieltag = [
      for (final f in spiele)
        if (f.round < 3)
          f
        else
          Fixture(
            id: f.id,
            leagueId: f.leagueId,
            season: f.season,
            round: f.round,
            roundName: f.roundName,
            kickoff: f.kickoff,
            home: f.home,
            away: f.away,
            status: FixtureStatus.finished,
            homeScore: 2,
            awayScore: 1,
          ),
      // Eine offene Partie derselben Runde — ohne sie wäre der Spieltag vorbei
      // und die Anzeige dürfte weiterrücken.
      Fixture(
        id: 'sportmonks:offen',
        leagueId: 'bundesliga',
        season: 2026,
        round: 3,
        roundName: 'Spieltag 3',
        kickoff: DateTime(2026, 9, 6, 17, 30),
        home: const TeamRef(
          id: 'sge',
          name: 'Eintracht Frankfurt',
          shortName: 'SGE',
        ),
        away: const TeamRef(id: 'rbl', name: 'RB Leipzig', shortName: 'RBL'),
        status: FixtureStatus.scheduled,
      ),
    ];

    await tester.pumpWidget(
      rahmen(
        elf: prognose,
        spielplan: laufenderSpieltag,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPlayerProfile(
                context,
                league: liga,
                player: held,
                clubIcon: null,
                isMine: true,
                jetzt: _festeUhr,
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('öffnen'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(find.text('Elf'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    // Die Elf des gelaufenen Spieltags steht da — nicht der Leerzustand.
    expect(
      find.text('Noch keine Aufstellung'),
      findsNothing,
      reason: 'die Elf des Spieltags ist verfügbar und bleibt stehen',
    );
    expect(find.textContaining('N. SCHLOTTERBECK'), findsWidgets);
    // **Über einem Spiel von gestern steht kein „voraussichtlich".**
    expect(find.textContaining('Voraussichtlich'), findsNothing);
    expect(find.text('In der Startelf'), findsOneWidget);

    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/spielerprofil_spieltag_gelaufen.png'),
    );
  });

  testWidgets('„Traden" führt auf den normalen Auswahlschirm', (tester) async {
    // **Ein Golden zeigt nicht, wohin ein Knopf führt.** Deshalb eine
    // Zusicherung statt eines Bildes.
    //
    // Vorher öffnete „Traden" im Profil eines eigenen Spielers einen eigenen
    // `SimpleDialog` mit Avataren und Namen — gemeldet als „ich habe nur den
    // Screen mit allen Teilnehmern und nicht den normalen Auswahlscreen von
    // den Trades". Mit wem man tauscht, entscheidet man an den Kadern, und
    // die stellt `TradePartnerScreen` nebeneinander.
    final vorher = AppConfig.supabaseInitialized;
    AppConfig.supabaseInitialized = true;
    addTearDown(() => AppConfig.supabaseInitialized = vorher);

    tester.view.physicalSize = const Size(402 * 3, 900 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      rahmen(
        elf: prognose,
        // **Ohne Gegenüber gibt es nichts zu tauschen.** Mit leerer
        // Managerliste bricht „Traden" mit „Keine anderen Manager in der Liga"
        // ab — der Test hätte dann die Kulisse geprüft, nicht den Weg.
        managers: const [
          FantasyManager(userId: 'ich', username: 'SFV03'),
          FantasyManager(userId: 'du', username: 'Lewin9'),
        ],
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPlayerProfile(
                context,
                league: liga,
                player: held,
                clubIcon: null,
                isMine: true,
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('öffnen'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.text('Traden'), findsOneWidget);
    await tester.tap(find.text('Traden'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(
      find.byType(TradePartnerScreen),
      findsOneWidget,
      reason: 'derselbe Schirm wie über den Trades-Einstieg',
    );
    // Der Dialog von früher darf nicht mehr auftauchen.
    expect(find.text('Mit wem traden?'), findsNothing);
  });
}

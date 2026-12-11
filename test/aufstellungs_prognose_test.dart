import 'package:flutter_test/flutter_test.dart';
import 'package:matchup/core/models/models.dart';
import 'package:matchup/features/fantasy/logic/aufstellungs_prognose.dart';

/// Der Umschaltzeitpunkt der Aufstellungsprognose.
///
/// Jeder Fall hier ist eine Entscheidung, die man beim Bauen falsch treffen
/// kann — allen voran die naheliegende „nimm das nächste Spiel des Vereins".
Fixture _f(int runde, String heim, String gast, FixtureStatus st, DateTime k) =>
    Fixture(
      id: 'sportmonks:$runde-$heim',
      leagueId: 'bundesliga',
      season: 2026,
      round: runde,
      roundName: 'Spieltag $runde',
      kickoff: k,
      home: TeamRef(id: heim, name: heim, shortName: heim),
      away: TeamRef(id: gast, name: gast, shortName: gast),
      status: st,
    );

void main() {
  const bvb = 'Borussia Dortmund';
  const hsv = 'Hamburger SV';
  const fcb = 'FC Bayern München';
  const s04 = 'Schalke 04';

  // Spieltag 1: BVB spielt Freitag, das letzte Spiel steigt Sonntag.
  List<Fixture> saison({
    required FixtureStatus bvbSpiel1,
    required FixtureStatus letztesSpiel1,
  }) => [
    _f(1, bvb, hsv, bvbSpiel1, DateTime(2026, 8, 28, 20, 30)),
    _f(1, fcb, s04, letztesSpiel1, DateTime(2026, 8, 30, 17, 30)),
    _f(2, s04, bvb, FixtureStatus.scheduled, DateTime(2026, 9, 5, 15, 30)),
    _f(2, hsv, fcb, FixtureStatus.scheduled, DateTime(2026, 9, 5, 15, 30)),
  ];

  test('vor dem Spieltag: das eigene Spiel dieses Spieltags', () {
    final s = saison(
      bvbSpiel1: FixtureStatus.scheduled,
      letztesSpiel1: FixtureStatus.scheduled,
    );
    expect(spielFuerPrognose(s, bvb)?.round, 1);
  });

  test('eigenes Spiel gelaufen, Spieltag laeuft noch: es bleibt stehen', () {
    // **Umgedreht am 05.09.2026**, auf Ansage: „Bis zum Ende des Spieltags
    // möchte ich die Aufstellung des Spieltags sehen."
    //
    // Vorher sprang die Anzeige nach dem Abpfiff sofort auf Spieltag 2 — und
    // dort gibt es Tage vorher keine Prognose, also stand im Profil „Noch
    // keine Aufstellung", obwohl die Elf, die gerade gespielt hatte,
    // verfügbar war. Die alte Begründung („für ein gespieltes Spiel ist
    // nichts mehr zu entscheiden") stammt aus der Zeit, als es zu einem
    // abgepfiffenen Spiel nichts zu zeigen gab; seit Migration 0118 steht
    // dort die gemeldete Aufstellung samt Bank.
    final s = saison(
      bvbSpiel1: FixtureStatus.finished,
      letztesSpiel1: FixtureStatus.scheduled,
    );
    expect(spielFuerPrognose(s, bvb)?.round, 1);
  });

  test('eigenes Spiel steht noch aus: nicht auf den naechsten Spieltag', () {
    // **Der Kern der Regel.** Solange das eigene Spiel des laufenden
    // Spieltags noch aussteht, darf nichts vorgreifen — auch nicht, wenn
    // andere Partien der Runde schon gelaufen sind.
    final s = saison(
      bvbSpiel1: FixtureStatus.scheduled,
      letztesSpiel1: FixtureStatus.finished,
    );
    expect(spielFuerPrognose(s, bvb)?.round, 1);
  });

  test('nach dem Abpfiff des letzten Spiels: Spieltag 2', () {
    final s = saison(
      bvbSpiel1: FixtureStatus.finished,
      letztesSpiel1: FixtureStatus.finished,
    );
    expect(spielFuerPrognose(s, bvb)?.round, 2);
  });

  test('ein laufendes Spiel haelt den Spieltag offen', () {
    final s = saison(
      bvbSpiel1: FixtureStatus.finished,
      letztesSpiel1: FixtureStatus.live,
    );
    expect(aktiveRunde(s), 1);
  });

  test('spielfrei in der aktiven Runde: das naechste eigene Spiel', () {
    // Der Verein hat in Runde 1 keine Ansetzung. Ohne Rueckfall staende das
    // Profil ohne Auskunft da, obwohl es eine gibt.
    final s = [
      _f(1, fcb, s04, FixtureStatus.scheduled, DateTime(2026, 8, 30, 17, 30)),
      _f(2, s04, bvb, FixtureStatus.scheduled, DateTime(2026, 9, 5, 15, 30)),
    ];
    expect(spielFuerPrognose(s, bvb)?.round, 2);
  });

  test('Saison durch: kein Spiel', () {
    final s = [
      _f(1, bvb, hsv, FixtureStatus.finished, DateTime(2026, 8, 28, 20, 30)),
    ];
    expect(spielFuerPrognose(s, bvb), isNull);
  });

  _parsen();

  group('Die Elf in Reihen', () {
    PrognoseSpieler sp(String id, int fp, {int? r, int? c}) => PrognoseSpieler(
      playerId: id,
      name: id,
      formationsPosition: fp,
      reihe: r,
      spalte: c,
    );

    test('aus dem Raster von Sportmonks', () {
      // 4-2-3-1: Reihe 1 Torwart, dann 4, 2, 3, 1.
      final elf = PrognoseElf(
        club: 'x',
        formation: '4-2-3-1',
        elf: [
          sp('tw', 1, r: 1, c: 1),
          for (var i = 0; i < 4; i++) sp('abw$i', 2 + i, r: 2, c: i + 1),
          for (var i = 0; i < 2; i++) sp('sechs$i', 6 + i, r: 3, c: i + 1),
          for (var i = 0; i < 3; i++) sp('zehn$i', 8 + i, r: 4, c: i + 1),
          sp('st', 11, r: 5, c: 1),
        ],
      );
      expect(elf.reihen.map((r) => r.length).toList(), [1, 4, 2, 3, 1]);
      // Innerhalb der Reihe nach Spalte, nicht nach Eingangsreihenfolge.
      expect(elf.reihen[1].map((s) => s.playerId).toList(), [
        'abw0',
        'abw1',
        'abw2',
        'abw3',
      ]);
    });

    test('ohne Raster: nach der Formationszeichenkette geschnitten', () {
      final elf = PrognoseElf(
        club: 'x',
        formation: '3-4-3',
        elf: [for (var i = 1; i <= 11; i++) sp('p$i', i)],
      );
      expect(elf.reihen.map((r) => r.length).toList(), [1, 3, 4, 3]);
    });

    test('ohne Raster und ohne Formation: eine Reihe, keiner faellt weg', () {
      final elf = PrognoseElf(
        club: 'x',
        elf: [for (var i = 1; i <= 11; i++) sp('p$i', i)],
      );
      expect(elf.reihen.length, 1);
      expect(elf.reihen.first.length, 11);
    });

    test('eine Formation, die nicht aufgeht, verliert niemanden', () {
      // Sportmonks meldet eine Formation, die nicht zu elf Spielern passt —
      // dann ist die Darstellung schief, aber niemand verschwindet.
      final elf = PrognoseElf(
        club: 'x',
        formation: '4-4-1',
        elf: [for (var i = 1; i <= 11; i++) sp('p$i', i)],
      );
      final gesamt = elf.reihen.fold<int>(0, (n, r) => n + r.length);
      expect(gesamt, 11);
    });
  });

  test('letztes gespieltes Spiel ist das juengste beendete', () {
    final s = [
      _f(1, bvb, hsv, FixtureStatus.finished, DateTime(2026, 8, 28, 20, 30)),
      _f(2, s04, bvb, FixtureStatus.finished, DateTime(2026, 9, 5, 15, 30)),
      _f(3, bvb, fcb, FixtureStatus.scheduled, DateTime(2026, 9, 12, 15, 30)),
    ];
    expect(letztesGespieltes(s, bvb)?.round, 2);
  });
}

/// Das Lesen der Serverantwort — die Stelle, an der ein falscher Typ erst auf
/// dem Gerät auffällt, und zwar als leerer Reiter statt als Fehler.
///
/// Die Zeilen sind **echt**: am 29.08.2026 aus `predicted_lineups_v`
/// abgerufen (Borussia Dortmund gegen Hamburger SV).
void _parsen() {
  group('Antwort der Sicht predicted_lineups_v lesen', () {
    final echt = <Map<String, dynamic>>[
      {
        'fixture_id': 'sportmonks:19735196',
        'season': 2026,
        'round': 1,
        'kickoff': '2026-08-29T16:30:00+00:00',
        'home_name': 'Borussia Dortmund',
        'away_name': 'Hamburger SV',
        'club': 'Borussia Dortmund',
        'player_id': 'sportmonks:6306127',
        'player_name': 'Felix Nmecha',
        'jersey_number': 8,
        'formation_position': 7,
        'formation': '3-4-2-1',
        'updated_at': '2026-08-29T13:07:44.807+00:00',
      },
      {
        'fixture_id': 'sportmonks:19735196',
        'season': 2026,
        'round': 1,
        'kickoff': '2026-08-29T16:30:00+00:00',
        'home_name': 'Borussia Dortmund',
        'away_name': 'Hamburger SV',
        'club': 'Borussia Dortmund',
        'player_id': 'sportmonks:37341741',
        'player_name': 'Gregor Kobel',
        'jersey_number': 1,
        'formation_position': 1,
        'formation': '3-4-2-1',
        'updated_at': '2026-08-29T13:07:44.807+00:00',
      },
    ];

    test('liest Nummer, Position und Formation', () {
      final elf = PrognoseElf.ausZeilen('Borussia Dortmund', echt)!;
      expect(elf.formation, '3-4-2-1');
      expect(elf.elf.length, 2);
      // Sortiert nach Formationsposition, nicht nach Reihenfolge der Antwort:
      // der Torwart steht vorn.
      expect(elf.elf.first.name, 'Gregor Kobel');
      expect(elf.elf.first.nummer, 1);
      expect(elf.enthaelt('sportmonks:6306127'), isTrue);
      expect(elf.enthaelt('sportmonks:99999'), isFalse);
      expect(elf.stand, isNotNull);
    });

    test('leere Antwort heisst keine Prognose, nicht leere Elf', () {
      // Der Unterschied, an dem es haengt: `null` laesst die Oberflaeche
      // erklaeren, warum nichts dasteht. Eine leere Liste saehe aus wie
      // „keiner spielt".
      expect(PrognoseElf.ausZeilen('Borussia Dortmund', const []), isNull);
    });

    test('fehlende Felder werfen nicht', () {
      // Ein Spieler ohne Rueckennummer oder Formationsposition kommt vor;
      // er darf die ganze Elf nicht mitreissen.
      final duenn = <Map<String, dynamic>>[
        {
          'player_id': 'sportmonks:1',
          'player_name': null,
          'jersey_number': null,
          'formation_position': null,
          'formation': null,
          'updated_at': null,
        },
      ];
      final elf = PrognoseElf.ausZeilen('Borussia Dortmund', duenn)!;
      expect(elf.elf.single.name, '');
      expect(elf.elf.single.nummer, isNull);
      expect(elf.formation, isNull);
      expect(elf.stand, isNull);
    });
  });
}

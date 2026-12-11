import 'package:flutter_test/flutter_test.dart';
import 'package:matchup/features/fantasy/logic/fantasy_scoring_rules.dart';
import 'package:matchup/features/fantasy/models/fantasy_models.dart';

void main() {
  group('DraftPickTime', () {
    test('alle 11 Stufen vorhanden, Sekunden eindeutig', () {
      expect(DraftPickTime.values.length, 11);
      final seconds = DraftPickTime.values.map((t) => t.seconds).toSet();
      expect(seconds.length, 11);
    });

    test('fromSeconds findet Stufe, sonst Fallback 1 Minute', () {
      expect(DraftPickTime.fromSeconds(300), DraftPickTime.m5);
      expect(DraftPickTime.fromSeconds(86400), DraftPickTime.d1);
      expect(DraftPickTime.fromSeconds(999), DraftPickTime.m1);
    });

    test('Live-Einordnung: bis 10 Minuten live, danach slow', () {
      expect(DraftPickTime.m10.isLive, isTrue);
      expect(DraftPickTime.m30.isLive, isFalse);
      expect(DraftPickTime.d1.isLive, isFalse);
    });
  });

  group('FantasyPlayer Alter / U20', () {
    final cutoff = DateTime(2025, 8, 1); // ~1. Spieltag

    FantasyPlayer player(int birthYear) => FantasyPlayer(
      id: 'x',
      name: 'Test',
      position: PlayerPosition.mid,
      club: 'Test',
      birthDate: DateTime(birthYear, 1, 1),
      nationality: 'de',
    );

    test('Alter zum Stichtag', () {
      expect(player(2005).ageOn(cutoff), 20);
      expect(player(2006).ageOn(cutoff), 19);
    });

    test('U20 = jünger als 20 am Stichtag', () {
      expect(player(2006).isU20On(cutoff), isTrue); // 19
      expect(player(2005).isU20On(cutoff), isFalse); // 20
    });

    test('Geburtstag nach Stichtag zählt noch nicht', () {
      final p = FantasyPlayer(
        id: 'x',
        name: 'Test',
        position: PlayerPosition.fwd,
        club: 'Test',
        birthDate: DateTime(2005, 12, 31),
        nationality: 'de',
      );
      expect(p.ageOn(cutoff), 19);
      expect(p.isU20On(cutoff), isTrue);
    });
  });

  // **Bleibt, obwohl Dynasty weg ist.** `isRookieFor` und `isU20On` sind reine
  // Altersfunktionen am Spieler; sie behaupten nichts über eine Liga. Der
  // U20-Draft, der sie einmal gebraucht hat, existiert nicht mehr — die
  // Einordnung „ist das ein Rookie dieser Saison?" schon.
  group('isRookieFor (Rookie-Einordnung nach Alter)', () {
    FantasyPlayer player(int birthYear, {bool foreign = false}) =>
        FantasyPlayer(
          id: 'x',
          name: 'T',
          position: PlayerPosition.fwd,
          club: 'C',
          birthDate: DateTime(birthYear, 1, 1),
          nationality: 'de',
          isForeignNewcomer: foreign,
        );

    test('U20 zum 1. Spieltag ist Rookie', () {
      expect(player(2006).isRookieFor(2025), isTrue); // 19 -> U20
      expect(player(2005).isRookieFor(2025), isFalse); // 20 -> etabliert
    });

    test('Auslands-Neuzugang ist Rookie unabhängig vom Alter', () {
      expect(player(1995, foreign: true).isRookieFor(2025), isTrue);
    });

    test('etablierter Inländer ist kein Rookie', () {
      expect(player(1998).isRookieFor(2025), isFalse);
    });
  });

  group('Serialisierung', () {
    test('FantasyScoring JSON round-trip', () {
      final json = FantasyScoring.kickbaseStyle.toJson();
      final back = FantasyScoring.fromJson(json);
      expect(back.goalGk, 6);
      expect(back.redCard, -3);
    });

    test('RosterConfig: Kadergröße = Runden', () {
      const r = RosterConfig();
      expect(r.squadSize, 1 + 4 + 4 + 2 + 5);
      expect(r.starters, 11);
    });

    test('RosterConfig: flexible Formation (Spannen der Vorgabe)', () {
      const r = RosterConfig();
      // gültige Formationen
      expect(
        r.isValidFormation(gkCount: 1, defCount: 4, midCount: 4, fwdCount: 2),
        isTrue,
      );
      expect(
        r.isValidFormation(gkCount: 1, defCount: 3, midCount: 4, fwdCount: 3),
        isTrue,
      );
      expect(
        r.isValidFormation(gkCount: 1, defCount: 5, midCount: 4, fwdCount: 1),
        isTrue,
      );
      // zu wenige Abwehrspieler
      expect(
        r.isValidFormation(gkCount: 1, defCount: 2, midCount: 5, fwdCount: 3),
        isFalse,
      );
      // Vier Stürmer gehen — aber nur mit vier Abwehrspielern (0086).
      expect(
        r.isValidFormation(gkCount: 1, defCount: 4, midCount: 2, fwdCount: 4),
        isTrue,
      );
      expect(
        r.isValidFormation(gkCount: 1, defCount: 3, midCount: 3, fwdCount: 4),
        isFalse,
      );
      // Fünf sind weiterhin zu viele.
      expect(
        r.isValidFormation(gkCount: 1, defCount: 3, midCount: 2, fwdCount: 5),
        isFalse,
      );
      // falsche Gesamtzahl
      expect(
        r.isValidFormation(gkCount: 1, defCount: 4, midCount: 4, fwdCount: 1),
        isFalse,
      );
      // zwei Torhüter
      expect(
        r.isValidFormation(gkCount: 2, defCount: 4, midCount: 3, fwdCount: 2),
        isFalse,
      );
    });

    test('RosterConfig: validFormations zählt nur gültige 11er auf', () {
      const r = RosterConfig();
      final fms = r.validFormations();
      for (final (d, m, f) in fms) {
        expect(1 + d + m + f, 11);
        expect(d, inInclusiveRange(3, 5));
        expect(m, inInclusiveRange(2, 5));
        expect(f, inInclusiveRange(1, 4));
      }
      expect(fms, contains((4, 4, 2)));
      expect(fms, contains((3, 5, 2)));
      expect(fms, contains((4, 3, 3)));
      expect(fms, isNot(contains((2, 5, 3))));
    });

    test('RosterConfig: Formations-Grenzen über JSON round-trip', () {
      final r = RosterConfig.fromJson(const RosterConfig().toJson());
      expect(r.defMin, 3);
      expect(r.defMax, 5);
      expect(r.midMin, 2);
      expect(r.midMax, 5);
      expect(r.fwdMin, 1);
      expect(r.fwdMax, 4);
    });

    test('FantasyMode fromId Fallback', () {
      expect(FantasyMode.fromId('liga'), FantasyMode.liga);
      // **Der Fall, auf den es jetzt ankommt.** Seit dem Wegfall von Dynasty
      // (27.09.2026) darf keine Zeile mehr `'dynasty'` tragen — käme doch
      // eine aus einer Sicherung oder einer alten Umgebung, darf sie den
      // Ligaaufbau nicht zum Absturz bringen, sondern fällt auf Redraft.
      expect(FantasyMode.fromId('dynasty'), FantasyMode.liga);
      expect(FantasyMode.fromId('quatsch'), FantasyMode.liga);
    });
  });

  group('Waiver', () {
    test('WaiverStatus fromId mit Fallback auf pending', () {
      expect(WaiverStatus.fromId('won'), WaiverStatus.won);
      expect(WaiverStatus.fromId('cancelled'), WaiverStatus.cancelled);
      expect(WaiverStatus.fromId('unbekannt'), WaiverStatus.pending);
      expect(WaiverStatus.pending.isPending, isTrue);
      expect(WaiverStatus.won.isPending, isFalse);
    });

    test('WaiverClaim.fromJson liest alle Felder', () {
      final c = WaiverClaim.fromJson({
        'id': 'c1',
        'league_id': 'l1',
        'manager_id': 'm1',
        'add_player_id': 'seed:5',
        'drop_player_id': 'seed:9',
        'rank': 2,
        'status': 'won',
        'reason': null,
        'created_at': '2026-06-11T10:00:00Z',
      });
      expect(c.addPlayerId, 'seed:5');
      expect(c.dropPlayerId, 'seed:9');
      expect(c.rank, 2);
      expect(c.status, WaiverStatus.won);
    });

    test('WaiverClaim.fromJson: Defaults ohne drop/rank/status', () {
      final c = WaiverClaim.fromJson({
        'id': 'c2',
        'league_id': 'l1',
        'manager_id': 'm1',
        'add_player_id': 'seed:1',
        'created_at': '2026-06-11T10:00:00Z',
      });
      expect(c.dropPlayerId, isNull);
      expect(c.rank, 1);
      expect(c.status, WaiverStatus.pending);
    });

    test('FantasyManager.fromJson liest waiver_priority', () {
      final m = FantasyManager.fromJson({
        'user_id': 'u1',
        'draft_position': 3,
        'waiver_priority': 5,
        'profiles': {'username': 'Felix'},
      });
      expect(m.waiverPriority, 5);
      expect(m.username, 'Felix');
    });
  });

  // **Der Draft füllt den ganzen Kader.** Die Gruppe prüfte früher den
  // Unterschied zwischen Aufbau- und U20-Draft; seit dem Wegfall von Dynasty
  // gibt es nur noch einen Draft, und `roundsThisPhase` ist schlicht die
  // Kadergröße. Der Name der Eigenschaft erinnert noch an die Phasen — er
  // bleibt, weil ihn mehrere Schirme lesen.
  group('roundsThisPhase', () {
    test('ein Draft über den vollen Kader', () {
      final l = FantasyLeague(
        id: 'l',
        name: 'L',
        mode: FantasyMode.liga,
        season: 2025,
        pickTime: DraftPickTime.m1,
        scoring: FantasyScoringRules.standard,
        roster: const RosterConfig(), // squad 16
        inviteCode: 'x',
        draftStatus: DraftStatus.drafting,
        createdBy: 'u',
      );
      expect(l.roundsThisPhase, 16);
    });
  });
}

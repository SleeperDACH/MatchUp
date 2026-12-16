import 'package:flutter_test/flutter_test.dart';
import 'package:matchup/features/fantasy/logic/fantasy_scoring_engine.dart';
import 'package:matchup/features/fantasy/logic/fantasy_scoring_rules.dart';
import 'package:matchup/features/fantasy/models/fantasy_models.dart';
import 'package:matchup/features/fantasy/ui/draft_room_screen.dart';

/// Welche Saison im Draft zählt (16.12.2026, auf Ansage).
void main() {
  test('Rückrunden-Draft: immer die laufende Saison', () {
    expect(laufendeSaisonZaehlt(phase: 'reset', gewertet: 0), isTrue);
    expect(laufendeSaisonZaehlt(phase: 'reset', gewertet: 15), isTrue);
  });

  test('erster Draft vor Spieltag 3: Vorsaison', () {
    expect(laufendeSaisonZaehlt(phase: 'main', gewertet: 0), isFalse);
    expect(laufendeSaisonZaehlt(phase: 'main', gewertet: 1), isFalse);
  });

  test('Draft ab Spieltag 3: laufende Saison', () {
    expect(laufendeSaisonZaehlt(phase: 'main', gewertet: 2), isTrue);
  });

  test('Zeile: Ø, Gesamtpunkte und Einsätze von Spieltagen', () {
    final p = FantasyPlayer(
      id: 'a',
      name: 'A',
      position: PlayerPosition.mid,
      club: 'X',
      birthDate: DateTime(1998),
      nationality: 'DE',
    );
    final s = DraftSchnitte.aus(
      laufend: {
        1: {'a': const PlayerMatchStats(minutes: 90, played: true)},
        2: {'b': const PlayerMatchStats(minutes: 90, played: true)},
        3: {'a': const PlayerMatchStats(minutes: 90, played: true)},
      },
      abgepfiffen: const [1, 2, 3],
      vorsaison: null,
      saison: 2026,
      regeln: FantasyScoringRules.standard,
    );
    expect(
      s.zeile(p),
      matches(RegExp(r'^MF · Ø [\d,]+ · [\d,]+ Pkt\. · 2/3 Spiele$')),
    );
  });
}

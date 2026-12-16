import 'package:flutter_test/flutter_test.dart';
import 'package:matchup/core/models/models.dart';
import 'package:matchup/features/fantasy/providers.dart';

Fixture _fx(int round, DateTime kickoff) => Fixture(
  id: 'openligadb:$round-${kickoff.millisecondsSinceEpoch}',
  leagueId: 'bundesliga',
  season: 2026,
  round: round,
  roundName: '$round. Spieltag',
  kickoff: kickoff,
  home: const TeamRef(id: 'a', name: 'A', shortName: 'A'),
  away: const TeamRef(id: 'b', name: 'B', shortName: 'B'),
  status: FixtureStatus.scheduled,
);

/// Spieltagspunkte der Fantasy-Übersicht (16.12.2026, auf Ansage): Der
/// vorige Spieltag bleibt stehen, bis der nächste in 24 Stunden anfängt.
void main() {
  final r1 = DateTime(2026, 8, 29, 15, 30);
  final r2 = DateTime(2026, 9, 4, 20, 30); // Fr 20:30
  final fixtures = [_fx(1, r1), _fx(2, r2)];

  test('während Spieltag 1 → 1', () {
    expect(spieltagspunkteRunde(fixtures, DateTime(2026, 8, 29, 17)), 1);
  });

  test('Mittwoch nach dem Wechsel an der Waiver-Frist → noch 1', () {
    final mi = DateTime(2026, 9, 2, 12);
    expect(currentFantasyRound(fixtures, mi), 2, reason: 'Vorbedingung');
    expect(spieltagspunkteRunde(fixtures, mi), 1);
  });

  test('24 Stunden vor dem ersten Anstoß → 2', () {
    expect(spieltagspunkteRunde(fixtures, DateTime(2026, 9, 3, 20, 30)), 2);
    expect(spieltagspunkteRunde(fixtures, DateTime(2026, 9, 3, 20, 29)), 1);
  });

  test('vor Saisonstart → 1', () {
    expect(spieltagspunkteRunde(fixtures, DateTime(2026, 7, 1)), 1);
  });
}

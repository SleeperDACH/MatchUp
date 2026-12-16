import 'package:flutter_test/flutter_test.dart';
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
}

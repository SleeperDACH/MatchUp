import 'package:flutter_test/flutter_test.dart';
import 'package:matchup/features/fantasy/models/ausfall_historie.dart';

void main() {
  final jetzt = DateTime(2026, 12, 12, 10);

  test('Mittelstädt: Muskelprobleme bis 11.12., laut Quelle genesen', () {
    final e = AusfallEintrag(
      id: 846954,
      gesperrt: false,
      grund: 'Muskuläre Probleme',
      seit: DateTime(2026, 12, 5),
      bis: DateTime(2026, 12, 11),
      spieleVerpasst: 2,
      abgeschlossen: true,
    );
    expect(fitGrund(e, jetzt: jetzt), 'Laut Quelle genesen seit 11.12.');
  });

  test('Der früheste Beleg zählt, Einsatz kommt als Nachsatz', () {
    final e = AusfallEintrag(
      id: 1,
      gesperrt: false,
      grund: 'Risswunde',
      seit: DateTime(2026, 10, 11),
      bis: DateTime(2026, 10, 18),
      kaderRunde: 7,
      kaderBank: true,
      kaderAm: DateTime(2026, 10, 23, 20, 30),
      wiederRunde: 8,
      wiederMinuten: 25,
      wiederAm: DateTime(2026, 10, 31, 15, 30),
    );
    expect(
      fitGrund(e, jetzt: jetzt),
      'Laut Quelle genesen seit 18.10. · gespielt 8. Spieltag, 25 Min.',
    );
  });

  test('Aktiv heißt kein Fit-Grund', () {
    const e = AusfallEintrag(
      id: 2,
      gesperrt: false,
      grund: 'Knieverletzung',
      aktiv: true,
    );
    expect(fitGrund(e, jetzt: jetzt), isNull);
  });

  test('Kartensperre aus anderem Wettbewerb galt nie', () {
    final e = AusfallEintrag(
      id: 3,
      gesperrt: true,
      grund: 'Gelb-Rot-Sperre',
      seit: DateTime(2026, 11, 1),
      nichtBundesliga: true,
    );
    expect(fitGrund(e, jetzt: jetzt), contains('anderen Wettbewerb'));
  });

  test('Fehlspiele, die ein Eintrag erklärt, fallen weg', () {
    final h = AusfallHistorie.aus(
      eintraege: [
        AusfallEintrag(
          id: 1,
          gesperrt: false,
          grund: 'Muskuläre Probleme',
          seit: DateTime(2026, 12, 5),
          bis: DateTime(2026, 12, 11),
        ),
      ],
      fehlspiele: [
        Fehlspiel(runde: 12, am: DateTime(2026, 12, 6, 17, 30)),
        Fehlspiel(runde: 6, am: DateTime(2026, 10, 17, 15, 30)),
      ],
      jetzt: jetzt,
    );
    expect(h.fehlspiele.map((f) => f.runde), [6]);
  });

  test('ter Horst: Fehlspiel ohne Eintrag bleibt stehen', () {
    final h = AusfallHistorie.aus(
      eintraege: const [],
      fehlspiele: [Fehlspiel(runde: 12, am: DateTime(2026, 12, 4, 20, 30))],
      jetzt: jetzt,
    );
    expect(h.fehlspiele.single.runde, 12);
  });
}

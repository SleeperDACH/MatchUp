import 'package:flutter_test/flutter_test.dart';
import 'package:matchup/features/fantasy/logic/gemeldeter_kader.dart';
import 'package:matchup/features/fantasy/ui/matchup_lineups.dart';

void main() {
  List<Map<String, dynamic>> zeilen({int elf = 11, bool bestaetigt = true}) => [
    for (var i = 0; i < elf; i++)
      {
        'club': 'FC Bayern',
        'player_id': 'p$i',
        'bank': false,
        'bestaetigt': bestaetigt,
      },
    {
      'club': 'FC Bayern',
      'player_id': 'b1',
      'bank': true,
      'bestaetigt': bestaetigt,
    },
  ];

  test('Startelf, Bank, nicht im Kader', () {
    final k = GemeldeteKader.ausZeilen(zeilen());
    expect(k.status('FC Bayern', 'p3'), KaderStatus.startelf);
    expect(k.status('FC Bayern', 'b1'), KaderStatus.bank);
    expect(k.status('FC Bayern', 'x'), KaderStatus.fehlt);
    expect(k.status('Borussia Dortmund', 'p3'), isNull);
  });

  test('nur Prognose oder unvollständige Elf: kein Urteil', () {
    expect(
      GemeldeteKader.ausZeilen(
        zeilen(bestaetigt: false),
      ).status('FC Bayern', 'x'),
      isNull,
    );
    expect(
      GemeldeteKader.ausZeilen(zeilen(elf: 7)).status('FC Bayern', 'x'),
      isNull,
    );
  });

  test('Punktebox vor und nach Anpfiff', () {
    Einsatz e(bool an, KaderStatus? k, {bool ein = false, bool ab = false}) =>
        einsatzFuer(
          angepfiffen: an,
          eingesetzt: ein,
          abgepfiffen: ab,
          kader: k,
        );
    expect(e(false, null), Einsatz.offen);
    expect(e(false, KaderStatus.startelf), Einsatz.startelf);
    expect(e(false, KaderStatus.bank), Einsatz.bank);
    expect(e(false, KaderStatus.fehlt), Einsatz.keiner);
    expect(e(true, KaderStatus.startelf, ein: true), Einsatz.gespielt);
    // Startelf ab Anpfiff Punkte, auch bevor die erste Statistik da ist.
    expect(e(true, KaderStatus.startelf), Einsatz.gespielt);
    expect(e(true, KaderStatus.startelf, ab: true), Einsatz.keiner);
    expect(e(true, KaderStatus.bank), Einsatz.bank);
    expect(e(true, KaderStatus.bank, ein: true), Einsatz.gespielt);
    expect(e(true, KaderStatus.fehlt), Einsatz.keiner);
    expect(e(true, null, ab: true), Einsatz.keiner);
    expect(e(true, null), Einsatz.bank);
  });

  test('Takt: im Fenster alle 2 Minuten, sonst Wecker oder nichts', () {
    final anstoss = DateTime(2026, 12, 13, 15, 30);
    expect(
      naechsteKaderPruefung([anstoss], DateTime(2026, 12, 13, 14, 30)),
      const Duration(minutes: 2),
    );
    expect(
      naechsteKaderPruefung([anstoss], DateTime(2026, 12, 13, 12, 15)),
      const Duration(hours: 2),
    );
    expect(
      naechsteKaderPruefung([anstoss], DateTime(2026, 12, 13, 16, 0)),
      isNull,
    );
    expect(
      naechsteKaderPruefung([anstoss], DateTime(2026, 12, 11, 12)),
      isNull,
    );
  });
}

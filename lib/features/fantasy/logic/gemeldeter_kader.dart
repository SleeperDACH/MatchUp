/// **Gemeldete Aufstellung im MatchUp** (12.12.2026, auf Ansage: „30 Minuten
/// vor Anpfiff checken, wie die Aufstellung ist … S11 für Startelf oder das
/// Bank-Zeichen … nicht im Kader gleich ein X").
///
/// Grundlage ist dieselbe Tabelle wie die Elf im Spielerprofil
/// (`predicted_lineups`, nur Zeilen mit `bestaetigt` — vom Verein gemeldet,
/// nicht vorhergesagt). Sie steht in der Regel eine Stunde vor Anpfiff; der
/// Sync läuft im Fenster davor alle 5 Minuten (Migration 0174).
library;

/// Wo ein Spieler in der gemeldeten Aufstellung seines Vereins steht.
enum KaderStatus { startelf, bank, fehlt }

/// Die gemeldeten Aufstellungen eines Spieltags, je Verein.
class GemeldeteKader {
  const GemeldeteKader(this._vereine);

  final Map<String, ({Set<String> elf, Set<String> bank})> _vereine;

  static const leer = GemeldeteKader({});

  /// Aus den Zeilen von `predicted_lineups_v` (nur `bestaetigt`).
  factory GemeldeteKader.ausZeilen(Iterable<Map<String, dynamic>> rows) {
    final m = <String, ({Set<String> elf, Set<String> bank})>{};
    for (final r in rows) {
      if (r['bestaetigt'] != true) continue;
      final club = r['club'] as String?;
      final id = r['player_id'] as String?;
      if (club == null || id == null) continue;
      final v = m[club] ??= (elf: <String>{}, bank: <String>{});
      (r['bank'] == true ? v.bank : v.elf).add(id);
    }
    return GemeldeteKader(m);
  }

  /// `null` heißt: Für seinen Verein ist noch nichts gemeldet — kein Urteil.
  /// Eine Meldung ohne Elf (unvollständige Antwort) zählt nicht als Meldung,
  /// sonst stünde hinter jedem Spieler ein X.
  KaderStatus? status(String club, String playerId) {
    final v = _vereine[club];
    if (v == null || v.elf.length < 11) return null;
    if (v.elf.contains(playerId)) return KaderStatus.startelf;
    if (v.bank.contains(playerId)) return KaderStatus.bank;
    return KaderStatus.fehlt;
  }

  bool get istLeer => _vereine.isEmpty;
}

/// Wann der Provider das nächste Mal nachsehen soll.
///
/// Im Fenster **75 Minuten vor bis 10 Minuten nach** einem Anstoß alle zwei
/// Minuten — dort kommt die Meldung an. Sonst ein Wecker auf den Beginn des
/// nächsten Fensters, wenn der binnen 24 Stunden liegt, und gar keiner,
/// wenn nichts ansteht.
Duration? naechsteKaderPruefung(Iterable<DateTime> anstoesse, DateTime jetzt) {
  Duration? bis;
  for (final a in anstoesse) {
    final von = a.subtract(const Duration(minutes: 75));
    final ende = a.add(const Duration(minutes: 10));
    if (!jetzt.isBefore(von) && jetzt.isBefore(ende)) {
      return const Duration(minutes: 2);
    }
    if (jetzt.isBefore(von)) {
      final d = von.difference(jetzt);
      if (d <= const Duration(hours: 24) && (bis == null || d < bis)) bis = d;
    }
  }
  return bis;
}

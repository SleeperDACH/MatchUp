/// **Ausfall-Historie eines Spielers** (12.12.2026).
///
/// Gemeldet: *„Eine Verletzungshistorie in die Spielerprofile, damit man
/// sieht, was der Spieler hatte und vor allem, warum er als nicht verletzt
/// eingestuft ist, nachdem er eine Verletzung hatte."* Anlass waren
/// Mittelstädt (Muskelprobleme bis 11.12.) und ter Horst (fehlte am
/// 12. Spieltag ohne Meldung).
///
/// Quelle ist `player_absence_history_v` (Migration 0173): jeder Eintrag, den
/// `sync-absences` je gesehen hat, plus die eigenen Beobachtungen (verletzt
/// ausgewechselt), dazu die **Belege**, warum ein Ausfall vorbei ist. Daneben
/// `player_fehlspiele_v`: Spiele mit offiziellem Kader, in dem er fehlte.
library;

class AusfallEintrag {
  const AusfallEintrag({
    required this.id,
    required this.gesperrt,
    required this.grund,
    this.seit,
    this.bis,
    this.spieleVerpasst,
    this.abgeschlossen = false,
    this.ausgewechselt = false,
    this.runde,
    this.minute,
    this.aktiv = false,
    this.nichtBundesliga = false,
    this.wiederRunde,
    this.wiederMinuten,
    this.wiederAm,
    this.kaderRunde,
    this.kaderBank,
    this.kaderAm,
  });

  final int id;
  final bool gesperrt;

  /// Deutscher Wortlaut (`sideline_types.name_de`), sonst „Verletzung"/
  /// „Sperre", bei der eigenen Beobachtung „Verletzt ausgewechselt".
  final String grund;
  final DateTime? seit;

  /// Ende laut Quelle — bei abgeschlossenen Einträgen das tatsächliche, bei
  /// offenen das erwartete.
  final DateTime? bis;
  final int? spieleVerpasst;

  /// Die Quelle hat den Eintrag selbst geschlossen (`completed`).
  final bool abgeschlossen;

  /// Nicht gemeldet, sondern gesehen: verletzt ausgewechselt.
  final bool ausgewechselt;
  final int? runde;
  final int? minute;

  /// Gilt gerade — derselbe Eintrag steht nicht überholt in
  /// `player_absences_v`.
  final bool aktiv;

  /// Kartensperre ohne passende Bundesliga-Karte: aus einem anderen
  /// Wettbewerb (0133).
  final bool nichtBundesliga;

  /// Erster Bundesliga-Einsatz danach.
  final int? wiederRunde;
  final int? wiederMinuten;
  final DateTime? wiederAm;

  /// Erster offizieller Spieltagskader danach (Startelf oder Bank).
  final int? kaderRunde;
  final bool? kaderBank;
  final DateTime? kaderAm;

  factory AusfallEintrag.fromJson(Map<String, dynamic> j) {
    DateTime? d(String k) => DateTime.tryParse((j[k] as String?) ?? '');
    int? n(String k) => (j[k] as num?)?.toInt();
    return AusfallEintrag(
      id: (j['id'] as num).toInt(),
      gesperrt: (j['kategorie'] as String?) == 'suspended',
      grund: (j['grund'] as String?) ?? 'Verletzung',
      seit: d('seit'),
      bis: d('bis'),
      spieleVerpasst: n('spiele_verpasst'),
      abgeschlossen: j['abgeschlossen'] == true,
      ausgewechselt: (j['quelle'] as String?) == 'ausgewechselt',
      runde: n('runde'),
      minute: n('minute'),
      aktiv: j['aktiv'] == true,
      nichtBundesliga: j['nicht_bundesliga'] == true,
      wiederRunde: n('wieder_runde'),
      wiederMinuten: n('wieder_minuten'),
      wiederAm: d('wieder_am')?.toLocal(),
      kaderRunde: n('kader_runde'),
      kaderBank: j['kader_bank'] as bool?,
      kaderAm: d('kader_am')?.toLocal(),
    );
  }

  /// Bis wann der Eintrag ein Fehlen erklärt: Rückkehr in den Kader, erster
  /// Einsatz oder das Ende laut Quelle — was zuerst kommt. Offen und ohne
  /// Beleg: bis heute.
  DateTime endeFuerFehlen(DateTime jetzt) {
    final kandidaten = [
      ?kaderAm,
      ?wiederAm,
      if (bis != null) bis!.add(const Duration(days: 1)),
    ];
    if (kandidaten.isEmpty) return jetzt;
    return kandidaten.reduce((a, b) => a.isBefore(b) ? a : b);
  }
}

/// Ein abgepfiffenes Spiel seines Vereins mit offiziellem Kader ohne ihn.
class Fehlspiel {
  const Fehlspiel({required this.runde, required this.am});

  final int runde;
  final DateTime am;

  factory Fehlspiel.fromJson(Map<String, dynamic> j) => Fehlspiel(
    runde: (j['round'] as num).toInt(),
    am: DateTime.parse(j['kickoff'] as String).toLocal(),
  );
}

class AusfallHistorie {
  const AusfallHistorie({required this.eintraege, required this.fehlspiele});

  /// Jüngste zuerst.
  final List<AusfallEintrag> eintraege;

  /// Nur die Spiele, die **kein** Eintrag erklärt — „nicht im Kader, ohne
  /// Meldung". Aufsteigend nach Spieltag.
  final List<Fehlspiel> fehlspiele;

  static AusfallHistorie aus({
    required List<AusfallEintrag> eintraege,
    required List<Fehlspiel> fehlspiele,
    required DateTime jetzt,
  }) {
    final sortiert = [...eintraege]
      ..sort((a, b) {
        final x = a.seit, y = b.seit;
        if (x == null && y == null) return 0;
        if (x == null) return 1;
        if (y == null) return -1;
        return y.compareTo(x);
      });
    bool erklaert(Fehlspiel f) => sortiert.any((e) {
      final s = e.seit;
      if (s == null) return false;
      final tag = DateTime(f.am.year, f.am.month, f.am.day);
      return !tag.isBefore(s) && f.am.isBefore(e.endeFuerFehlen(jetzt));
    });
    final offen = fehlspiele.where((f) => !erklaert(f)).toList()
      ..sort((a, b) => a.runde.compareTo(b.runde));
    return AusfallHistorie(eintraege: sortiert, fehlspiele: offen);
  }

  bool get leer => eintraege.isEmpty && fehlspiele.isEmpty;
}

/// **Warum der Ausfall vorbei ist** — ein Satz aus den Belegen, `null`
/// solange er gilt.
///
/// Die Reihenfolge ist die der Härte: Eine Kartensperre aus einem anderen
/// Wettbewerb galt nie. Danach der früheste Beleg — wer am Samstag auf der
/// Bank saß, war am Samstag fit, auch wenn er erst eine Woche später spielte.
/// Ohne jeden Beleg bleibt nur, dass die Quelle ihn nicht mehr führt.
String? fitGrund(AusfallEintrag e, {required DateTime jetzt}) {
  if (e.aktiv) return null;
  if (e.nichtBundesliga) {
    return 'Sperre aus einem anderen Wettbewerb – gilt nicht für die '
        'Bundesliga';
  }
  final belege = <(DateTime, String)>[
    if (e.kaderAm != null && e.kaderRunde != null)
      (
        e.kaderAm!,
        e.kaderBank == true
            ? 'Wieder im Kader: ${e.kaderRunde}. Spieltag (Bank)'
            : 'Wieder in der Startelf: ${e.kaderRunde}. Spieltag',
      ),
    if (e.wiederAm != null && e.wiederRunde != null)
      (
        e.wiederAm!,
        'Wieder gespielt: ${e.wiederRunde}. Spieltag, '
            '${e.wiederMinuten ?? 0} Min.',
      ),
    if (e.bis != null && !e.bis!.isAfter(jetzt))
      (
        e.bis!.add(const Duration(hours: 23, minutes: 59)),
        'Laut Quelle genesen seit ${_tag(e.bis!)}',
      ),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  if (belege.isNotEmpty) {
    // Wieder gespielt ist der stärkste Beleg — steht er nicht vorn, kommt er
    // als Nachsatz dazu.
    final erst = belege.first.$2;
    final gespielt = belege
        .where((b) => b.$2.startsWith('Wieder gespielt'))
        .firstOrNull;
    return gespielt == null || gespielt.$2 == erst
        ? erst
        : '$erst · ${gespielt.$2.replaceFirst('Wieder gespielt: ', 'gespielt ')}';
  }
  if (e.bis != null && e.bis!.isAfter(jetzt)) {
    return 'Quelle meldet ihn nicht mehr – Rückkehr war für ${_tag(e.bis!)} '
        'erwartet';
  }
  return 'Quelle führt ihn nicht mehr als Ausfall';
}

String _tag(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.';

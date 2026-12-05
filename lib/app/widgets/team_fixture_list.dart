import '../farben.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/models.dart';
import '../../core/models/team_fixture.dart';
import '../../features/tippspiel/ui/team_badge.dart';
import '../match_detail_screen.dart';
import 'karte.dart';
import 'pulsing_dot.dart';
import 'vereins_name.dart';
import '../typografie.dart';

/// Gemeinsame Darstellung eines Team-Spielplans: Datums-Überschriften und
/// Spiel-Boxen mit Wettbewerbslogo, Spieltag, beiden Wappen und Ergebnis.
///
/// Liegt hier und nicht im Favoriten-Tab, weil die Vereinsseite dieselbe
/// Darstellung benutzt. Zwei Kopien wären beim nächsten Feinschliff sofort
/// wieder auseinandergelaufen.

/// **Der Spielplan beginnt beim nächsten Spiel.**
///
/// Gemeldet an den Favoriten: erst *„es müssen auch die vorherigen Spiele zu
/// sehen sein"*, und danach — als sie oben standen — *„die nächsten Spiele
/// sollen ganz oben angezeigt werden. Dann kann man aber trotzdem noch nach
/// oben wischen, und dort steht dann ‚Vorherige Spiele anzeigen'."*
///
/// Beide Wünsche vertragen sich nur, wenn die Liste **nicht am Anfang
/// beginnt**. Die drei Anläufe davor sind der Grund für diese Bauart:
///
/// | Fassung | warum sie fiel |
/// |---|---|
/// | alles nach Anstoß, Ergebnisse unten | 150 Tage Vorlauf davor — sie waren unauffindbar |
/// | drei Blöcke, „Zuletzt" ganz oben | die Frage „wer kommt jetzt?" stand hinter drei Ergebnissen |
/// | jetzt: der Anker liegt bei den kommenden Spielen | — |
///
/// Der Schirm öffnet bei **Nächste Spiele**; alles Vergangene liegt darüber
/// und wird nur sichtbar, wenn man es holt. Ein `CustomScrollView` mit
/// [center] kann das: Slivers **vor** dem Anker wachsen nach oben, ihr Kind 0
/// liegt direkt über der Trennstelle. Deshalb wird die Liste dort **rückwärts
/// indiziert** — die Reihenfolge im Bild bleibt so von oben nach unten
/// lesbar, das jüngste Ergebnis sitzt unmittelbar über dem nächsten Spiel.
///
/// **Der zweite Grund für den Anker ist das Nachwachsen.** Werden die
/// Ergebnisse aufgeklappt, entstehen sie **oberhalb** der Trennstelle: Die
/// Scroll-Position bleibt, wo sie ist, und unter dem Daumen springt nichts.
/// Eine gewöhnliche Liste müsste dafür ihre Höhe schätzen — dieselbe Rechnerei
/// wie beim Chat, der aus genau diesem Grund `reverse: true` benutzt.
class SpielplanAnsicht extends StatefulWidget {
  const SpielplanAnsicht({
    super.key,
    required this.fixtures,
    this.padding = const EdgeInsets.fromLTRB(12, 8, 12, 96),
    this.onRefresh,
    this.hauptWettbewerb,
  });

  final List<TeamFixture> fixtures;
  final EdgeInsets padding;

  /// Der Wettbewerb, in dem der Verein spielt („Bundesliga"). Seine Spiele
  /// tragen im Kopf nur den Spieltag; andere Wettbewerbe (Pokal) behalten
  /// ihren Namen. Ohne Angabe steht er überall.
  final String? hauptWettbewerb;

  /// Zum Neuladen nach unten ziehen. Greift am **oberen** Ende der Liste, also
  /// über den Ergebnissen — an der Trennstelle zieht man die Vergangenheit
  /// herunter, und genau das ist hier gewollt.
  final Future<void> Function()? onRefresh;

  @override
  State<SpielplanAnsicht> createState() => _SpielplanAnsichtState();
}

class _SpielplanAnsichtState extends State<SpielplanAnsicht> {
  /// Der Anker, an dem der Schirm aufgeht. Ein `center`-Schlüssel muss an
  /// einem Sliver **in derselben Liste** hängen, sonst wirft der Viewport.
  static const _anker = ValueKey<String>('spielplan-anker');

  bool _vergangeneOffen = false;

  @override
  Widget build(BuildContext context) {
    final kommend = [
      for (final f in widget.fixtures)
        if (f.status != FixtureStatus.finished) f,
    ]..sort((a, b) => a.kickoff.compareTo(b.kickoff));
    // **Aufsteigend, nicht absteigend.** Die Ergebnisse stehen über der
    // Trennstelle und lesen sich von oben nach unten wie der Rest der App:
    // das älteste ganz oben, das zuletzt passierte unmittelbar über dem
    // nächsten Spiel.
    final vergangen = [
      for (final f in widget.fixtures)
        if (f.status == FixtureStatus.finished) f,
    ]..sort((a, b) => a.kickoff.compareTo(b.kickoff));

    // Steht nichts mehr an, gibt es nichts zu verstecken: Dann ist die
    // Vergangenheit der ganze Inhalt, und ein Knopf davor wäre eine Hürde vor
    // dem einzigen, was da ist.
    final offen = _vergangeneOffen || kommend.isEmpty;

    final oben = <Widget>[];
    if (vergangen.isNotEmpty) {
      if (offen) {
        oben.add(const FixtureSectionLabel('Vorherige Spiele'));
        oben.add(
          SpielFlaeche(
            children: fixturesWithDateHeaders(
              vergangen,
              hauptWettbewerb: widget.hauptWettbewerb,
            ),
          ),
        );
      } else {
        oben.add(
          _VorherigeSpieleKnopf(
            anzahl: vergangen.length,
            onTap: () => setState(() => _vergangeneOffen = true),
          ),
        );
      }
    }

    final seiten = EdgeInsets.only(
      left: widget.padding.left,
      right: widget.padding.right,
    );

    final liste = CustomScrollView(
      center: _anker,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: seiten.copyWith(top: widget.padding.top),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              // Rückwärts: Kind 0 liegt direkt über dem Anker, deshalb steht
              // hier das **letzte** Element der Bildreihenfolge.
              (_, i) => oben[oben.length - 1 - i],
              childCount: oben.length,
            ),
          ),
        ),
        SliverToBoxAdapter(
          key: _anker,
          child: kommend.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: seiten,
                  child: const FixtureSectionLabel('Nächste Spiele'),
                ),
        ),
        SliverPadding(
          padding: seiten.copyWith(bottom: widget.padding.bottom),
          sliver: SliverToBoxAdapter(
            child: kommend.isEmpty
                ? const SizedBox.shrink()
                : SpielFlaeche(
                    children: fixturesWithDateHeaders(
                      kommend,
                      hauptWettbewerb: widget.hauptWettbewerb,
                    ),
                  ),
          ),
        ),
      ],
    );

    final onRefresh = widget.onRefresh;
    if (onRefresh == null) return liste;
    return RefreshIndicator(onRefresh: onRefresh, child: liste);
  }
}

/// Der Griff in die Vergangenheit — die einzige Zeile über der Trennstelle,
/// solange nichts aufgeklappt ist.
///
/// Der Pfeil zeigt nach oben, weil dort steht, was er holt. Die Zahl daneben
/// sagt, wie viel kommt: „anzeigen" allein verrät nicht, ob man drei Zeilen
/// bekommt oder eine halbe Saison.
class _VorherigeSpieleKnopf extends StatelessWidget {
  const _VorherigeSpieleKnopf({required this.anzahl, required this.onTap});

  final int anzahl;
  final VoidCallback onTap;

  /// Seit 05.12.2026 ohne Grau (auf Ansage: „diese graue Schrift raus"):
  /// eine Pille mit Haarlinie, Wort und Zahl in Vordergrundfarbe.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Center(
        child: Material(
          color: Colors.transparent,
          shape: StadiumBorder(side: BorderSide(color: scheme.outlineVariant)),
          child: InkWell(
            onTap: onTap,
            customBorder: const StadiumBorder(),
            child: SizedBox(
              height: 40,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.keyboard_arrow_up, size: 18),
                    const SizedBox(width: 6),
                    const Text(
                      'Vorherige Spiele',
                      style: TextStyle(
                        fontSize: Schrift.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _Marke(text: '$anzahl'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// **Kleine Marke mit Fläche** (05.12.2026): Uhrzeit, Zähler, Wettbewerb.
/// Ersetzt die graue Nebenschrift — die Auskunft bleibt klein, aber sie steht
/// in Vordergrundfarbe auf einer eigenen Fläche statt gedämpft im Text.
class _Marke extends StatelessWidget {
  const _Marke({required this.text, this.farbe});

  final String text;

  /// Schriftfarbe; die Fläche ist dieselbe Farbe leicht deckend.
  final Color? farbe;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ton = farbe ?? scheme.onSurface;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: farbe == null
            ? scheme.surfaceContainerHighest
            : ton.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: Schrift.label,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
          color: ton,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Spiele als Liste, **je Anstoßzeit ein Kopf**.
///
/// Vorher bekam **jedes** Spiel seinen eigenen Kopf: Die Schleife rechnete
/// zwar `lastDay` mit, benutzte es aber nirgends, und beide Zweige des `if`
/// taten dasselbe. In einer Vereinsliste fiel das nicht auf — dort steht je
/// Datum ohnehin nur eine Partie. Auf dem Spieltag der Liga-Übersicht standen
/// damit neun Köpfe über neun Spielen, fünfmal davon derselbe: „Sa, 6. Sept,
/// Bundesliga, 2. Spieltag". Gemeldet als *„Das ist anstrengend, wenn du immer
/// das Datum dazwischen hast."*
///
/// Jetzt zählt die **Anstoßzeit auf die Minute**: Alle Spiele, die zugleich
/// beginnen, stehen unter einem Kopf. Dieselbe Entscheidung wie im Live-Tab
/// und im Tippspiel — und die Uhrzeit wandert damit aus der Zeile in den Kopf,
/// wo sie einmal statt fünfmal steht.
///
/// Für eine Vereins- oder Favoritenliste ändert sich dadurch nichts: Dort
/// trägt jede Partie ihren eigenen Anstoß, also bekommt jede weiterhin ihren
/// eigenen Kopf.
List<Widget> fixturesWithDateHeaders(
  List<TeamFixture> list, {
  bool mitWettbewerb = true,
  String? hauptWettbewerb,
}) {
  final out = <Widget>[];
  DateTime? letzterAnstoss;
  for (var i = 0; i < list.length; i++) {
    final f = list[i];
    final lt = f.kickoff.toLocal();
    final anstoss = DateTime(lt.year, lt.month, lt.day, lt.hour, lt.minute);
    final neuerBlock = letzterAnstoss == null || letzterAnstoss != anstoss;
    if (i > 0) out.add(const _Trennlinie());
    if (neuerBlock) {
      out.add(
        FixtureDateHeader(
          date: anstoss,
          fixture: mitWettbewerb ? f : null,
          mitZeit: true,
          hauptWettbewerb: hauptWettbewerb,
          zeitOffen: anstossOffen(f.kickoff),
        ),
      );
      letzterAnstoss = anstoss;
    }
    out.add(TeamFixtureCard(fixture: f, zeitImKopf: true));
  }
  return out;
}

/// Haarlinie zwischen zwei Spielen — die Liste kommt ohne Kästen aus.
class _Trennlinie extends StatelessWidget {
  const _Trennlinie();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Container(
      height: 0.8,
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.07),
    ),
  );
}

/// Zeile über einem Spiel: Datum, Wettbewerb, Spieltag — alles, was **nicht**
/// die Partie ist, an einem Ort.
class FixtureDateHeader extends StatelessWidget {
  const FixtureDateHeader({
    super.key,
    required this.date,
    this.fixture,
    this.mitZeit = false,
    this.hauptWettbewerb,
    this.zeitOffen = false,
  });

  final DateTime date;

  /// Spiele dieses Wettbewerbs nennen nur den Spieltag (siehe
  /// [SpielplanAnsicht.hauptWettbewerb]).
  final String? hauptWettbewerb;

  /// Die Quelle kennt die Anstoßzeit noch nicht (siehe [anstossOffen]).
  final bool zeitOffen;

  /// Liefert Wettbewerb und Spieltag. Ohne Spiel bleibt es beim Datum.
  ///
  /// **Wo die Liste nur eine Liga zeigt, gehört er nicht her.** Gemeldet an
  /// der Liga-Übersicht: *„Es steht immer wieder ‚Bundesliga, 4. Spieltag‘
  /// dahinter bei jedem einzelnen Zeitslot. Das ist völlig unnötig."* Und das
  /// stimmt: Über der Liste steht bereits „4. SPIELTAG" als Abschnittsmarke,
  /// darunter siebenmal dasselbe. Wettbewerbsübergreifende Listen
  /// (Vereinsseite, Favoriten) behalten ihn — dort wechselt er zwischen
  /// Bundesliga und Pokal und ist die einzige Stelle, an der das steht.
  final TeamFixture? fixture;

  /// Setzt die **Anstoßzeit** neben das Datum. Sie steht dann nicht mehr in
  /// jeder Zeile darunter — bei fünf Samstagsspielen war das fünfmal
  /// dieselbe Zahl, die die Zeilen nicht unterscheidet.
  final bool mitZeit;

  /// **Seit 05.12.2026 ohne Grau** (auf Ansage: „graue Schrift raus,
  /// unnötigen Text weg, wichtige Texte cooler"). Der Tag steht in Versalien
  /// schräg wie die Überschriften („SA 28.11.", „HEUTE", „MORGEN"), die
  /// Uhrzeit als Marke daneben. Der Spieltag der eigenen Liga ist weg — er
  /// unterscheidet in einer Vereinsliste nichts; ein anderer Wettbewerb
  /// (Pokal, Europapokal) steht rechts als eigene Marke, samt Runde.
  @override
  Widget build(BuildContext context) {
    final farben = context.farben;
    final f = fixture;
    final eigener =
        f != null &&
        hauptWettbewerb != null &&
        f.leagueName.toLowerCase() == hauptWettbewerb!.toLowerCase();
    final wettbewerb = f == null || eigener
        ? null
        : [
            kurzerWettbewerb(f.leagueName),
            if (f.leagueName.toLowerCase().contains('pokal')) ?matchdayLabel(f),
          ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 2),
      child: Row(
        children: [
          Text(
            tagesMarke(date, DateTime.now()),
            style: const TextStyle(
              fontSize: Schrift.label,
              fontWeight: Schrift.ueberschriftGewicht,
              fontStyle: Schrift.ueberschriftStil,
              letterSpacing: 0.8,
            ),
          ),
          if (mitZeit) ...[
            const SizedBox(width: 8),
            _Marke(
              text: zeitOffen ? 'Zeit offen' : DateFormat('HH:mm').format(date),
            ),
          ],
          const Spacer(),
          if (wettbewerb != null && wettbewerb.isNotEmpty)
            Flexible(
              child: _Marke(text: wettbewerb.toUpperCase(), farbe: farben.blau),
            ),
        ],
      ),
    );
  }
}

/// „HEUTE", „MORGEN", sonst „SA 28.11." — der Tag eines Spiels als Marke.
String tagesMarke(DateTime tag, DateTime jetzt) {
  final t = DateTime(tag.year, tag.month, tag.day);
  final h = DateTime(jetzt.year, jetzt.month, jetzt.day);
  final abstand = DateTime(t.year, t.month, t.day).difference(h).inHours;
  if (abstand == 0) return 'HEUTE';
  if (abstand > 0 && abstand <= 25) return 'MORGEN';
  if (abstand < 0 && abstand >= -25) return 'GESTERN';
  final wt = DateFormat('E', 'de_DE').format(tag).replaceAll('.', '');
  return '${wt.toUpperCase()} ${DateFormat('d.M.').format(tag)}';
}

/// Kurzform eines Wettbewerbs für die Marke im Spielkopf.
String kurzerWettbewerb(String name) {
  final n = name.toLowerCase();
  if (n.contains('pokal')) return 'Pokal';
  if (n.contains('champions')) return 'CL';
  if (n.contains('europa league')) return 'EL';
  if (n.contains('conference')) return 'ECL';
  return name;
}

class FixtureSectionLabel extends StatelessWidget {
  const FixtureSectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Dieselbe Kapitelmarke wie im Live-Tab: Wort, dann eine Haarlinie bis an
    // den Rand. Zwei Schirme, die dieselbe Liste zeigen, sollen sie auch
    // gleich gliedern.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 2),
      child: Row(
        children: [
          // Seit 05.12.2026 wie die Kapitelmarke: Vordergrundfarbe, schräg.
          Text(
            text.toUpperCase(),
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: Schrift.label,
              fontWeight: Schrift.ueberschriftGewicht,
              fontStyle: Schrift.ueberschriftStil,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              height: 0.8,
              color: scheme.onSurface.withValues(alpha: 0.12),
            ),
          ),
        ],
      ),
    );
  }
}

/// Spieltag- bzw. Pokalrunden-Bezeichnung eines Team-Spiels (null = unbekannt).
String? matchdayLabel(TeamFixture f) {
  if (f.round <= 0) return null;
  final isCup = f.leagueName.toLowerCase().contains('pokal');
  if (isCup) {
    return switch (f.round) {
      1 => '1. Runde',
      2 => '2. Runde',
      3 => 'Achtelfinale',
      4 => 'Viertelfinale',
      5 => 'Halbfinale',
      6 => 'Finale',
      _ => 'Runde ${f.round}',
    };
  }
  return '${f.round}. Spieltag';
}

/// Ein Spiel des Team-Spielplans als **Zeile**, nicht als Karte.
///
/// Wappen an den Außenkanten, die Namen direkt daneben, Uhrzeit oder Ergebnis
/// in der Mitte — dieselbe Anordnung wie im Live-Tab. Vorher war es genau
/// andersherum (Wappen innen, Namen außen) und dazu eine gerahmte Box mit
/// eigener Kopfzeile für Wettbewerb und Spieltag; zwei Schirme, die dieselbe
/// Liste zeigen, fluchteten dadurch nicht miteinander. Was nicht die Partie
/// ist, steht jetzt in der Zeile darüber ([FixtureDateHeader]).
class TeamFixtureCard extends StatelessWidget {
  const TeamFixtureCard({
    super.key,
    required this.fixture,
    this.zeitImKopf = false,
  });

  /// Steht der Anstoß schon im Kopf des Blocks, trägt die Zeile ihn nicht noch
  /// einmal. Statt der Zahl hält ein gedämpfter Strich die Spalte besetzt —
  /// er ist in dieser App ohnehin das Zeichen für „hat noch nicht gespielt",
  /// und ohne ihn liefen die Namen beider Mannschaften an die Ränder
  /// auseinander.
  final bool zeitImKopf;
  final TeamFixture fixture;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final f = fixture;
    final live = f.status == FixtureStatus.live;

    return Material(
      color: live
          ? context.farben.rot.withValues(alpha: 0.07)
          : Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => MatchDetailScreen(fixtureId: f.id)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Row(
            children: [
              TeamBadge(team: f.home, size: 22),
              const SizedBox(width: 9),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    vereinsName(f.home.name),
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: Schrift.ueberschriftGewicht,
                      fontStyle: Schrift.ueberschriftStil,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 58,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Ergebnis in Vordergrundfarbe, live rot; „beendet"
                    // darunter ist weg (05.12.2026) — der Abschnitt
                    // „Vorherige Spiele" sagt es schon.
                    if (f.hasScore)
                      Text(
                        '${f.homeScore}:${f.awayScore}',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: live ? context.farben.rot : null,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      )
                    else if (zeitImKopf)
                      // „VS" statt des grauen Strichs (05.12.2026).
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'VS',
                          style: TextStyle(
                            fontSize: Schrift.label,
                            fontWeight: FontWeight.w900,
                            fontStyle: Schrift.ueberschriftStil,
                            letterSpacing: 0.6,
                          ),
                        ),
                      )
                    else
                      Text(
                        anstossOffen(f.kickoff)
                            ? 'offen'
                            : DateFormat('HH:mm').format(f.kickoff.toLocal()),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    vereinsName(f.away.name),
                    maxLines: 1,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: Schrift.ueberschriftGewicht,
                      fontStyle: Schrift.ueberschriftStil,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              TeamBadge(team: f.away, size: 22),
              SizedBox(
                width: 13,
                child: live
                    ? Align(
                        alignment: Alignment.centerRight,
                        child: PulsingDot(size: 7),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// **Die Quelle kennt die Anstoßzeit noch nicht.** Sportmonks setzt dann
/// Mitternacht UTC — in der App stand „01:00" bzw. „02:00" da, als wäre das
/// ein Anstoß. Kein Spiel einer deutschen Liga beginnt um Mitternacht UTC.
bool anstossOffen(DateTime kickoff) {
  final u = kickoff.toUtc();
  return u.hour == 0 && u.minute == 0;
}

/// **Die Spiele auf einer Fläche** (21.10.2026, auf Ansage: „den
/// Favoriten-Tab cleaner") — dieselbe Form wie im Live-Tab, wo die Spiele
/// eines Wettbewerbs auf dem Kartengrund stehen. Ohne Fläche liefen Köpfe,
/// Zeilen und Haarlinien auf dem schwarzen Grund ineinander.
class SpielFlaeche extends StatelessWidget {
  const SpielFlaeche({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.only(bottom: 4),
    decoration: kartenDeko(context),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

import 'farben.dart';
import 'dart:async';
import 'dart:math' as math;

import '../core/logic/tabellen_zonen.dart';
import 'widgets/zonen_rang.dart';
import 'package:flutter/material.dart';
import 'widgets/skelett.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/models/match_detail.dart';
import '../core/models/models.dart';
import '../features/tippspiel/providers.dart';
import '../features/tippspiel/ui/team_badge.dart';
import 'theme.dart';
import 'widgets/pulsing_dot.dart';
import 'club_screen.dart';
import '../core/util/club_colors.dart';
import 'widgets/jersey_icon.dart';
import 'widgets/leise_reiter.dart';
import 'widgets/schraege_kante.dart';
import 'widgets/uebersicht_bausteine.dart';
import '../features/fantasy/ui/pitch_painter.dart' show pitchGradient;
import 'widgets/tabellen_punkte.dart';
import '../core/data/neu_laden.dart';
import 'widgets/vereins_name.dart';
import 'typografie.dart';

/// Spiel-Detailansicht mit Tabs: Übersicht (Ergebnis, Spielverlauf,
/// Torschützen), Aufstellung, Statistik und (Live-)Tabelle. Quelle: Sportmonks.
class MatchDetailScreen extends ConsumerStatefulWidget {
  const MatchDetailScreen({super.key, required this.fixtureId});

  final String fixtureId;

  @override
  ConsumerState<MatchDetailScreen> createState() => _MatchDetailScreenState();
}

class _MatchDetailScreenState extends ConsumerState<MatchDetailScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Auto-Aktualisierung nur, solange das Spiel läuft.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      final d = ref.read(matchDetailProvider(widget.fixtureId)).valueOrNull;
      if (d?.status == FixtureStatus.live) {
        ref.invalidate(matchDetailProvider(widget.fixtureId));
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() =>
      neuLaden(() => ref.invalidate(matchDetailProvider(widget.fixtureId)));

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(matchDetailProvider(widget.fixtureId));
    return Scaffold(
      appBar: AppBar(title: const Text('Spieldetails')),
      body: detailAsync.when(
        loading: () => const Skelett(),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Spieldaten konnten nicht geladen werden.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _refresh,
                  child: const Text('Erneut laden'),
                ),
              ],
            ),
          ),
        ),
        data: (d) {
          final league = Leagues.bySportmonksKey(d.leagueKey);
          final showTable = league != null && league.id != 'dfb_pokal';
          final titel = <String>[
            'Übersicht',
            if (d.lineups.isNotEmpty) 'Aufstellung',
            if (d.stats.isNotEmpty) 'Statistik',
            if (showTable) 'Tabelle',
          ];
          final views = <Widget>[
            _OverviewTab(detail: d, onRefresh: _refresh),
            if (d.lineups.isNotEmpty) _LineupTab(detail: d),
            if (d.stats.isNotEmpty) _StatsTab(detail: d),
            if (showTable) _TableTab(leagueId: league.id, detail: d),
          ];
          return DefaultTabController(
            length: titel.length,
            child: Column(
              children: [
                _Header(detail: d),
                LeiseReiter(titel: titel, versalien: true, kompakt: true),
                Expanded(child: TabBarView(children: views)),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------
// Kopf: Wappen, Ergebnis/Anstoß, Status
// ---------------------------------------------------------------------
/// **Der Spielkopf** (19.12.2026, Redesign auf Ansage): beide Vereine mit
/// großem Wappen, dazwischen der Stand als schräge Anzeigezahl. Die
/// Vereinsfarben liegen als **Hauch aus den äußeren Ecken** darunter —
/// dieselbe Sprache wie die Kopfkarte des Startbildschirms, nur leiser. Der
/// Zustand steht als schräge Marke unter dem Stand: rot mit Minute, solange
/// es läuft, sonst „ENDE" bzw. der Anstoßtag.
class _Header extends StatelessWidget {
  const _Header({required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final f = context.farben;
    final live = d.status == FixtureStatus.live;
    final hell = context.istHell;
    final heim = clubColors(d.home.name, fallback: _ersatzHeim).primary;
    final gast = clubColors(d.away.name, fallback: _ersatzGast).primary;
    final staerke = hell ? 0.08 : 0.14;

    final zahl = TextStyle(
      fontSize: 52,
      height: 1,
      fontWeight: Schrift.ueberschriftGewicht,
      fontStyle: Schrift.ueberschriftStil,
      letterSpacing: -1,
      color: live ? f.rot : f.vorne,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final mitte = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (d.hasScore)
          Text('${d.homeScore}:${d.awayScore}', style: zahl)
        else
          Text(
            DateFormat('HH:mm').format(d.kickoff.toLocal()),
            style: zahl.copyWith(fontSize: 40, color: f.vorne),
          ),
        const SizedBox(height: Abstand.s),
        _ZustandsMarke(detail: d),
        if (d.halfTime != null && d.hasScore) ...[
          const SizedBox(height: Abstand.halb),
          Text(
            'HZ ${d.halfTime!.$1}:${d.halfTime!.$2}',
            style: TextStyle(
              fontSize: Schrift.label,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: MatchUpColors.gedaempft(!hell),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            heim.withValues(alpha: staerke),
            Colors.transparent,
            Colors.transparent,
            gast.withValues(alpha: staerke),
          ],
          stops: const [0, 0.38, 0.62, 1],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _TeamColumn(team: d.home)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: mitte,
            ),
            Expanded(child: _TeamColumn(team: d.away)),
          ],
        ),
      ),
    );
  }
}

const _ersatzHeim = ClubColors(MatchUpColors.green, Color(0xFF0E2C1A));
const _ersatzGast = ClubColors(Color(0xFF5B9DF9), Color(0xFF12294A));

/// Vereinsfarbe als **einfarbiges** Trikot: Zweitfarbe = Grundfarbe.
ClubColors _einfarbig(TeamRef team, ClubColors ersatz) {
  final c = clubColors(team.name, fallback: ersatz);
  return ClubColors(c.primary, c.primary);
}

/// Schräge Marke unter dem Stand: Minute (live), „ENDE" oder Anstoßtag.
class _ZustandsMarke extends StatelessWidget {
  const _ZustandsMarke({required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final f = context.farben;
    final scheme = Theme.of(context).colorScheme;
    final live = d.status == FixtureStatus.live;
    // **Statt „LIVE" steht hier, wie weit das Spiel ist.** In der Pause läuft
    // keine Uhr — dann „HALBZEIT"; fehlt beides, bleibt es beim Wort.
    final text = live
        ? (d.minute != null
              ? "${d.minute}'"
              : d.istPause
              ? 'HALBZEIT'
              : 'LIVE')
        : d.status == FixtureStatus.finished
        ? 'ENDE'
        : DateFormat(
            'EE d.M.',
            'de_DE',
          ).format(d.kickoff.toLocal()).replaceAll('.,', '').toUpperCase();
    final farbe = live ? f.rot : scheme.onSurface;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const SchraegeKante(neigung: 5, radius: 3),
        color: live
            ? f.rot.withValues(alpha: 0.16)
            : scheme.surfaceContainerHighest,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (live) ...[
              const PulsingDot(size: 6),
              const SizedBox(width: Abstand.halb),
            ],
            Text(
              text,
              style: TextStyle(
                fontSize: Schrift.label,
                fontWeight: Schrift.ueberschriftGewicht,
                fontStyle: Schrift.ueberschriftStil,
                letterSpacing: 0.8,
                color: farbe,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TeamColumn extends StatelessWidget {
  const _TeamColumn({required this.team});
  final TeamRef team;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Wappen öffnet die Vereinsseite.
        ClubLink(
          team: team,
          child: TeamBadge(team: team, size: 52),
        ),
        const SizedBox(height: Abstand.s),
        Text(
          vereinsName(team.name),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: Schrift.text,
            fontWeight: Schrift.ueberschriftGewicht,
            letterSpacing: 0.3,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------
// Übersicht: Zusatzergebnisse, Spielort, Spielverlauf
// ---------------------------------------------------------------------
class _OverviewTab extends StatelessWidget {
  const _OverviewTab({required this.detail, required this.onRefresh});
  final MatchDetail detail;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 32),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _ResultLines(detail: d),
          const LeiseMarke('Spielverlauf'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _Timeline(detail: d),
          ),
          if (d.stadium != null || d.city != null) ...[
            const SizedBox(height: Abstand.l),
            _Location(stadium: d.stadium, city: d.city),
          ],
        ],
      ),
    );
  }
}

/// Nach Verlängerung / Elfmeterschießen, sofern vorhanden — als schräge
/// Marken. Die Halbzeit steht im Kopf und als Trenner im Verlauf.
class _ResultLines extends StatelessWidget {
  const _ResultLines({required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context) {
    final lines = <(String, (int, int))>[
      if (detail.afterExtraTime != null) ('n. Verl.', detail.afterExtraTime!),
      if (detail.penalties != null) ('i. E.', detail.penalties!),
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          for (final (label, (h, a)) in lines)
            _SchraegeMarke(text: '${label.toUpperCase()}  $h:$a'),
        ],
      ),
    );
  }
}

/// Kleine schräge Marke in Versalien — Halbzeit, Verlängerung, Anpfiff.
class _SchraegeMarke extends StatelessWidget {
  const _SchraegeMarke({required this.text, this.farbe, this.flaeche});
  final String text;
  final Color? farbe;
  final Color? flaeche;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const SchraegeKante(neigung: 5, radius: 3),
        color: flaeche ?? scheme.surfaceContainerHighest,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Text(
          text,
          style: TextStyle(
            fontSize: Schrift.label,
            fontWeight: Schrift.ueberschriftGewicht,
            fontStyle: Schrift.ueberschriftStil,
            letterSpacing: 0.8,
            color: farbe ?? scheme.onSurface,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class _Location extends StatelessWidget {
  const _Location({this.stadium, this.city});
  final String? stadium;
  final String? city;

  @override
  Widget build(BuildContext context) {
    final leise = MatchUpColors.gedaempft(!context.istHell);
    final text = [
      stadium,
      city,
    ].where((e) => e != null && e.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.place_outlined, size: 16, color: leise),
          const SizedBox(width: Abstand.halb),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: Schrift.label,
                fontWeight: FontWeight.w700,
                color: leise,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// **Chronologischer Spielverlauf** an einer Mittelachse: die Minute als
/// schräge Marke in der Mitte, Heim links, Gast rechts. Halbzeit und Abpfiff
/// stehen als Trenner auf der Achse.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context) {
    // Relevante Ereignisse — gelbe Karten bewusst nicht im Verlauf (die stehen
    // an den Spielern in der Aufstellung).
    final events = [
      for (final e in detail.events)
        if (_iconFor(e.type) != null && _typ(e.type) != 'yellowcard') e,
    ];
    if (events.isEmpty) {
      final msg = detail.status == FixtureStatus.scheduled
          ? 'Das Spiel hat noch nicht begonnen.'
          : 'Keine Verlaufsdaten verfügbar.';
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          msg,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }
    final ht = detail.halfTime;
    final zeilen = <Widget>[];
    var pauseGesetzt = false;
    for (final e in events) {
      if (!pauseGesetzt && ht != null && e.minute > 45) {
        zeilen.add(_AchsenTrenner(text: 'HALBZEIT  ${ht.$1}:${ht.$2}'));
        pauseGesetzt = true;
      }
      zeilen.add(_EventRow(event: e));
    }
    if (!pauseGesetzt && ht != null && detail.status != FixtureStatus.live) {
      zeilen.add(_AchsenTrenner(text: 'HALBZEIT  ${ht.$1}:${ht.$2}'));
    }
    if (detail.status == FixtureStatus.finished && detail.hasScore) {
      zeilen.add(
        _AchsenTrenner(
          text: 'ABPFIFF  ${detail.homeScore}:${detail.awayScore}',
          stark: true,
        ),
      );
    }
    final achse = Theme.of(context).dividerColor;
    return Stack(
      children: [
        Positioned.fill(
          child: Center(child: Container(width: 1, color: achse)),
        ),
        Column(children: zeilen),
      ],
    );
  }
}

/// Trenner auf der Mittelachse („HALBZEIT 2:0", „ABPFIFF 3:2").
class _AchsenTrenner extends StatelessWidget {
  const _AchsenTrenner({required this.text, this.stark = false});
  final String text;
  final bool stark;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: _SchraegeMarke(
          text: text,
          flaeche: stark ? scheme.onSurface : scheme.surfaceContainerHighest,
          farbe: stark ? scheme.surface : scheme.onSurface,
        ),
      ),
    );
  }
}

/// **Ereignistyp auf eine vergleichbare Form bringen.**
///
/// Sportmonks schreibt die Typen als Klartext mit Grossbuchstaben und
/// Leerzeichen: `Goal`, `Yellowcard`, **`Own Goal`**. Der Abgleich lief nur
/// ueber `toLowerCase()` und verglich mit `'owngoal'` — aus „Own Goal" wird so
/// aber „own goal" **mit Leerzeichen**, und das traf nie zu. `_iconFor` gab
/// `null` zurueck, und der Spielverlauf filtert genau daran: **Jedes Eigentor
/// fehlte in der Zeitleiste.** Gemeldet an Dortmund gegen HSV, wo das 2:0
/// schlicht nicht dastand.
///
/// Deshalb wird jetzt alles entfernt, was zwischen den Woertern stehen kann.
/// Das haelt auch, wenn die Quelle morgen `Yellow Card` statt `Yellowcard`
/// schreibt — der Fehler waere sonst derselbe, nur an anderer Stelle.
String _typ(String roh) => roh.toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');

/// Symbol je Ereignistyp; null = nicht anzeigen.
///
/// Öffentlich als [matchEventIcon], damit der Test die Schreibweisen der
/// Quelle prüfen kann, ohne den halben Schirm zu bauen.
IconData? matchEventIcon(String type) => _iconFor(type);

IconData? _iconFor(String type) {
  switch (_typ(type)) {
    case 'goal':
    case 'owngoal':
    case 'penalty':
      return Icons.sports_soccer_outlined;
    case 'yellowcard':
    case 'yellowredcard':
    case 'redcard':
      return Icons.rectangle;
    case 'substitution':
      return Icons.swap_horiz;
    case 'var':
      return Icons.tv_outlined;
    default:
      return null;
  }
}

/// Eine Zeile im Verlauf: Minute als schräge Marke auf der Achse, das
/// Ereignis auf der Seite seiner Mannschaft, das Symbol zur Achse hin.
class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});
  final MatchEvent event;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final f = context.farben;
    final leise = MatchUpColors.gedaempft(!context.istHell);
    final e = event;
    final t = _typ(e.type);
    final isGoal = t.contains('goal') || t == 'penalty';
    // **Ein Eigentor ist kein Treffer für die eigene Mannschaft**, und die
    // Zeile darf es nicht so aussehen lassen: Der Ball ist rot statt grün,
    // darunter steht das Wort, und ein Vorlagengeber wird nicht genannt.
    // Sportmonks führt dort naemlich trotzdem einen `related`-Spieler — beim
    // Eigentor waere das eine Vorlage zum eigenen Tor.
    final eigentor = t == 'owngoal';
    final color = switch (t) {
      'yellowcard' => f.gold,
      'redcard' || 'yellowredcard' => f.rot,
      'owngoal' => f.rot,
      'goal' || 'penalty' => f.gruen,
      _ => leise,
    };
    // Wechsel: grüner Pfeil rein, roter Pfeil raus.
    final Widget icon = t == 'substitution'
        ? const _SubArrows()
        : t.contains('card')
        ? Transform.rotate(
            angle: 0.12,
            child: Container(
              width: 10,
              height: 14,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          )
        : Icon(_iconFor(e.type) ?? Icons.circle, size: 18, color: color);

    final links = e.forHomeTeam;
    final ausrichtung = links
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;
    final textAusrichtung = links ? TextAlign.end : TextAlign.start;
    final zusatz = eigentor
        ? 'Eigentor'
        : t == 'penalty'
        ? 'Elfmeter'
        : e.related == null
        ? null
        : t == 'substitution'
        ? 'für ${e.related}'
        : e.related!;
    final stand = isGoal ? e.result : null;
    final label = Column(
      crossAxisAlignment: ausrichtung,
      children: [
        Text(
          e.player ?? e.type,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: textAusrichtung,
          style: TextStyle(
            fontSize: Schrift.text,
            height: 1.2,
            fontWeight: isGoal ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        if (stand != null || zusatz != null)
          Text.rich(
            TextSpan(
              children: [
                if (stand != null)
                  TextSpan(
                    text: stand,
                    style: TextStyle(
                      fontWeight: Schrift.ueberschriftGewicht,
                      fontStyle: Schrift.ueberschriftStil,
                      color: f.vorne,
                    ),
                  ),
                if (stand != null && zusatz != null)
                  const TextSpan(text: ' · '),
                if (zusatz != null)
                  TextSpan(
                    text: zusatz,
                    style: TextStyle(color: eigentor ? f.rot : leise),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: textAusrichtung,
            style: TextStyle(
              fontSize: Schrift.label,
              fontWeight: FontWeight.w700,
              color: leise,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
    final minute = SizedBox(
      width: 52,
      child: Center(
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: const SchraegeKante(neigung: 4, radius: 3),
            color: isGoal
                ? color.withValues(alpha: 0.18)
                : scheme.surfaceContainerHighest,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(
              e.extra != null ? "${e.minute}+${e.extra}'" : "${e.minute}'",
              style: TextStyle(
                fontSize: Schrift.label,
                fontWeight: Schrift.ueberschriftGewicht,
                fontStyle: Schrift.ueberschriftStil,
                color: isGoal ? color : scheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
    final seite = Row(
      mainAxisAlignment: links
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      children: links
          ? [Flexible(child: label), const SizedBox(width: Abstand.s), icon]
          : [icon, const SizedBox(width: Abstand.s), Flexible(child: label)],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(child: links ? seite : const SizedBox()),
          minute,
          Expanded(child: links ? const SizedBox() : seite),
        ],
      ),
    );
  }
}

/// Wechsel-Symbol: grüner Pfeil (rein) über rotem Pfeil (raus).
class _SubArrows extends StatelessWidget {
  const _SubArrows();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 16,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.arrow_upward, size: 12, color: context.farben.gruen),
          Icon(Icons.arrow_downward, size: 12, color: context.farben.rot),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------
// Aufstellung
// ---------------------------------------------------------------------
/// Wer wurde gewechselt? Aus den Ereignissen abgeleitet.
///
/// Sportmonks führt beim Wechsel den **Eingewechselten** als `player` und den
/// **Ausgewechselten** als `related`. Die ID des Ausgewechselten liefert die
/// Edge Function erst seit der Ergänzung um `related_player_id`; solange eine
/// ältere Version ausgeliefert ist, fehlt sie. Deshalb wird zusätzlich über
/// den Namen aufgelöst — sonst bliebe das Symbol bei den Ausgewechselten aus.
class Substitutions {
  const Substitutions({
    required this.offIds,
    required this.onFor,
    this.onMinute = const {},
  });

  /// Spieler-IDs, die vom Feld gingen.
  final Set<int> offIds;

  /// Eingewechselter (Spieler-ID) → Name dessen, für den er kam.
  final Map<int, String> onFor;

  /// Eingewechselter (Spieler-ID) → Minute der Einwechslung.
  final Map<int, String> onMinute;

  static Substitutions from(
    List<MatchEvent> events,
    List<LineupPlayer> lineups,
  ) {
    final offIds = <int>{};
    final onFor = <int, String>{};
    final onMinute = <int, String>{};
    // Namensindex nur als Rückfall, wenn die Ereignis-ID fehlt.
    final idByName = <String, int>{
      for (final p in lineups)
        if (p.playerId != null) p.name.toLowerCase().trim(): p.playerId!,
    };
    for (final e in events) {
      if (_typ(e.type) != 'substitution') continue;
      final inId = e.playerId;
      final outName = e.related;
      if (inId != null && outName != null && outName.isNotEmpty) {
        onFor[inId] = outName;
      }
      if (inId != null) {
        onMinute[inId] = e.extra != null
            ? "${e.minute}+${e.extra}'"
            : "${e.minute}'";
      }
      final outId =
          e.relatedPlayerId ?? idByName[(outName ?? '').toLowerCase().trim()];
      if (outId != null) offIds.add(outId);
    }
    return Substitutions(offIds: offIds, onFor: onFor, onMinute: onMinute);
  }
}

class _LineupTab extends StatelessWidget {
  const _LineupTab({required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    List<LineupPlayer> pick(bool home, bool starting) => [
      for (final p in d.lineups)
        if (p.forHomeTeam == home && p.starting == starting) p,
    ]..sort((a, b) => (a.position ?? 99).compareTo(b.position ?? 99));
    final startHome = pick(true, true);
    final startAway = pick(false, true);
    // Karten und Tore je Spieler (aus den Events) für die Anzeige am Feld.
    final yellow = <int>{};
    final red = <int>{};
    final tore = <int, int>{};
    for (final e in d.events) {
      final id = e.playerId;
      if (id == null) continue;
      final t = _typ(e.type);
      if (t == 'yellowcard') yellow.add(id);
      if (t == 'redcard' || t == 'yellowredcard') red.add(id);
      if (t == 'goal' || t == 'penalty') tore[id] = (tore[id] ?? 0) + 1;
    }
    final subs = Substitutions.from(d.events, d.lineups);
    // Feld nur zeigen, wenn Rasterpositionen vorhanden sind.
    final hasGrid =
        startHome.any((p) => p.row != null) &&
        startAway.any((p) => p.row != null);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      children: [
        if (hasGrid) ...[
          PitchLineup(
            home: startHome,
            away: startAway,
            homeTeam: d.home,
            awayTeam: d.away,
            yellow: yellow,
            red: red,
            tore: tore,
            homeFormation: d.homeFormation,
            awayFormation: d.awayFormation,
            subs: subs,
          ),
        ] else
          LineupBlock(
            title: 'Startelf',
            home: startHome,
            away: startAway,
            homeTeam: d.home,
            awayTeam: d.away,
            subs: subs,
          ),
        const SizedBox(height: Abstand.s),
        LineupBlock(
          title: 'Bank',
          home: pick(true, false),
          away: pick(false, false),
          homeTeam: d.home,
          awayTeam: d.away,
          subs: subs,
        ),
      ],
    );
  }
}

/// Startelf beider Teams auf einem Fußballfeld (Heim oben, Auswärts unten),
/// positioniert nach dem Formationsraster; Karten, Tore und Auswechslungen
/// am Spieler.
///
/// **Seit 19.12.2026 im Rasen der App** (`pitchGradient`, Mähstreifen,
/// Lichtkegel) statt im flachen Grün, die Namen auf schrägen Schildern wie
/// im Kader.
class PitchLineup extends StatelessWidget {
  const PitchLineup({
    super.key,
    required this.home,
    required this.away,
    required this.homeTeam,
    required this.awayTeam,
    required this.yellow,
    required this.red,
    this.tore = const {},
    this.homeFormation,
    this.awayFormation,
    this.subs,
  });

  final List<LineupPlayer> home;
  final List<LineupPlayer> away;
  final TeamRef homeTeam;
  final TeamRef awayTeam;
  final Set<int> yellow;
  final Set<int> red;

  /// Spieler-ID → Tore im Spiel (Eigentore zählen nicht).
  final Map<int, int> tore;
  final String? homeFormation;
  final String? awayFormation;
  final Substitutions? subs;

  // **Einfarbige Trikots** (19.12.2026, auf Ansage): Ärmel und Kragen in
  // der Grundfarbe.
  ClubColors get _homeColors => _einfarbig(homeTeam, _ersatzHeim);
  ClubColors get _awayColors => _einfarbig(awayTeam, _ersatzGast);

  List<Widget> _place(List<LineupPlayer> players, bool isHome) {
    final rows = <int, List<LineupPlayer>>{};
    for (final p in players) {
      rows.putIfAbsent(p.row ?? 1, () => []).add(p);
    }
    final keys = rows.keys.toList()..sort();
    final maxRow = keys.isEmpty ? 1 : keys.last;
    final out = <Widget>[];
    for (final r in keys) {
      final line = rows[r]!..sort((a, b) => (a.col ?? 0).compareTo(b.col ?? 0));
      final n = line.length;
      // Heim spielt **oben**, Auswärts unten. Reihe 1 ist jeweils der Torwart
      // und steht am eigenen Tor: bei Heim ganz oben, bei Auswärts ganz unten.
      final double yf = maxRow <= 1
          ? (isHome ? 0.1 : 0.9)
          : (isHome
                ? 0.07 + (r - 1) / (maxRow - 1) * (0.43 - 0.07)
                : 0.93 - (r - 1) / (maxRow - 1) * (0.93 - 0.57));
      for (var i = 0; i < n; i++) {
        final p = line[i];
        final xf = (i + 1) / (n + 1);
        final id = p.playerId;
        final card = id != null && red.contains(id)
            ? MatchUpColors.red
            : (id != null && yellow.contains(id)
                  ? const Color(0xFFFFC83D)
                  : null);
        out.add(
          Align(
            alignment: Alignment(xf * 2 - 1, yf * 2 - 1),
            child: _PlayerMarker(
              player: p,
              colors: isHome ? _homeColors : _awayColors,
              card: card,
              tore: id == null ? 0 : (tore[id] ?? 0),
              // Ausgewechselt: Pfeil nach unten am Trikot.
              subbedOff: id != null && (subs?.offIds.contains(id) ?? false),
            ),
          ),
        );
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return DunkleInsel(
      child: AspectRatio(
        aspectRatio: 0.66,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Ecke.gross),
          child: DecoratedBox(
            decoration: const BoxDecoration(gradient: pitchGradient),
            child: Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _PitchPainter())),
                // Wer spielt wo: Heim oben, Auswärts unten — ohne die
                // Beschriftung muss man die Trikotfarben raten. Die Formation
                // steht gleich mit dabei, statt über dem Feld zu schweben.
                Positioned(
                  top: 8,
                  left: 12,
                  right: 12,
                  child: _SideLabel(
                    team: homeTeam,
                    colors: _homeColors,
                    formation: homeFormation,
                    alignEnd: false,
                  ),
                ),
                Positioned(
                  bottom: 8,
                  left: 12,
                  right: 12,
                  child: _SideLabel(
                    team: awayTeam,
                    colors: _awayColors,
                    formation: awayFormation,
                    alignEnd: true,
                  ),
                ),
                ..._place(home, true),
                ..._place(away, false),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kurzname (Nachname) für die Anzeige am Feld.
String _shortName(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  return parts.isEmpty ? name : parts.last;
}

/// Beschriftung einer Spielfeldhälfte: schräges dunkles Schild mit
/// Vereinsfarbe, Name und Formation.
class _SideLabel extends StatelessWidget {
  const _SideLabel({
    required this.team,
    required this.colors,
    required this.alignEnd,
    this.formation,
  });
  final TeamRef team;
  final ClubColors colors;
  final bool alignEnd;
  final String? formation;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: alignEnd
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      children: [
        DecoratedBox(
          // Dunkler Grund statt der Trikotfarbe: Auf dem Rasen wäre ein
          // weißes oder gelbes Feld zu laut, und helle Vereinsfarben trügen
          // keinen lesbaren Text. Die Farbe läuft als Strich an der Kante.
          decoration: ShapeDecoration(
            color: Colors.black.withValues(alpha: 0.5),
            shape: SchraegeKante(
              neigung: 6,
              radius: 3,
              strich: colors.primary,
              strichLinks: !alignEnd,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  vereinsName(team.name),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: Schrift.label,
                    fontWeight: Schrift.ueberschriftGewicht,
                    letterSpacing: 0.5,
                  ),
                ),
                if (formation != null && formation!.isNotEmpty) ...[
                  const SizedBox(width: Abstand.s),
                  Text(
                    formation!,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.7),
                      fontSize: Schrift.label,
                      fontWeight: Schrift.ueberschriftGewicht,
                      fontStyle: Schrift.ueberschriftStil,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Wechsel-Marke: grüner Pfeil nach oben = eingewechselt, roter nach unten =
/// ausgewechselt. Dieselbe Farbsprache wie im Spielverlauf ([_SubArrows]),
/// nur als einzelner Pfeil, weil hier je Spieler nur eine Richtung gilt.
class _SubBadge extends StatelessWidget {
  const _SubBadge({required this.incoming, this.size = 14});
  final bool incoming;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: MatchUpColors.base,
        shape: BoxShape.circle,
        border: Border.all(
          color: incoming ? MatchUpColors.green : MatchUpColors.red,
          width: 1.2,
        ),
      ),
      child: Icon(
        incoming ? Icons.arrow_upward : Icons.arrow_downward,
        size: size * 0.72,
        color: incoming ? MatchUpColors.green : MatchUpColors.red,
      ),
    );
  }
}

/// Tor-Marke am Trikot: Ball, bei mehreren Toren mit Zahl.
class _TorBadge extends StatelessWidget {
  const _TorBadge({required this.anzahl});
  final int anzahl;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 15,
      padding: EdgeInsets.symmetric(horizontal: anzahl > 1 ? 2 : 0),
      constraints: const BoxConstraints(minWidth: 15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.black54, width: 0.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.sports_soccer, size: 12, color: Colors.black),
          if (anzahl > 1)
            Text(
              '$anzahl',
              style: const TextStyle(
                fontSize: Schrift.mikro,
                fontWeight: FontWeight.w900,
                color: Colors.black,
              ),
            ),
        ],
      ),
    );
  }
}

class _PlayerMarker extends StatelessWidget {
  const _PlayerMarker({
    required this.player,
    required this.colors,
    this.card,
    this.tore = 0,
    this.subbedOff = false,
  });
  final LineupPlayer player;
  final ClubColors colors;
  final Color? card;
  final int tore;

  /// Spieler wurde ausgewechselt — roter Pfeil nach unten am Trikot.
  final bool subbedOff;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 66,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              JerseyIcon(colors: colors, number: player.number, size: 32),
              if (subbedOff)
                const Positioned(
                  left: -6,
                  bottom: -2,
                  child: _SubBadge(incoming: false),
                ),
              if (tore > 0)
                Positioned(right: -16, top: 8, child: _TorBadge(anzahl: tore)),
              if (card != null)
                Positioned(
                  left: -2,
                  top: -2,
                  child: Transform.rotate(
                    angle: 0.12,
                    child: Container(
                      width: 9,
                      height: 12,
                      decoration: BoxDecoration(
                        color: card,
                        borderRadius: BorderRadius.circular(2),
                        border: Border.all(color: Colors.black26, width: 0.5),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          // Namensschild: schräg und dunkel wie die Schilder im Kader.
          DecoratedBox(
            decoration: ShapeDecoration(
              color: Colors.black.withValues(alpha: 0.55),
              shape: const SchraegeKante(neigung: 4, radius: 2),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              child: Text(
                _shortName(player.name),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: Schrift.label,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Zeichnet ein ganzes Feld: Mähstreifen, Außenlinie, Mittellinie,
/// Mittelkreis, Straf- und Torräume, Elfmeterpunkte.
class _PitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Mähstreifen: zwölf Bahnen quer, jede zweite eine Spur heller.
    final bahn = h / 12;
    final streifen = Paint()..color = Colors.white.withValues(alpha: 0.025);
    for (var i = 0; i < 12; i += 2) {
      canvas.drawRect(Rect.fromLTWH(0, i * bahn, w, bahn), streifen);
    }
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.26)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final m = w * 0.04;
    final rect = Rect.fromLTRB(m, m, w - m, h - m);
    canvas.drawRect(rect, line);
    // Mittellinie + Mittelkreis.
    canvas.drawLine(Offset(m, h / 2), Offset(w - m, h / 2), line);
    canvas.drawCircle(Offset(w / 2, h / 2), w * 0.13, line);
    final punkt = Paint()..color = Colors.white.withValues(alpha: 0.26);
    canvas.drawCircle(Offset(w / 2, h / 2), 2, punkt);
    // Straf- und Torräume oben und unten, Elfmeterpunkte.
    final boxW = w * 0.5, boxH = h * 0.13;
    final torW = w * 0.24, torH = h * 0.05;
    for (final oben in [true, false]) {
      final y = oben ? m : h - m - boxH;
      final ty = oben ? m : h - m - torH;
      canvas.drawRect(Rect.fromLTWH((w - boxW) / 2, y, boxW, boxH), line);
      canvas.drawRect(Rect.fromLTWH((w - torW) / 2, ty, torW, torH), line);
      final py = oben ? m + boxH * 0.72 : h - m - boxH * 0.72;
      canvas.drawCircle(Offset(w / 2, py), 1.6, punkt);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Zwei Mannschaftslisten nebeneinander (Bank, bzw. Startelf ohne Raster).
///
/// Links Heim, rechts Auswärts — mit Kopfzeile je Spalte, damit erkennbar
/// bleibt, welche Seite zu wem gehört.
class LineupBlock extends StatelessWidget {
  const LineupBlock({
    super.key,
    required this.title,
    required this.home,
    required this.away,
    required this.homeTeam,
    required this.awayTeam,
    this.subs,
  });
  final String title;
  final List<LineupPlayer> home;
  final List<LineupPlayer> away;
  final TeamRef homeTeam;
  final TeamRef awayTeam;
  final Substitutions? subs;

  @override
  Widget build(BuildContext context) {
    if (home.isEmpty && away.isEmpty) return const SizedBox.shrink();
    final heimFarben = _einfarbig(homeTeam, _ersatzHeim);
    final auswFarben = _einfarbig(awayTeam, _ersatzGast);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: Schrift.label,
              fontWeight: Schrift.ueberschriftGewicht,
              fontStyle: Schrift.ueberschriftStil,
              letterSpacing: 1,
              color: MatchUpColors.gedaempft(!context.istHell),
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: _TeamColumnHeader(
                team: homeTeam,
                colors: heimFarben,
                alignEnd: false,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _TeamColumnHeader(
                team: awayTeam,
                colors: auswFarben,
                alignEnd: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: Abstand.s),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _PlayerList(
                players: home,
                colors: heimFarben,
                alignEnd: false,
                subs: subs,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _PlayerList(
                players: away,
                colors: auswFarben,
                alignEnd: true,
                subs: subs,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Spaltenkopf einer Mannschaftsliste: Wappen und Name, darunter ein
/// schräger Strich in der Trikotfarbe.
class _TeamColumnHeader extends StatelessWidget {
  const _TeamColumnHeader({
    required this.team,
    required this.colors,
    required this.alignEnd,
  });
  final TeamRef team;
  final ClubColors colors;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final inhalt = [
      TeamBadge(team: team, size: 20),
      const SizedBox(width: Abstand.s),
      Flexible(
        child: Text(
          vereinsName(team.name),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: alignEnd ? TextAlign.end : TextAlign.start,
          style: TextStyle(
            fontSize: Schrift.label,
            fontWeight: Schrift.ueberschriftGewicht,
            letterSpacing: 0.5,
            color: scheme.onSurface,
          ),
        ),
      ),
    ];
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: alignEnd
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: alignEnd ? inhalt.reversed.toList() : inhalt,
        ),
        const SizedBox(height: Abstand.s),
        SizedBox(
          height: 3,
          width: double.infinity,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: colors.primary,
              shape: const SchraegeKante(neigung: 3, radius: 1),
            ),
          ),
        ),
      ],
    );
  }
}

class _PlayerList extends StatelessWidget {
  const _PlayerList({
    required this.players,
    required this.colors,
    required this.alignEnd,
    this.subs,
  });
  final List<LineupPlayer> players;
  final ClubColors colors;
  final bool alignEnd;
  final Substitutions? subs;

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final leise = MatchUpColors.gedaempft(!context.istHell);
    // Die Nummer sitzt auf einem kleinen Trikot in Vereinsfarbe — dieselbe
    // Sprache wie auf dem Spielfeld, damit die Bank dazu passt.
    Widget nummer(int? n) => JerseyIcon(colors: colors, number: n, size: 26);

    Widget zeile(LineupPlayer p) {
      // Eingewechselte bleiben in der Bank-Liste stehen; darunter steht, für
      // wen sie kamen, und die Minute als grüne Marke.
      final id = p.playerId;
      final fuer = id == null ? null : subs?.onFor[id];
      final minute = id == null ? null : subs?.onMinute[id];
      final eingewechselt = fuer != null || minute != null;
      final ausrichtung = alignEnd ? TextAlign.end : TextAlign.start;
      final name = Column(
        crossAxisAlignment: alignEnd
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            p.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: ausrichtung,
            style: TextStyle(
              fontSize: Schrift.text,
              fontWeight: eingewechselt ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          if (eingewechselt)
            Text(
              [
                ?minute,
                if (fuer != null) 'für ${_shortName(fuer)}',
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: ausrichtung,
              style: TextStyle(
                fontSize: Schrift.label,
                fontWeight: FontWeight.w700,
                color: f.gruen,
              ),
            ),
        ],
      );
      final inhalt = <Widget>[
        Opacity(opacity: eingewechselt ? 1 : 0.7, child: nummer(p.number)),
        const SizedBox(width: Abstand.s),
        Expanded(child: name),
        if (eingewechselt)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: _SubBadge(incoming: true, size: 13),
          ),
      ];
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: eingewechselt ? null : leise),
          child: Row(children: alignEnd ? inhalt.reversed.toList() : inhalt),
        ),
      );
    }

    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [for (final p in players) zeile(p)],
    );
  }
}

// ---------------------------------------------------------------------
// Statistik
// ---------------------------------------------------------------------
/// **Statistik** (19.12.2026, Redesign auf Ansage): oben die Vereine,
/// darunter je Wert eine Zeile mit
/// zwei Balken, die von der Mitte nach außen wachsen. Wer vorn liegt, steht
/// weiß und grün, der andere leise — Rot gibt es hier nicht, weniger Ecken
/// sind kein Fehler.
class _StatsTab extends StatelessWidget {
  const _StatsTab({required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _StatKopf(home: detail.home, away: detail.away),
        for (final s in detail.stats) _StatRow(stat: s),
      ],
    );
  }
}

class _StatKopf extends StatelessWidget {
  const _StatKopf({required this.home, required this.away});
  final TeamRef home;
  final TeamRef away;

  @override
  Widget build(BuildContext context) {
    Widget seite(TeamRef t, bool rechts) {
      final teile = [
        TeamBadge(team: t, size: 24),
        const SizedBox(width: Abstand.s),
        Flexible(
          child: Text(
            vereinsName(t.name),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: Schrift.label,
              fontWeight: Schrift.ueberschriftGewicht,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ];
      return Row(
        mainAxisAlignment: rechts
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: rechts ? teile.reversed.toList() : teile,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Expanded(child: seite(home, false)),
          const SizedBox(width: 16),
          Expanded(child: seite(away, true)),
        ],
      ),
    );
  }
}

String _wert(num v) => v is int || v == v.roundToDouble()
    ? '${v.round()}'
    : v.toStringAsFixed(1).replaceAll('.', ',');

class _Balken extends StatelessWidget {
  const _Balken({required this.farbe});
  final Color farbe;

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: DecoratedBox(
      decoration: ShapeDecoration(
        color: farbe,
        shape: const SchraegeKante(neigung: 4, radius: 2),
      ),
    ),
  );
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.stat});
  final MatchStat stat;

  @override
  Widget build(BuildContext context) {
    final f = context.farben;
    final leise = MatchUpColors.gedaempft(!context.istHell);
    final spur = Theme.of(context).colorScheme.surfaceContainerHighest;
    final groesser = math.max(stat.home, stat.away).toDouble();
    final heimAnteil = groesser <= 0 ? 0.0 : stat.home / groesser;
    final gastAnteil = groesser <= 0 ? 0.0 : stat.away / groesser;
    final heimVorn = stat.home > stat.away;
    final gastVorn = stat.away > stat.home;
    TextStyle zahl(bool vorn) => TextStyle(
      fontSize: Schrift.titel,
      fontWeight: Schrift.ueberschriftGewicht,
      fontStyle: Schrift.ueberschriftStil,
      color: vorn ? f.vorne : leise,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget balken(double anteil, bool vorn, bool nachLinks) => SizedBox(
      height: 6,
      child: Stack(
        children: [
          Positioned.fill(child: _Balken(farbe: spur)),
          FractionallySizedBox(
            alignment: nachLinks ? Alignment.centerRight : Alignment.centerLeft,
            widthFactor: anteil.clamp(0.0, 1.0),
            child: _Balken(
              farbe: vorn ? f.gruen : f.vorne.withValues(alpha: 0.35),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 56,
                child: Text(_wert(stat.home), style: zahl(heimVorn)),
              ),
              Expanded(
                child: Text(
                  stat.label.toUpperCase(),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Schrift.label,
                    fontWeight: Schrift.ueberschriftGewicht,
                    letterSpacing: 0.8,
                    color: leise,
                  ),
                ),
              ),
              SizedBox(
                width: 56,
                child: Text(
                  _wert(stat.away),
                  textAlign: TextAlign.end,
                  style: zahl(gastVorn),
                ),
              ),
            ],
          ),
          const SizedBox(height: Abstand.s),
          Row(
            children: [
              Expanded(child: balken(heimAnteil, heimVorn, true)),
              const SizedBox(width: Abstand.s),
              Expanded(child: balken(gastAnteil, gastVorn, false)),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------
// (Live-)Tabelle
// ---------------------------------------------------------------------
class _TableTab extends ConsumerWidget {
  const _TableTab({required this.leagueId, required this.detail});
  final String leagueId;
  final MatchDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(liveLeagueTableProvider(leagueId));
    final laufend = laufendeTeams(
      ref.watch(leagueSeasonFixturesProvider(leagueId)).valueOrNull ?? const [],
    );
    return async.when(
      loading: () => const Skelett(),
      error: (_, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Tabelle konnte nicht geladen werden.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
      data: (rows) {
        if (rows.isEmpty) {
          return const Center(child: Text('Noch keine Tabelle verfügbar.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 32),
          itemCount: rows.length + 2,
          itemBuilder: (context, i) {
            if (i == 0) return const _TableHeader();
            if (i == rows.length + 1) {
              return ZonenLegende(leagueId: leagueId, teams: rows.length);
            }
            final row = rows[i - 1];
            final highlight =
                row.team.id == detail.home.id || row.team.id == detail.away.id;
            return _TableRow(
              row: row,
              highlight: highlight,
              leagueId: leagueId,
              live: laufend.contains(row.team.id),
              zone: tabellenZone(leagueId, row.rank, rows.length),
            );
          },
        );
      },
    );
  }
}

class _TableHeader extends StatelessWidget {
  const _TableHeader();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.bold,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Row(
        children: [
          SizedBox(width: 30, child: Text('#', style: style)),
          const SizedBox(width: 8),
          Expanded(child: Text('Team', style: style)),
          SizedBox(
            width: 30,
            child: Text('Sp', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 40,
            child: Text('Diff', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 34,
            child: Text('Pkt', style: style, textAlign: TextAlign.end),
          ),
        ],
      ),
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({
    required this.row,
    required this.highlight,
    this.leagueId,
    this.live = false,
    this.zone,
  });
  final StandingRow row;
  final bool highlight;

  /// Meister, Europa, Relegation, Abstieg — oder nichts.
  final TabellenZone? zone;

  /// Läuft gerade ein Spiel dieser Mannschaft?
  final bool live;

  /// Für den Sprung auf die Vereinsseite (Tabellen-Tab dort).
  final String? leagueId;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final diff = row.goalDiff;
    return Container(
      decoration: highlight
          ? BoxDecoration(
              // Neutral statt Grün (19.12.2026, auf Ansage): Grün ist
              // ein Signal, keine Fläche.
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            )
          : null,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          ZonenRang(rang: row.rank, zone: zone, fett: highlight),
          const SizedBox(width: 8),
          ClubLink(
            team: row.team,
            leagueId: leagueId,
            child: TeamBadge(team: row.team),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              row.team.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: highlight ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          SizedBox(
            width: 30,
            child: Text(
              '${row.played}',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              diff > 0 ? '+$diff' : '$diff',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
          SizedBox(
            width: 34,
            child: TabellenPunkte(punkte: row.points, live: live),
          ),
        ],
      ),
    );
  }
}

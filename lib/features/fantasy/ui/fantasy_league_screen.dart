import '../../../app/erklaerungen.dart';
import '../logic/reset_draft.dart';
import '../../../app/widgets/info_knopf.dart';
import '../../../app/farben.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/league_screen.dart';
import '../../../app/widgets/vibrant_league_title.dart';
import '../../../app/widgets/team_fixture_list.dart';
import '../../../core/models/models.dart';
import '../../../core/models/team_fixture.dart';
import '../../auth/providers.dart';
import '../../tippspiel/providers.dart';
import '../../tippspiel/ui/create_tip_round.dart';
import '../logic/fantasy_scoring_engine.dart';
import '../models/fantasy_models.dart';
import '../providers.dart';
import 'roster_limit_banner.dart';
import 'draft_room_screen.dart';
import 'draft_start.dart';
import 'fantasy_chat_screen.dart';
import 'fantasy_settings_screen.dart';
import 'fantasy_table_screen.dart';
import 'free_agency_screen.dart';
import 'invite_players_screen.dart';
import 'lineup_screen.dart';
import 'matchups_screen.dart';
import 'trade_screen.dart';
import 'transfers_screen.dart';
import '../../../app/widgets/karte.dart';
import 'draft_board_screen.dart';
import '../../../app/typografie.dart';
import '../../../app/widgets/kapitelmarke.dart';
import 'liga_duelle_band.dart';
import '../../../app/widgets/uebersicht_bausteine.dart';
import '../../../core/logic/round_robin.dart';
import '../logic/h2h_grundlage.dart';
import '../../../app/widgets/leise_reiter.dart';
import '../../../app/vorwaermen.dart';

/// Vollwertiger Fantasy-Liga-Screen mit Tabs. Zeigt schon vor dem Draft
/// Tabelle, Teilnehmer und (leeren) Kader an; die Übersicht führt durch
/// Setup und Draft.
class FantasyLeagueScreen extends ConsumerWidget {
  const FantasyLeagueScreen({
    super.key,
    required this.league,
    this.startReiter,
  });

  final FantasyLeague league;

  /// Reiter beim Öffnen ([LigaReiter]); ohne Angabe MatchUp, vor dem Ende
  /// des Draft die Übersicht.
  final int? startReiter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Live-Status, damit Draft-Änderungen sofort durchschlagen.
    final live =
        ref.watch(draftLeagueProvider(league.id)).valueOrNull ?? league;
    final isAdmin = ref.watch(currentUserProvider)?.id == league.createdBy;

    return DefaultTabController(
      length: 4,
      // **MatchUp vorn** (auf Ansage, 16.10.2026) — dort öffnet die Liga,
      // sobald es Duelle gibt. Vor dem Ende des Draft stünde der Reiter leer;
      // dann öffnet sie auf der Übersicht, wo der nächste Schritt steht
      // (einladen, Draft starten).
      initialIndex: startReiter ?? LigaReiter.start(live.draftStatus),
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 12,
          title: VibrantLeagueTitle(
            name: live.name,
            logoUrl: live.logoUrl,
            logoEmoji: live.logoEmoji,
            logoColor: live.logoColor,
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'Einstellungen',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => FantasyLeagueSettingsScreen(league: live),
                ),
              ),
            ),
          ],
          // Leise Reiter statt gefüllter Segmente: Der grüne Balken war das
          // lauteste Element des Schirms und sagte nur, welcher Reiter offen
          // ist.
          //
          // **Nur Wörter, in Versalien** (14.10.2026, auf Ansage). Davor trug
          // jeder Reiter ein Symbol über dem Wort, das MatchUp-Zeichen
          // eingeschlossen; die Leiste war damit 74 statt 52 Punkte hoch für
          // vier Auskünfte, die das Wort allein schon gibt.
          //
          // **Reihenfolge MatchUp · Kader · Übersicht · Tabelle** (auf
          // Ansage, 16.10.2026): das Duell und die eigene Elf sind, wofür man
          // die Liga am Spieltag öffnet. Die Positionen stehen in
          // [LigaReiter] — nie als nackte Zahl.
          bottom: const LeiseReiter(
            titel: ['MatchUp', 'Kader', 'Übersicht', 'Tabelle'],
            horizontal: 12,
            versalien: true,
          ),
        ),
        body: Vorwaermer(
          // Kader, Aufstellungen und Trades hängen an allen vier Reitern;
          // der Unterbau (Pool, Spielplan, Saison-Stats) an fast jedem Schirm
          // dahinter — Aufstellung, Free Agency, Spielerprofil.
          holt: (ref) {
            warmeFantasyUnterbau(ref);
            warmeFantasyLiga(ref, live.id);
          },
          child: TabBarView(
            children: [
              MatchupsBody(league: live),
              _RostersTab(league: live),
              _OverviewTab(league: live, isAdmin: isAdmin),
              FantasyTableBody(league: live),
            ],
          ),
        ),
      ),
    );
  }
}

/// Positionen der Liga-Reiter — eine Stelle, damit ein Umsortieren nicht
/// still einen Sprung ins falsche Ziel schickt.
abstract final class LigaReiter {
  static const matchup = 0;
  static const kader = 1;
  static const uebersicht = 2;
  static const tabelle = 3;

  /// Wo die Liga öffnet: MatchUp, sobald es Duelle gibt — vorher die
  /// Übersicht mit dem nächsten Schritt.
  static int start(DraftStatus status) =>
      status == DraftStatus.done ? matchup : uebersicht;
}

// ---------------------------------------------------------------------------
// Übersicht
// ---------------------------------------------------------------------------

// Signalfarben der Liga-Ansicht — nur noch für Zustände (Auftrag, Zähler,
// Playoffs). Die Symbolkreise der Aktionszeilen sind seit dem 15.10.2026
// grau (Design-Ideen Punkt 3).

/// Übersicht der Fantasy-Liga.
///
/// Umgesetzt ist „Richtung C" aus `design/liga-uebersicht/`: **Das Duell
/// führt.** In der laufenden Saison steht oben das eigene Head-to-Head, und
/// sein Sockel sagt, was ansteht („Aufstellung setzen"). Im Aufbau und im
/// Draft gibt es kein Duell — dort steht stattdessen der eine Auftrag, der
/// gerade dran ist (Richtung A). Darunter in beiden Fällen zwei kurze
/// Zeilengruppen: **Mein Team** und **Liga**.
///
/// Was dabei weggefallen ist: die 165 Punkte hohe Zustandskarte mit dem
/// halbtransparenten Dekor-Chevron (größte Fläche des Schirms für zwei
/// Wörter, und nicht antippbar), die Rubrik „Schnellzugriff" über zwei
/// gefüllten Kacheln, und die dritte Variante der Spielplan-Zeile.
class _OverviewTab extends ConsumerWidget {
  const _OverviewTab({required this.league, required this.isAdmin});

  final FantasyLeague league;
  final bool isAdmin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Während des Resets (0143) gibt es keinen Transfermarkt: Die Kader
    // sind leer, und der Server lehnt jeden Zugang außer dem Draft ab.
    final drafted = league.draftStatus != DraftStatus.setup && !league.imReset;
    final draftFullyDone = league.draftStatus == DraftStatus.done;
    // Die Saison läuft auch während des Resets — Tabelle und Rückblick
    // bleiben, nur das Duell oben weicht dem Auftrag „Reset-Draft".
    final seasonRunning = league.saisonGestartet;
    final currentRound = ref.watch(fantasyCurrentRoundProvider).valueOrNull;
    final openTrades = ref.watch(incomingTradeOffersProvider(league.id));
    final managers = ref.watch(fantasyManagersProvider(league.id)).valueOrNull;
    final chatNeu = ref.watch(fantasyUnreadChatProvider(league.id));
    // Für die Transfers-Zeile: was auf mich wartet (eingehende Angebote plus
    // eigene offene Anträge), und wie viele Wechsel es in der Liga gab. Der
    // **Draft zählt dabei nicht** — er erzeugt bei sechzehn Teams Hunderte
    // Zeilen und ist keine Bewegung, die man nachliest.
    final offeneTransfers = ref.watch(offeneTransfersProvider(league.id));

    void go(Widget screen) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

    // Spieltagspunkte bleiben bis 24 h vor dem nächsten Spieltag beim
    // vorigen stehen (16.12.2026, auf Ansage).
    final balkenRunde =
        ref.watch(fantasySpieltagspunkteRundeProvider).valueOrNull ??
        currentRound;
    final stand = seasonRunning
        ? _fantasyStand(context, ref, league, balkenRunde)
        : null;
    final tippKachel = _tippKachel(context, ref, league, isAdmin);

    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      children: [
        // **Ohne Duell-Kasten** (05.12.2026, auf Ansage): Das Duell steht
        // im MatchUp-Reiter direkt daneben. Hier nur noch der nächste
        // Schritt, solange keine Saison läuft (Setup, Draft, Reset).
        if (!(seasonRunning && !league.imReset && currentRound != null))
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _NaechsterSchritt(
              league: league,
              isAdmin: isAdmin,
              managerZahl: managers?.length,
            ),
          ),

        // --- Wege: Transfermarkt und Liga ---------------------------------
        // **Eine Fläche statt zweier Kachelreihen** (05.12.2026, auf Ansage:
        // „cleaner und moderner"): getönte Symbolkreise mit Wort darunter,
        // nebeneinander wie die Zahlen der Tafel. Transfermarkt und Liga
        // stehen über den Zahlen des Spieltags.
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: AktionsLeiste(
            kasten: false,
            aktionen: [
              if (drafted) ...[
                Aktion(
                  label: 'Spieler',
                  icon: Icons.person_search_outlined,
                  onTap: () => go(FreeAgencyScreen(league: league)),
                ),
                Aktion(
                  label: 'Trades',
                  icon: Icons.swap_horiz,
                  zahl: openTrades,
                  onTap: () => go(TradeScreen(league: league)),
                ),
                Aktion(
                  label: 'Transfers',
                  icon: Icons.compare_arrows,
                  zahl: offeneTransfers,
                  onTap: () => go(TransfersScreen(league: league)),
                ),
              ],
              if (!draftFullyDone)
                Aktion(
                  label: 'Draft-Raum',
                  icon: Icons.meeting_room_outlined,
                  neu: league.draftStatus == DraftStatus.drafting,
                  onTap: () => go(DraftRoomScreen(league: league)),
                ),
              // **Hinrunde: in den Raum des Reset-Drafts** (16.12.2026, auf
              // Ansage): Board nach aktueller Tabelle und die Warteschlange
              // schon bearbeiten. Das Board allein gibt es danach wieder.
              if (rueckrundeInVorbereitung(league))
                Aktion(
                  label: 'Draft-Raum',
                  icon: Icons.meeting_room_outlined,
                  onTap: () => go(DraftRoomScreen(league: league)),
                )
              else if (league.resetAktiv &&
                  league.saisonGestartet &&
                  !(league.draftPhase == 'reset' &&
                      league.draftStatus == DraftStatus.done))
                Aktion(
                  label: 'Draft-Board',
                  icon: Icons.grid_view_outlined,
                  onTap: () =>
                      go(DraftBoardScreen(league: league, phase: 'reset')),
                ),
              ?tippKachel,
              Aktion(
                label: 'Liga-Chat',
                icon: Icons.forum_outlined,
                neu: chatNeu,
                onTap: () => go(FantasyChatScreen(league: league)),
              ),
              if (!draftFullyDone && !league.saisonGestartet)
                Aktion(
                  label: 'Einladen',
                  icon: Icons.person_add_alt_1,
                  onTap: () => go(InvitePlayersScreen(league: league)),
                ),
            ],
          ),
        ),

        // **Richtung C** (11.12.2026, auf Ansage gewählt aus drei Entwürfen,
        // Artefakt „Fantasy-Übersicht – drei Entwürfe"): zwei Bereiche mit
        // großer Überschrift statt einer Folge gleich lauter Blöcke.
        // „Diese Woche" = Duell + Spieltagspunkte, „Saison" = Platz, Bilanz,
        // Punkte und zwei Zeilen in Tabelle und Spieltag.
        if (seasonRunning && stand != null) ...[
          const BereichsTitel('Diese Woche'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: KompaktDuell(league: league),
          ),
          if (currentRound != null && stand.spieltag.isNotEmpty) ...[
            LeiseMarke(
              balkenRunde != null && balkenRunde != currentRound
                  ? 'Spieltagspunkte · $balkenRunde. Spieltag'
                  : 'Spieltagspunkte',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SpieltagBalken(
                eintraege: [
                  for (final (i, e) in stand.spieltag.indexed)
                    if (i < 4 || e.ich) e,
                ],
              ),
            ),
          ],
          // Spielplan der Woche offen unter „Diese Woche" (16.12.2026, auf
          // Ansage) statt als aufklappbare Zeile unter „Saison".
          _MatchdayFixtures(league: league, leise: true),
          // **Saison leise** (16.12.2026, auf Ansage: „der Tab mit der
          // Saison ist viel zu präsent"). Statt großer Überschrift und drei
          // Anzeigezahlen eine leise Marke und zwei Zeilen; Platz, Bilanz
          // und Punkte stehen in der Tabellen-Zeile.
          const LeiseMarke('Saison'),
          WegZeile(
            titel: 'Tabelle',
            zusatz: stand.saisonKurz ?? stand.tabelleKurz,
            onTap: () =>
                DefaultTabController.of(context).animateTo(LigaReiter.tabelle),
          ),
        ] else
          _MatchdayFixtures(league: league),

        // Tippspiel aktivieren: klein ganz unten, nur für Admins.
        if (isAdmin &&
            ref.watch(fantasyTipRoundProvider(league.id)).hasValue &&
            ref.watch(fantasyTipRoundProvider(league.id)).valueOrNull == null)
          _TippspielHinweis(league: league),
      ],
    );
  }
}

/// Der eine Auftrag, der gerade dran ist — Kopf des Schirms in allen Phasen
/// ohne laufendes Duell.
///
/// Vorher stand hier eine Zustandsmeldung („Setup") in einer 165 Punkte hohen
/// Karte, die nicht antippbar war; was zu tun ist, steckte hinter einer Kachel
/// weiter unten. Ein Zustand ist kein Auftrag.
class _NaechsterSchritt extends ConsumerWidget {
  const _NaechsterSchritt({
    required this.league,
    required this.isAdmin,
    this.managerZahl,
  });

  final FantasyLeague league;
  final bool isAdmin;
  final int? managerZahl;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;

    void openRoom() => Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => DraftRoomScreen(league: league)));

    // **Die frische Liga sagt, was als Nächstes passiert** (30.10.2026,
    // Punkt 10 der Nutzer-Analyse: „nach dem Anlegen ist sie leer, bis die
    // Freunde beitreten"). Freie Plätze im Titel (mit richtigem Singular),
    // darunter ein Satz, wann der Draft sinnvoll ist — und sind alle dabei,
    // ist „Draft starten" der Hauptknopf statt „Spieler einladen".
    final frei = league.maxTeams != null && managerZahl != null
        ? (league.maxTeams! - managerZahl!).clamp(0, 99)
        : null;
    void starten() async {
      final gestartet = await draftStartenMitBestaetigung(context, ref, league);
      // Nach dem Start gehört man in den Raum — dort läuft ab jetzt die Uhr.
      if (gestartet && context.mounted) openRoom();
    }

    final voll = frei == 0;
    final hinweis = league.draftStatus != DraftStatus.setup
        ? null
        : !voll
        ? 'Lade deine Freunde ein und starte den Draft, wenn alle dabei '
              'sind — danach steht die Zahl der Teams fest.'
        : isAdmin
        ? league.pickTime.ablaufSatz
        : 'Jetzt fehlt nur der Draft — den startet der Ersteller der Liga.';

    final (
      String titel,
      String knopf,
      VoidCallback tun,
    ) = switch (league.draftStatus) {
      DraftStatus.setup when voll && isAdmin => (
        'Alle Teams sind dabei',
        'Draft starten',
        starten,
      ),
      DraftStatus.setup =>
        frei != null
            ? (
                voll
                    ? 'Alle Teams sind dabei'
                    : frei == 1
                    ? 'Noch 1 Platz frei'
                    : 'Noch $frei Plätze frei',
                'Spieler einladen',
                () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => InvitePlayersScreen(league: league),
                  ),
                ),
              )
            : (
                'Die Liga steht',
                'Spieler einladen',
                () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => InvitePlayersScreen(league: league),
                  ),
                ),
              ),
      // **Reset zur Winterpause** (0143): Der Admin startet den Draft
      // selbst, alle anderen warten im Raum.
      DraftStatus.reset =>
        isAdmin
            ? (
                'Reset zur Winterpause',
                'Reset-Draft starten',
                () async {
                  final gestartet = await draftStartenMitBestaetigung(
                    context,
                    ref,
                    league,
                  );
                  if (gestartet && context.mounted) openRoom();
                },
              )
            : ('Reset zur Winterpause', 'Zum Draft-Raum', openRoom),
      DraftStatus.drafting => (
        league.draftPhase == 'reset'
            ? 'Der Reset-Draft läuft'
            : 'Der Draft läuft',
        'Zum Draft',
        openRoom,
      ),
      DraftStatus.done => (
        'Die Saison läuft',
        'Aufstellung',
        () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => LineupScreen(league: league))),
      ),
    };

    // **Luft statt Gedränge** (19.10.2026, gemeldet: „sieht zusammengequetscht
    // aus"). Vorher standen Marke, Titel, ein Satz und zwei Knöpfe
    // nebeneinander in knappem Polster — „Spieler einladen" brach im Knopf auf
    // zwei Zeilen um. Jetzt: die Zahl groß, ein Balken für die Plätze, kein
    // Erklärsatz, die Knöpfe untereinander in voller Breite.
    final belegt = managerZahl;
    final gesamt = league.maxTeams;
    final mitBalken =
        league.draftStatus == DraftStatus.setup &&
        belegt != null &&
        gesamt != null &&
        gesamt > 0;
    final hoch = const Size.fromHeight(50);

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Karte(
        hauch: context.farben.gold,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Vor dem Draft weiß ein neuer Nutzer meist nicht, was einer ist
            // — das Fragezeichen erklärt es, ohne Text in den Kasten zu legen.
            Row(
              children: [
                Expanded(
                  child: Text(
                    'ALS NÄCHSTES',
                    style: TextStyle(
                      color: context.farben.gold,
                      fontSize: Schrift.label,
                      fontWeight: Schrift.ueberschriftGewicht,
                      fontStyle: Schrift.ueberschriftStil,
                      letterSpacing: 1.3,
                    ),
                  ),
                ),
                // 44 Punkte Tastfläche, ohne die Zeile auf 44 hochzudrücken.
                SizedBox(
                  width: 44,
                  height: 14,
                  child: OverflowBox(
                    maxHeight: 44,
                    child: InfoKnopf(
                      titel: erklaerungDraft.titel,
                      text: erklaerungDraft.text,
                      frage: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              titel,
              style: const TextStyle(
                fontSize: Schrift.gross,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
            if (hinweis != null) ...[
              const SizedBox(height: 8),
              Text(
                hinweis,
                style: TextStyle(
                  fontSize: Schrift.text,
                  height: 1.35,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (league.draftStatus == DraftStatus.reset) ...[
              const SizedBox(height: 8),
              Text(
                'Alle Kader sind geleert, die Tabelle bleibt. Im Draft pickt '
                'der Tabellenletzte zuerst.',
                style: TextStyle(
                  fontSize: Schrift.text,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (mitBalken) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: (belegt / gesamt).clamp(0.0, 1.0),
                  minHeight: 6,
                  color: context.farben.gold,
                  backgroundColor: scheme.onSurface.withValues(alpha: 0.08),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$belegt von $gesamt Teams',
                style: TextStyle(
                  fontSize: Schrift.label,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: tun,
              style: FilledButton.styleFrom(
                backgroundColor: context.farben.gold,
                foregroundColor: scheme.surface,
                minimumSize: hoch,
              ),
              child: Text(knopf),
            ),
            // Den Draft startet nur der Ersteller — und nur, solange er noch
            // nicht läuft. Der Knopf **startet** ihn auch, statt bloß den Raum
            // zu öffnen; die Rückfrage steckt in `draftStartenMitBestaetigung`
            // und kommt auf beiden Wegen.
            if (isAdmin &&
                league.draftStatus == DraftStatus.setup &&
                !voll) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: hoch,
                  // Grau statt Grün: Ein Knopf läuft nicht, er wartet.
                  foregroundColor: scheme.onSurface,
                  side: BorderSide(color: Theme.of(context).dividerColor),
                ),
                onPressed: starten,
                child: const Text('Draft starten'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Kapitelmarke wie im Live-, Favoriten- und Menü-Schirm — **mit dem
/// farbigen Strich des Bereichs**. Grau auf Grau trennten die drei Rubriken
/// der Übersicht nichts; der Strich gliedert, ohne eine Fläche einzufärben
/// (dieselben Farben wie in den Fantasy-Einstellungen: Mein Team türkis,
/// Liga grün).
class _Abschnittsmarke extends StatelessWidget {
  const _Abschnittsmarke(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Kapitelmarke(text),
  );
}

/// Kachel fürs ligainterne Tippspiel — öffnen, aktivieren (Admin) oder
/// nichts, solange es keins gibt.
Aktion? _tippKachel(
  BuildContext context,
  WidgetRef ref,
  FantasyLeague league,
  bool isAdmin,
) {
  final round = ref.watch(fantasyTipRoundProvider(league.id)).valueOrNull;
  if (round != null) {
    return Aktion(
      label: 'Tippspiel',
      icon: Icons.emoji_events_outlined,
      onTap: () {
        activateRound(ref, round);
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => LeagueScreen(round: round)));
      },
    );
  }
  // Nicht aktiviert: keine Kachel (05.12.2026, auf Ansage). Der Weg zum
  // Aktivieren steht für Admins klein ganz unten (`_TippspielHinweis`).
  return null;
}

/// Kleines Hinweisfeld ganz unten: Tippspiel für die Liga aktivieren — nur
/// für Admins und nur, solange es keins gibt.
class _TippspielHinweis extends ConsumerWidget {
  const _TippspielHinweis({required this.league});

  final FantasyLeague league;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 0),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => CreateTipRoundScreen(
                fantasyLeagueId: league.id,
                initialName: league.name,
              ),
            ),
          ),
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(
                  Icons.emoji_events_outlined,
                  size: 18,
                  color: context.farben.gold,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Ligainternes Tippspiel aktivieren',
                    style: TextStyle(
                      fontSize: Schrift.label,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Was die Fantasy-Übersicht an Zahlen zeigt: Tafel, Spieltagsbalken,
/// Podest. Gerechnet mit **derselben** Grundlage wie Tabelle und Duell-Band
/// (`h2hGrundlage`, `h2hStandings`, `effectiveTotalsForRound`).
class _FantasyStand {
  const _FantasyStand({
    required this.spieltag,
    required this.oben,
    required this.ich,
    required this.tabelleKurz,
    this.saisonKurz,
  });

  /// „Platz 1/12 · 9-3 · 812,4 Pkt." — der eigene Stand in einer Zeile.
  final String? saisonKurz;

  final List<BalkenEintrag> spieltag;
  final List<PodestPlatz> oben;

  /// „1. Du · 2. lennart · 3. Noah" für die Tabellen-Zeile.
  final String tabelleKurz;
  final PodestPlatz? ich;
}

_FantasyStand? _fantasyStand(
  BuildContext context,
  WidgetRef ref,
  FantasyLeague league,
  int? round,
) {
  final managers = ref.watch(fantasyManagersProvider(league.id)).valueOrNull;
  final pool = ref.watch(playerPoolProvider).valueOrNull;
  if (managers == null || pool == null || managers.length < 2) return null;
  final roster =
      ref.watch(leagueRosterProvider(league.id)).valueOrNull ??
      const <RosterEntry>[];
  final lineups =
      ref.watch(leagueLineupsProvider(league.id)).valueOrNull ??
      const <FantasyLineup>[];
  final seasonStats = ref.watch(seasonStatsProvider).valueOrNull ?? const {};
  final weekStats = round == null
      ? const <String, PlayerMatchStats>{}
      : ref.watch(roundStatsProvider(round)).valueOrNull ?? const {};
  final myId = ref.watch(currentUserProvider)?.id;
  final playerById = {for (final p in pool) p.id: p};
  final byId = {for (final m in managers) m.userId: m};

  final g = h2hGrundlage(
    league: league,
    managers: managers,
    roster: roster,
    lineups: lineups,
    playerById: playerById,
    seasonStats: seasonStats,
    abgepfiffen: ref.watch(abgepfiffeneRundenProvider),
  );
  final standings = h2hStandings(
    g.ids,
    g.summen,
    remisGrenze: g.remis,
    bilanz: g.bilanz,
  );
  final live = round == null
      ? const <String, double>{}
      : effectiveTotalsForRound(
          stats: weekStats,
          round: round,
          managers: managers,
          roster: roster,
          playerById: playerById,
          lineups: lineups,
          scoring: league.scoring,
          rosterConfig: league.roster,
        );

  PodestPlatz platz(int i, H2HRecord record) {
    final r = record;
    final m = byId[r.managerId];
    return PodestPlatz(
      rang: i + 1,
      name: m?.display ?? '?',
      wertText: '${record.points} Pkt.',
      seed: r.managerId,
      ich: r.managerId == myId,
      avatarUrl: m?.avatarUrl,
      avatarEmoji: m?.avatarEmoji,
      avatarColor: m?.avatarColor,
    );
  }

  final meinIndex = standings.indexWhere((r) => r.managerId == myId);

  // Spieltag: beste zuerst; der Führende gold, sobald er Punkte hat.
  final reihe = [for (final id in g.ids) (id, live[id] ?? 0.0)]
    ..sort((a, b) => b.$2.compareTo(a.$2));
  final spieltag = [
    for (final (i, (id, pkt)) in reihe.indexed)
      BalkenEintrag(
        name: id == myId ? 'Du' : (byId[id]?.display ?? '?'),
        wert: pkt,
        text: formatPoints(pkt),
        ich: id == myId,
        fuehrend: i == 0 && pkt > 0,
      ),
  ];

  return _FantasyStand(
    spieltag: spieltag,
    oben: [for (final (i, r) in standings.take(3).indexed) platz(i, r)],
    ich: meinIndex >= 3 ? platz(meinIndex, standings[meinIndex]) : null,
    saisonKurz: meinIndex < 0
        ? null
        : 'Platz ${meinIndex + 1}/${standings.length} · '
              '${standings[meinIndex].nflBilanz} · '
              '${formatPoints(standings[meinIndex].pointsFor)} Pkt.',
    tabelleKurz: [
      for (final (i, r) in standings.take(3).indexed)
        '${i + 1}. ${r.managerId == myId ? 'Du' : (byId[r.managerId]?.display ?? '?')}',
    ].join(' · '),
  );
}

// ---------------------------------------------------------------------------
// Kader
// ---------------------------------------------------------------------------

/// Kader-Tab: oben der Aufstellungs-Editor, darunter die Aktionen
/// Free Agency (gelb), Trade (rot) und Transfers (blau).
class _RostersTab extends ConsumerWidget {
  const _RostersTab({required this.league});

  final FantasyLeague league;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drafted = league.draftStatus != DraftStatus.setup;
    if (!drafted) {
      return Stack(
        children: [
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Die Kader entstehen im Draft — sobald er läuft, stellst du '
                'hier deine Elf auf, holst Free Agents und tradest.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => DraftRoomScreen(league: league),
                ),
              ),
              icon: const Icon(Icons.sports_esports_outlined),
              label: const Text('Zum Draft'),
            ),
          ),
        ],
      );
    }

    void open(Widget page) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

    final myId = ref.watch(currentUserProvider)?.id;
    final roster =
        ref.watch(leagueRosterProvider(league.id)).valueOrNull ??
        const <RosterEntry>[];
    final myCount = myId == null ? 0 : rosterCountOf(myId, roster);
    final vorgemerkt = ref.watch(vorgemerkteTradesProvider(league.id));

    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        RosterLimitBanner(count: myCount, limit: league.roster.squadSize),
        // **Keine Kacheln mehr über dem Feld** (16.10.2026): Spieler, Trades
        // und Transfers stehen auf der Übersicht unter „Transfermarkt". Der
        // Kader-Reiter ist die eigene Elf — sonst nichts.
        // Beschlossene, aber noch nicht vollzogene Trades. Nur da, wenn es
        // welche gibt — eine Zeile „0 offene Trades" wäre eine Meldung über
        // nichts. Sie steht **über** dem Aufstellungs-Editor: Wer seine Elf
        // stellt, muss wissen, dass sich der Kader nach dem Spieltag noch
        // ändert.
        if (vorgemerkt.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: _VorgemerkteTradesZeile(
              anzahl: vorgemerkt.length,
              onTap: () => open(VorgemerkteTradesScreen(league: league)),
            ),
          ),
        LineupEditor(league: league),
      ],
    );
  }
}

/// Hinweiszeile im Kader-Tab: Es sind Trades abgemacht, die erst nach dem
/// Spieltag greifen.
///
/// Bewusst eine ruhige Zeile und keine der farbigen Aktions-Kacheln daneben:
/// Hier ist nichts zu tun, es ist eine **Auskunft**. Antippbar ist sie
/// trotzdem, weil die Frage „welche denn?" unmittelbar folgt.
class _VorgemerkteTradesZeile extends StatelessWidget {
  const _VorgemerkteTradesZeile({required this.anzahl, required this.onTap});

  final int anzahl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: kartenDeko(context, hauch: scheme.primary, radius: 12),
          child: Row(
            children: [
              Icon(Icons.schedule_outlined, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      anzahl == 1
                          ? 'Ein offener Trade'
                          : '$anzahl offene Trades',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Beschlossen — die Kader wechseln erst nach dem Spieltag.',
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Die Partien des aktuellen Spieltags, unten in der Übersicht.
///
/// Benutzt dieselbe Zeilenform wie Live- und Favoriten-Tab
/// (`fixturesWithDateHeaders`) statt einer eigenen Box mit eigener Anordnung.
/// Der Spielplan kommt hier als [Fixture] und wird dafür auf [TeamFixture]
/// gedreht — dieselben Felder, nur ein anderer Einstiegspunkt in dieselben
/// Daten. Drei Darstellungen derselben Liste waren zwei zu viel.
class _MatchdayFixtures extends ConsumerStatefulWidget {
  const _MatchdayFixtures({required this.league, this.leise = false});

  final FantasyLeague league;

  /// Richtung C: unter „Diese Woche" mit leiser Marke statt Kapitelmarke.
  final bool leise;

  @override
  ConsumerState<_MatchdayFixtures> createState() => _MatchdayFixturesState();
}

class _MatchdayFixturesState extends ConsumerState<_MatchdayFixtures> {
  @override
  Widget build(BuildContext context) {
    final round = ref.watch(fantasyCurrentRoundProvider).valueOrNull;
    final all = ref.watch(fantasySeasonFixturesProvider).valueOrNull;
    if (round == null || all == null) return const SizedBox.shrink();
    final fx = [
      for (final f in all)
        if (f.round == round) f,
    ]..sort((a, b) => a.kickoff.compareTo(b.kickoff));
    if (fx.isEmpty) return const SizedBox.shrink();

    final liga = Leagues.byId(fx.first.leagueId);
    final umgewandelt = [
      for (final f in fx)
        TeamFixture(
          id: f.id,
          kickoff: f.kickoff,
          status: f.status,
          leagueName: liga.name,
          round: f.round,
          home: f.home,
          away: f.away,
          homeScore: f.homeScore,
          awayScore: f.awayScore,
        ),
    ];

    final liste = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: fixturesWithDateHeaders(umgewandelt, mitWettbewerb: false),
      ),
    );
    if (widget.leise) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [LeiseMarke('$round. Spieltag'), liste],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_Abschnittsmarke('$round. Spieltag'), liste],
    );
  }
}

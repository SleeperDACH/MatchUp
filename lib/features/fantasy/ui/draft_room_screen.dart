import '../../../app/farben.dart';
import 'dart:async';
import '../logic/reset_draft.dart';
import '../logic/draft_rechte.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../app/widgets/skelett.dart';
import '../../../app/widgets/info_knopf.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../app/widgets/pill_selector.dart';
import '../../../core/ui/league_chat.dart';
import '../../auth/providers.dart';
import '../../tippspiel/providers.dart' show chatLastReadProvider;
import '../data/draft_repository.dart';
import '../logic/draft_order.dart';
import '../logic/draft_ranking.dart';
import '../models/fantasy_models.dart';
import '../providers.dart';
import 'draft_start.dart';
import '../../../app/typografie.dart';
import '../../../core/logic/vereins_kuerzel.dart';
import '../../../core/ui/rueckfrage.dart';
import '../logic/fantasy_scoring_engine.dart';
import '../logic/spieler_schnitt.dart';
import 'player_profile_sheet.dart' show showPlayerProfile;
import '../logic/fantasy_scoring_rules.dart';
import 'club_badge.dart';
import 'pitch_painter.dart';
import '../../../app/widgets/segmented_tab_bar.dart';
import 'spieler_name.dart';

/// Live-Draft-Raum: Snake-Reihenfolge, Pick-Timer (kurz = Live, lang =
/// Slow), Auto-Pick bei Ablauf und Picks in Echtzeit. Die Reihenfolge
/// und der Auto-Pick werden serverseitig erzwungen; hier laufen Anzeige,
/// Countdown und das Auslösen abgelaufener Picks.
class DraftRoomScreen extends ConsumerStatefulWidget {
  const DraftRoomScreen({super.key, required this.league});

  final FantasyLeague league;

  @override
  ConsumerState<DraftRoomScreen> createState() => _DraftRoomScreenState();
}

class _DraftRoomScreenState extends ConsumerState<DraftRoomScreen>
    with SingleTickerProviderStateMixin {
  Timer? _ticker;
  bool _autopickInFlight = false;

  /// Letzter Fehler des Auto-Picks, `null` solange er durchläuft.
  String? _autopickFehler;

  /// Spieler-IDs, für die schon ein Nachladen des Pools ausgelöst wurde —
  /// sonst liefe das Nachladen im Sekundentakt des Tickers.
  final _poolNachgeladen = <String>{};

  /// Ob die Reihenfolge für den Auto-Pick schon gemeldet ist (0177).
  bool _ranglisteGemeldet = false;
  late final DraftRepository _repo;

  /// Chat ist der 4. Tab (Index 3).
  static const _chatTabIndex = 3;
  late final TabController _tabs = TabController(length: 4, vsync: this)
    ..addListener(_onTabChanged);

  /// Optimistische Queue-Reihenfolge: sofort angezeigt (kein „Zurückspringen"
  /// beim Sortieren), bis der Realtime-Stream denselben Stand meldet.
  List<String>? _optimisticQueue;

  String get _leagueId => widget.league.id;

  /// In der Hinrunde geöffnet, um den Reset-Draft vorzubereiten: kein
  /// Anwesend/Abwesend — es läuft ja kein Draft.
  late final bool _vorbereitungBeimOeffnen = rueckrundeInVorbereitung(
    widget.league,
  );

  @override
  void initState() {
    super.initState();
    _repo = ref.read(draftRepositoryProvider);
    // Anwesend im Raum → manueller Modus (hebt einen früheren Auto-Modus auf).
    if (!_vorbereitungBeimOeffnen) {
      unawaited(_repo.setAutoPick(_leagueId, false));
    }
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _onTabChanged() {
    // Nur beim „Einrasten" reagieren (nicht pro Animationsschritt): aktualisiert
    // den Ungelesen-Punkt und löst das Als-gelesen-Markieren aus.
    if (!_tabs.indexIsChanging && mounted) setState(() {});
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _tabs.dispose();
    // Raum verlassen → Auto-Modus, bis der Manager wieder beitritt.
    if (!_vorbereitungBeimOeffnen) {
      unawaited(_repo.setAutoPick(_leagueId, true));
    }
    super.dispose();
  }

  void _onTick() {
    final league = ref.read(draftLeagueProvider(_leagueId)).valueOrNull;
    // Jede Sekunde prüfen: der Server pickt automatisch, wenn der Timer
    // abgelaufen ist ODER der Manager am Zug abwesend (Auto-Modus) ist.
    if (league != null &&
        league.draftStatus == DraftStatus.drafting &&
        !league.draftPausiert) {
      if (!_autopickInFlight) {
        _autopickInFlight = true;
        _repo
            .autopickIfExpired(_leagueId)
            .then<void>(
              (_) => _autopickMeldung(null),
              onError: (Object e) => _autopickMeldung(_kurzeUrsache(e)),
            )
            .whenComplete(() => _autopickInFlight = false);
      }
      // Hier stand ein `ref.invalidate(fantasyManagersProvider)` alle zwei
      // Sekunden, weil `fantasy_league_members` nicht in der
      // Realtime-Publication stand. Seit Migration 0082 steht sie drin und der
      // Provider ist ein Stream — die Abfrage im Sekundentakt ist weg.
    }
    _poolNachladenFallsUnbekannt();
    if (mounted) setState(() {}); // Countdown aktualisieren
  }

  /// Lädt den Spielerpool nach, sobald ein Pick auf einen Spieler zeigt, den
  /// dieser Client nicht kennt.
  ///
  /// `playerPoolProvider` lädt einmal je App-Sitzung; `sync-squads` spielt
  /// täglich Zugänge ein, und der Auto-Pick zieht serverseitig aus der vollen
  /// `players`-Tabelle. Wer die App vor dem Sync geöffnet hatte, hatte den
  /// Spieler nicht im Cache — im Brett blieb das Feld leer, und aus dem
  /// eigenen Kader fiel er wortlos heraus. Genau deshalb trat es nur „bei
  /// manchen Accounts" auf: Es hing daran, wann wer die App gestartet hat.
  ///
  /// Nicht im `build` aufrufen — `ref.invalidate` während des Aufbaus ist
  /// verboten; der Ticker ist die passende Stelle.
  void _poolNachladenFallsUnbekannt() {
    final pool = ref.read(playerPoolProvider).valueOrNull;
    if (pool == null) return;
    final bekannt = {for (final p in pool) p.id};
    final picks =
        ref.read(draftPicksProvider(_leagueId)).valueOrNull ??
        const <DraftPick>[];
    final fehlend = <String>{
      for (final p in picks)
        if (!bekannt.contains(p.playerId)) p.playerId,
    }..removeAll(_poolNachgeladen);
    if (fehlend.isEmpty) return;
    _poolNachgeladen.addAll(fehlend);
    debugPrint(
      '[DRAFT] Pool kennt ${fehlend.length} gedraftete Spieler nicht '
      '— lade nach',
    );
    ref.invalidate(playerPoolProvider);
  }

  /// Macht einen fehlschlagenden Auto-Pick im Raum sichtbar.
  ///
  /// Der Aufruf lief lange als Future ohne Zuhörer: Warf der RPC, verschwand
  /// der Fehler wortlos, und zu sehen war nur, dass die Uhr abläuft und nichts
  /// passiert. Genau so stand ein Draft siebzehneinhalb Stunden, weil die
  /// Rangliste die v2-Wertung mit `::int` castete (Migration 0079). Der
  /// Auto-Pick ist die Notbremse des Drafts — klemmt sie, gehört das in den
  /// Raum und nicht in ein Log, das niemand liest.
  void _autopickMeldung(String? ursache) {
    if (!mounted || _autopickFehler == ursache) return;
    if (ursache != null) debugPrint('[DRAFT] Auto-Pick scheitert: $ursache');
    setState(() => _autopickFehler = ursache);
  }

  /// `PostgrestException.toString()` ist für eine Zeile im Raum zu lang; die
  /// Meldung allein sagt das Nötige.
  static String _kurzeUrsache(Object e) =>
      e is PostgrestException ? e.message : e.toString();

  Future<void> _pick(FantasyPlayer player) async {
    // **Blatt statt Kasten** (19.10.2026): der Spieler mit Wappen, Position,
    // Verein und Schnitt — die Auskunft, mit der man den Pick bestätigt.
    final icons =
        ref.read(clubIconsProvider).valueOrNull ?? const <String, String?>{};
    final saison = ref.read(seasonStatsProvider).valueOrNull;
    final schnitt = saison == null || saison.isEmpty
        ? null
        : spielerSchnitt(
            saison: saison,
            spielerId: player.id,
            position: player.position,
            regeln: widget.league.scoring,
          ).punkteJeEinsatz;
    final confirmed = await rueckfrage(
      context,
      titel: 'Draften?',
      ja: 'Draften',
      inhalt: Row(
        children: [
          ClubBadge(club: player.club, iconUrl: icons[player.club], size: 44),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestufterSpielerName(
                  player.name,
                  nachnameGroesse: Schrift.gross,
                  vornameGroesse: Schrift.text,
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    player.position.label,
                    vereinsKurzname(player.club),
                    if (schnitt != null) 'Ø ${formatPoints(schnitt)}',
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: Schrift.text,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (!confirmed) return;
    try {
      await ref.read(draftRepositoryProvider).makePick(_leagueId, player.id);
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            msg.contains('nicht am Zug')
                ? 'Du bist gerade nicht am Zug.'
                : (msg.contains('bereits im Kader') ||
                      msg.contains('bereits gedraftet'))
                ? 'Der Spieler ist schon vergeben.'
                : 'Pick fehlgeschlagen: $e',
          ),
        ),
      );
    }
  }

  /// Admin: Draft anhalten oder weiterlaufen lassen. Anhalten fragt nach —
  /// in einem laufenden Live-Draft sitzen alle vor der Uhr.
  Future<void> _pauseUmschalten(FantasyLeague league) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!league.draftPausiert) {
      final ok = await rueckfrage(
        context,
        titel: 'Draft pausieren?',
        text:
            'Die Uhr bleibt stehen, niemand kann picken, Auto-Pick ruht. '
            'Beim Fortsetzen läuft der aktuelle Pick mit seiner Restzeit '
            'weiter.',
        ja: 'Pausieren',
      );
      if (!ok) return;
    }
    try {
      if (league.draftPausiert) {
        await _repo.fortsetzen(_leagueId);
      } else {
        await _repo.pausieren(_leagueId);
      }
      ref.invalidate(draftLeagueProvider(_leagueId));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Fehlgeschlagen: ${_kurzeUrsache(e)}')),
      );
    }
  }

  /// Admin: Draft-Reihenfolge zufällig mischen (persistiert, sofort im Board
  /// sichtbar). Setzt die Positionen per Reihenfolge (Modus wird 'manual').
  Future<void> _shuffleOrder(List<FantasyManager> managers) async {
    final messenger = ScaffoldMessenger.of(context);
    if (managers.length < 2) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Zum Mischen müssen mindestens 2 Teams beigetreten '
            'sein. Freie Platzhalter-Teams draften nicht mit.',
          ),
        ),
      );
      return;
    }
    final ids = managers.map((m) => m.userId).toList()..shuffle();
    final nameOf = {for (final m in managers) m.userId: m.display};
    try {
      final repo = ref.read(fantasyLeagueRepositoryProvider);
      await repo.setDraftOrder(_leagueId, ids);
      // Neue Reihenfolge im Liga-Chat bekanntgeben (Fehler dabei ignorieren,
      // die Reihenfolge steht ja schon).
      final order = [
        for (final (i, id) in ids.indexed) '${i + 1}. ${nameOf[id] ?? '?'}',
      ].join('\n');
      try {
        await repo.sendMessage(
          _leagueId,
          '🔀 Draft-Reihenfolge gemischt:\n$order',
        );
      } catch (_) {}
      ref.invalidate(fantasyManagersProvider(_leagueId));
      ref.invalidate(draftLeagueProvider(_leagueId));
      messenger.showSnackBar(
        const SnackBar(content: Text('Draft-Reihenfolge gemischt.')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Fehlgeschlagen: $e')));
    }
  }

  /// Auto-Pick für den eigenen Kader an/aus. Wichtig, wenn man einmal die Uhr
  /// hat auslaufen lassen: der Server setzt einen dann auf Auto-Pick — mit „aus"
  /// pickt man wieder selbst.
  Future<void> _setAutoPick(bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _repo.setAutoPick(_leagueId, on);
      ref.invalidate(fantasyManagersProvider(_leagueId));
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            on
                ? 'Auto-Pick aktiviert — der Server pickt für dich.'
                : 'Auto-Pick deaktiviert — du pickst wieder selbst.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Fehlgeschlagen: $e')));
    }
  }

  /// Admin: Draft starten (nach Bestätigung).
  ///
  /// Die Rückfrage und der Start liegen in `draft_start.dart` — der
  /// Auftrags-Kopf der Liga-Übersicht startet über denselben Weg, und zwei
  /// Kopien der Warnung liefen beim nächsten Feinschliff auseinander.
  Future<void> _startDraft(FantasyLeague league) =>
      draftStartenMitBestaetigung(context, ref, league);

  /// Speichert die eigene Draft-Queue optimistisch: zeigt die neue Reihenfolge
  /// sofort (setState) und persistiert sie. Bei Fehler wird zurückgesetzt und
  /// eine Snackbar gezeigt. Der Realtime-Stream übernimmt danach (das
  /// `ref.listen` in build hebt die optimistische Sicht wieder auf).
  Future<void> _applyQueue(List<String> ids) async {
    setState(() => _optimisticQueue = ids);
    try {
      await _repo.setQueue(_leagueId, ids);
    } catch (e) {
      if (!mounted) return;
      setState(() => _optimisticQueue = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Queue konnte nicht gespeichert werden: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final leagueAsync = ref.watch(draftLeagueProvider(_leagueId));
    final league = leagueAsync.valueOrNull ?? widget.league;
    final managersAsync = ref.watch(fantasyManagersProvider(_leagueId));
    final picksAsync = ref.watch(draftPicksProvider(_leagueId));
    final poolAsync = ref.watch(playerPoolProvider);
    final rosterAsync = ref.watch(leagueRosterProvider(_leagueId));
    final clubIcons =
        ref.watch(clubIconsProvider).valueOrNull ?? const <String, String?>{};
    final myId = ref.watch(currentUserProvider)?.id;

    // Nur beim allerersten Laden einen Spinner zeigen. Beim periodischen
    // Nachladen (Live-Auto-Pick invalidiert die Manager alle 2 s) bleibt der
    // vorige Wert erhalten (valueOrNull) → kein Flackern/„jede Sekunde neu".
    final managersV = managersAsync.valueOrNull;
    final poolV = poolAsync.valueOrNull;
    if (managersV == null || poolV == null) {
      return const Scaffold(body: Skelett());
    }

    // **Reset-Draft** (0143): Der Raum sieht nur die Picks dieser Phase und
    // die Reset-Position als Draft-Position (`managerFuerDraft`). Die echte
    // `draft_position` trägt die Duell-Paarungen und bleibt unberührt.
    //
    // **Rückrunde vorbereiten** (16.12.2026, 0175): In der Hinrunde zeigt der
    // Raum schon den Reset-Draft — Board nach der aktuellen Tabelle, alle
    // Spieler verfügbar (die Kader werden am 24.12. geleert), die
    // Warteschlange ist bearbeitbar. Gepickt wird nichts.
    final vorbereitung = rueckrundeInVorbereitung(league);
    final phase = vorbereitung ? 'reset' : league.draftPhase;
    final List<FantasyManager> managers;
    if (vorbereitung) {
      final folge = ref.watch(resetReihenfolgeProvider(_leagueId)) ?? const [];
      managers = [
        for (final (i, m) in folge.indexed) m.mitDraftPosition(i + 1),
      ];
    } else {
      managers = [...managerFuerDraft(managersV, phase)]
        ..sort(
          (a, b) => (a.draftPosition ?? 99).compareTo(b.draftPosition ?? 99),
        );
    }
    final pool = poolV;
    final picks = picksDerPhase(
      picksAsync.valueOrNull ?? const <DraftPick>[],
      phase,
    );

    final playerById = {for (final p in pool) p.id: p};
    final pickedIds = {for (final p in picks) p.playerId};

    // Eigener Kader nach Position — für die Feld-Übersicht. Live über den
    // Roster-Stream, füllt sich beim Draften.
    final roster = rosterAsync.valueOrNull ?? const <RosterEntry>[];
    final mySquad = <PlayerPosition, List<FantasyPlayer>>{};
    for (final r in roster) {
      // Vorbereitung: Der Kader der Rückrunde ist noch leer.
      if (vorbereitung || r.managerId != myId) continue;
      final p = playerById[r.playerId];
      if (p != null) mySquad.putIfAbsent(p.position, () => []).add(p);
    }
    final mySquadSize = mySquad.values.fold<int>(0, (a, l) => a + l.length);

    // **Der Draft geht über den ganzen Pool.** Die Einschränkung auf Rookies
    // galt nur im U20-Draft, den es mit dem Dynasty-Modus nicht mehr gibt.
    bool inPhasePool(FantasyPlayer p) {
      // Wer die Bundesliga verlassen hat, ist nicht wählbar.
      return !p.abgewandert;
    }

    // Hochgerechnete Vorsaison-Punkte (mit dem Liga-Scoring) als Draft-Reihung
    // „bester zuerst"; Spieler ohne Vorsaison-BL-Werte landen am Ende.
    final seasonTotals =
        ref.watch(lastSeasonTotalsProvider).valueOrNull ?? const {};
    final seasonPoints = <String, double>{
      for (final p in pool)
        if (seasonTotals[p.id] != null)
          p.id: projectedSeasonPoints(
            seasonTotals[p.id]!,
            p.position,
            league.scoring,
          ),
    };

    // **Welche Saison zählt** (16.12.2026, auf Ansage): Im Rückrunden-Draft
    // und in jedem Draft ab Spieltag 3 der Ø der laufenden Saison, sonst
    // (Draft vor dem Start oder in den ersten beiden Spieltagen) die
    // Vorsaison. Reihung und angezeigter Ø folgen derselben Regel.
    final laufend = ref.watch(seasonStatsProvider).valueOrNull;
    final abgepfiffen = ref.watch(abgepfiffeneRundenProvider);
    final laufendeZaehlt = laufendeSaisonZaehlt(
      phase: phase,
      gewertet: gewerteteRunden(abgepfiffen, laufend?.keys ?? const []).length,
    );
    final schnitte = DraftSchnitte.aus(
      laufend: laufendeZaehlt ? laufend : null,
      abgepfiffen: abgepfiffen,
      vorsaison: ref.watch(vorsaisonStatsProvider).valueOrNull,
      saison: league.season,
      regeln: league.scoring,
    );

    // Draft-Reihung „bester zuerst": Vorsaison nach projizierten Punkten,
    // laufende Saison nach Ø je Einsatz; ohne Wert ans Ende, dann
    // alphabetisch.
    int byRank(FantasyPlayer a, FantasyPlayer b) {
      // Laufende Saison: nach Gesamtpunkten — ein hoher Ø aus zwei, drei
      // Spielen soll nicht ganz oben stehen (16.12.2026, auf Ansage).
      final pa = laufendeZaehlt ? schnitte.gesamt(a) : seasonPoints[a.id];
      final pb = laufendeZaehlt ? schnitte.gesamt(b) : seasonPoints[b.id];
      if (pa == null && pb == null) return a.name.compareTo(b.name);
      if (pa == null) return 1;
      if (pb == null) return -1;
      return pa != pb ? pb.compareTo(pa) : a.name.compareTo(b.name);
    }

    // Feste Board-Nummer je Spieler = Rang in der VOLLEN phasengültigen
    // Rangliste (inkl. bereits gedrafteter). Damit klebt die Nummer am Spieler:
    // Wird Nr. 1 gedraftet, bleibt Nr. 2 die Nr. 2 (mit Lücke), statt nachzurücken.
    final fullRanked = pool.where(inPhasePool).toList()..sort(byRank);
    // **Der Auto-Pick nimmt dieselbe Reihenfolge** (0177, auf Ansage): Läuft
    // der Draft und sind die Zahlen geladen, meldet der Raum sie einmal. Der
    // Server übernimmt nur die erste Meldung je Draft — so gilt die
    // Reihenfolge, mit der der Draft gestartet hat.
    final zahlenDa = laufendeZaehlt
        ? laufend != null
        : ref.watch(lastSeasonTotalsProvider).hasValue;
    if (!_ranglisteGemeldet &&
        zahlenDa &&
        league.draftStatus == DraftStatus.drafting &&
        fullRanked.isNotEmpty) {
      _ranglisteGemeldet = true;
      unawaited(
        _repo
            .ranglisteSetzen(league.id, [for (final p in fullRanked) p.id])
            .catchError((Object _) => _ranglisteGemeldet = false),
      );
    }
    final rankOf = <String, int>{
      for (final (i, p) in fullRanked.indexed) p.id: i + 1,
    };

    // Spielerprofil aus dem Draft-Raum (16.12.2026, auf Ansage) — ohne
    // Holen/Traden/Droppen, hier wird gedraftet.
    void profil(FantasyPlayer p) => showPlayerProfile(
      context,
      league: league,
      player: p,
      clubIcon: clubIcons[p.club],
      isMine: false,
      mitAktionen: false,
    );

    final available =
        pool.where((p) => !pickedIds.contains(p.id) && inPhasePool(p)).toList()
          ..sort(byRank);
    // Seit dem Wegfall der Draft-Phasen sind das schlicht alle Picks.
    final phasePicks = picks;

    // Eigene Draft-Queue (Wunschliste, nach Rang).
    final streamQueue =
        ref.watch(draftQueueProvider(_leagueId)).valueOrNull ??
        const <String>[];
    // Optimistische Reihenfolge fallenlassen, sobald der Stream sie bestätigt.
    ref.listen(draftQueueProvider(_leagueId), (_, next) {
      final v = next.valueOrNull;
      if (v != null &&
          _optimisticQueue != null &&
          listEquals(v, _optimisticQueue)) {
        setState(() => _optimisticQueue = null);
      }
    });
    final queueIds = _optimisticQueue ?? streamQueue;
    final queueSet = queueIds.toSet();
    // Bereits gedraftete Spieler aus der Queue-Anzeige entfernen — der Server
    // löscht sie aus allen Queues, aber die Picks kommen zuverlässiger per
    // Stream nach als die Queue-Deletes.
    final queuePlayers = [
      for (final id in queueIds)
        if (playerById[id] != null && !pickedIds.contains(id)) playerById[id]!,
    ];
    void toggleQueue(String id) {
      final list = [...queueIds];
      list.contains(id) ? list.remove(id) : list.add(id);
      unawaited(_applyQueue(list));
    }

    // Im Reset-Draft zieht der Besitzer des Picks (0145).
    final rechte = phase == 'reset'
        ? (ref.watch(draftRechteProvider(_leagueId)).valueOrNull ??
              const <PickKey, String>{})
        : null;
    final cur = rechte != null
        ? amZugMitRechten(managers, league.picksMade, rechte)
        : currentManager(managers, league.picksMade);
    final myManager = managers.where((m) => m.userId == myId).firstOrNull;
    // Pausiert: niemand ist am Zug, auch wer es vorher war.
    final myTurn =
        league.draftStatus == DraftStatus.drafting &&
        !league.draftPausiert &&
        cur != null &&
        cur.userId == myId;
    final total = managers.length * league.roundsThisPhase;
    final round = managers.isEmpty
        ? 1
        : league.picksMade ~/ managers.length + 1;

    // Ungelesene Chat-Nachrichten → Punkt am Chat-Tab. Ist der Chat gerade
    // offen, als gelesen markieren (Punkt verschwindet).
    final chatUnread = ref.watch(fantasyUnreadChatProvider(_leagueId));
    if (_tabs.index == _chatTabIndex && chatUnread) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref
              .read(chatLastReadProvider(_leagueId).notifier)
              .markRead(DateTime.now());
        }
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(league.name),
        // Board · Spieler (mit Queue) · Team · Chat — alles ohne den Raum
        // verlassen zu müssen.
        bottom: SegmentedTabBar(
          controller: _tabs,
          tabs: [
            const Tab(
              icon: Icon(Icons.grid_view_outlined, size: 20),
              text: 'Board',
            ),
            const Tab(
              icon: Icon(Icons.groups_2_outlined, size: 20),
              text: 'Spieler',
            ),
            Tab(
              icon: const Icon(Icons.shield_outlined, size: 20),
              text: 'Team ($mySquadSize)',
            ),
            Tab(
              icon: _ChatTabIcon(unread: chatUnread),
              text: 'Chat',
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          _StatusBanner(
            league: league,
            vorbereitung: vorbereitung,
            current: cur,
            myTurn: myTurn,
            total: total,
            round: round,
          ),
          // Klemmt der Auto-Pick, steht das hier — sonst sieht der Raum bei
          // einem serverseitigen Fehler exakt so aus wie bei Ruhe.
          if (_autopickFehler != null)
            _AutopickWarnung(ursache: _autopickFehler!),
          // Auto-Pick-Umschalter während des Drafts: wer die Uhr hat auslaufen
          // lassen, wird serverseitig auf Auto gesetzt — hier wieder abstellen.
          if (league.draftStatus == DraftStatus.drafting && myManager != null)
            _AutoPickBar(on: myManager.autoPick, onChanged: _setAutoPick),
          // **Admin: Draft pausieren und fortsetzen** (19.10.2026). Die
          // Restzeit des laufenden Picks bleibt stehen und läuft beim
          // Fortsetzen weiter (0140).
          if (league.draftStatus == DraftStatus.drafting &&
              myId == league.createdBy)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: league.draftPausiert
                  ? FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                      ),
                      onPressed: () => _pauseUmschalten(league),
                      child: const Text('Draft fortsetzen'),
                    )
                  : OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        side: BorderSide(color: Theme.of(context).dividerColor),
                      ),
                      onPressed: () => _pauseUmschalten(league),
                      child: const Text('Draft pausieren'),
                    ),
            ),
          // Admin-Steuerung im Setup: Reihenfolge mischen + Draft starten.
          // Reset-Draft (0143): ein Knopf, die Reihenfolge steht nach Tabelle.
          if (league.draftStatus == DraftStatus.reset &&
              myId == league.createdBy)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: FilledButton(
                onPressed: managers.isEmpty ? null : () => _startDraft(league),
                child: const Text('Reset-Draft starten'),
              ),
            ),
          if (league.draftStatus == DraftStatus.setup &&
              myId == league.createdBy)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    // Immer tippbar (nicht ausgegraut); erklärt, falls noch
                    // nicht genug Teams beigetreten sind.
                    child: OutlinedButton(
                      child: const Text('Order mischen'),
                      onPressed: () => _shuffleOrder(managers),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: managers.isEmpty
                          ? null
                          : () => _startDraft(league),
                      child: const Text('Draft starten'),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                DraftBoard(
                  picks: phasePicks,
                  playerById: playerById,
                  managers: managers,
                  maxTeams: league.maxTeams,
                  rounds: vorbereitung ? league.rounds : league.roundsThisPhase,
                  currentManagerId: league.draftStatus == DraftStatus.drafting
                      ? cur?.userId
                      : null,
                  currentRound: round,
                  myId: myId,
                  // Platzhalter nur im Setup; ab Draft-Start zählen nur die
                  // echten Teams (Pick-Nummern folgen der echten Draftorder).
                  showPlaceholders: league.draftStatus == DraftStatus.setup,
                  draftLaeuft: league.draftStatus == DraftStatus.drafting,
                  rechte: rechte,
                  clubIcons: clubIcons,
                  aktuellerPick: league.draftStatus == DraftStatus.drafting
                      ? league.picksMade
                      : null,
                ),
                // Spieler-Tab mit Unter-Tabs: Verfügbar + Queue.
                _PlayersTab(
                  available: _AvailableTab(
                    players: available,
                    schnitt: schnitte,
                    rankOf: rankOf,
                    canPick: myTurn,
                    onPick: _pick,
                    queued: queueSet,
                    onToggleQueue: toggleQueue,
                    clubIcons: clubIcons,
                    onProfil: profil,
                  ),
                  queue: _QueueTab(
                    players: queuePlayers,
                    schnitt: schnitte,
                    canPick: myTurn,
                    onPick: _pick,
                    onRemove: toggleQueue,
                    onReorder: (ids) => unawaited(_applyQueue(ids)),
                    onProfil: profil,
                  ),
                  queueCount: queuePlayers.length,
                ),
                _MyTeamTab(
                  byPos: mySquad,
                  roster: league.roster,
                  clubIcons: clubIcons,
                ),
                _DraftChatTab(league: league),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Chat-Tab-Icon mit rotem Punkt bei ungelesenen Nachrichten.
class _ChatTabIcon extends StatelessWidget {
  const _ChatTabIcon({required this.unread});

  final bool unread;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Icon(Icons.forum_outlined, size: 20),
        if (unread)
          Positioned(
            right: -3,
            top: -2,
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: context.farben.rot,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).colorScheme.surface,
                  width: 1.5,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Liga-Chat als Tab im Draft-Raum — nutzt dasselbe geteilte [LeagueChat] wie
/// der eigenständige Chat-Screen, damit man den Raum nicht verlassen muss.
class _DraftChatTab extends ConsumerWidget {
  const _DraftChatTab({required this.league});

  final FantasyLeague league;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messages = ref.watch(fantasyMessagesProvider(league.id));
    final managers =
        ref.watch(fantasyManagersProvider(league.id)).valueOrNull ??
        const <FantasyManager>[];
    final myId = ref.watch(currentUserProvider)?.id;
    final names = {for (final m in managers) m.userId: m.display};
    return LeagueChat(
      messages: messages,
      names: names,
      myId: myId,
      hintText: 'Nachricht an die Liga …',
      onSend: (text, replyTo) => ref
          .read(fantasyLeagueRepositoryProvider)
          .sendMessage(league.id, text, replyTo: replyTo),
      onRetry: () => ref.invalidate(fantasyMessagesProvider(league.id)),
    );
  }
}

/// Auto-Pick-Umschalter für den eigenen Kader während des Drafts. Ist Auto an
/// (z. B. weil man die Uhr hat auslaufen lassen), zeigt eine deutliche Leiste
/// mit „Selbst picken"; ist es aus, ein dezenter Button zum Aktivieren.
/// „Der Auto-Pick kommt nicht durch" — eine Zeile, kein Dialog: Der Draft
/// läuft für die anderen weiter, und ein Dialog im Sekundentakt wäre nicht zu
/// bedienen. Rot, weil hier wirklich etwas hängt.
class _AutopickWarnung extends StatelessWidget {
  const _AutopickWarnung({required this.ursache});

  final String ursache;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 18, color: scheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Der Auto-Pick kommt nicht durch',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  ursache,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AutoPickBar extends StatelessWidget {
  const _AutoPickBar({required this.on, required this.onChanged});

  final bool on;
  final Future<void> Function(bool) onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (on) {
      return Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        decoration: BoxDecoration(
          color: context.farben.rot.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.farben.rot.withValues(alpha: 0.45)),
        ),
        child: Row(
          children: [
            Icon(Icons.auto_mode_outlined, color: context.farben.rot, size: 24),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Auto-Pick aktiv',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    'Der Server pickt für dich.',
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => onChanged(false),
              child: const Text('Selbst picken'),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          child: const Text('Auto-Pick aktivieren'),
          onPressed: () => onChanged(true),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.league,
    this.vorbereitung = false,
    required this.current,
    required this.myTurn,
    required this.total,
    required this.round,
  });

  final FantasyLeague league;

  /// Hinrunde: Raum für den Reset-Draft, noch ohne Draft.
  final bool vorbereitung;
  final FantasyManager? current;
  final bool myTurn;
  final int total;
  final int round;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (vorbereitung) {
      final t = FantasyLeague.resetTermin(league.season);
      return _bar(
        context,
        scheme.surfaceContainerHighest,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.event_outlined, size: 18),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Draft Rückrunde · nach dem Reset am ${t.day}.${t.month}.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      );
    }

    if (league.draftStatus == DraftStatus.done) {
      return _bar(
        context,
        scheme.primary.withValues(alpha: 0.15),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.emoji_events_outlined, color: scheme.primary),
            const SizedBox(width: 8),
            const Text(
              'Draft abgeschlossen',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }
    if (league.draftStatus == DraftStatus.setup ||
        league.draftStatus == DraftStatus.reset) {
      return _bar(
        context,
        scheme.surfaceContainerHighest,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.hourglass_empty_outlined,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                league.draftStatus == DraftStatus.reset
                    ? 'Reset zur Winterpause · Warten auf den Admin'
                    : 'Warten auf den Draft-Start durch den Admin',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      );
    }

    // **Pausiert** (0140): statt der Uhr die stehende Restzeit, kein „am Zug".
    if (league.draftPausiert) {
      final rest = league.draftPausiertRest!;
      final s = rest.inSeconds;
      final zeit = s >= 3600
          ? '${s ~/ 3600} Std. ${(s % 3600) ~/ 60} Min.'
          : '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
      return _bar(
        context,
        scheme.surfaceContainerHigh,
        child: Row(
          children: [
            Icon(
              Icons.pause_circle_outline,
              size: 22,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Draft pausiert',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Am Zug: ${current?.display ?? '—'} · Restzeit $zeit',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final remaining = league.currentPickDeadline == null
        ? Duration.zero
        : league.currentPickDeadline!.difference(DateTime.now());
    final secs = remaining.inSeconds.clamp(0, 1 << 31);
    final clock = '${(secs ~/ 60)}:${(secs % 60).toString().padLeft(2, '0')}';

    final timerColor = secs <= 10 ? scheme.error : scheme.primary;
    return _bar(
      context,
      myTurn
          ? scheme.primary.withValues(alpha: 0.16)
          : scheme.surfaceContainerHigh,
      child: Row(
        children: [
          // Prominente Timer-Pille (Restzeit für den aktuellen Pick).
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: timerColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.timer_outlined, size: 16, color: timerColor),
                const SizedBox(width: 8),
                Text(
                  clock,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: timerColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          // Wer ist dran + Phase/Runde/Pick — alles auf einen Blick.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      myTurn
                          ? Icons.sports_soccer_outlined
                          : Icons.arrow_right_alt,
                      size: 16,
                      color: myTurn ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        myTurn
                            ? 'Du bist dran!'
                            : 'Am Zug: ${current?.display ?? '—'}',
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: myTurn ? scheme.primary : null,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Runde $round · Pick ${league.picksMade + 1}/$total',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar(BuildContext context, Color color, {required Widget child}) {
    return Container(
      width: double.infinity,
      color: color,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      child: child,
    );
  }
}

class _AvailableTab extends StatefulWidget {
  const _AvailableTab({
    required this.players,
    required this.schnitt,
    required this.rankOf,
    required this.canPick,
    required this.onPick,
    required this.queued,
    required this.onToggleQueue,
    required this.clubIcons,
    required this.onProfil,
  });

  final List<FantasyPlayer> players;
  final ValueChanged<FantasyPlayer> onProfil;

  /// Ø je Einsatz und wofür (laufende Saison oder Vorsaison).
  final DraftSchnitte schnitt;

  /// Feste Board-Nummer je Spieler-ID (Rang aus der Anfangs-Rangliste), damit
  /// die Nummer beim Draften nicht nachrückt.
  final Map<String, int> rankOf;
  final bool canPick;
  final Future<void> Function(FantasyPlayer) onPick;
  final Set<String> queued;
  final ValueChanged<String> onToggleQueue;
  final Map<String, String?> clubIcons;

  @override
  State<_AvailableTab> createState() => _AvailableTabState();
}

class _AvailableTabState extends State<_AvailableTab> {
  String _query = '';
  PlayerPosition? _position;

  @override
  Widget build(BuildContext context) {
    var list = widget.players
        .where((p) => _position == null || p.position == _position)
        .where(
          (p) =>
              _query.isEmpty ||
              p.name.toLowerCase().contains(_query.toLowerCase()) ||
              p.club.toLowerCase().contains(_query.toLowerCase()),
        )
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Spieler oder Verein suchen',
              contentPadding: EdgeInsets.symmetric(horizontal: 12),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              _filterChip(
                'Alle',
                _position == null,
                () => setState(() => _position = null),
              ),
              for (final pos in PlayerPosition.values)
                _filterChip(
                  pos.label,
                  _position == pos,
                  () => setState(() => _position = pos),
                ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('Keine Spieler verfügbar.'))
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final p = list[i];
                    final inQueue = widget.queued.contains(p.id);
                    final scheme = Theme.of(context).colorScheme;
                    return ListTile(
                      leading: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 30,
                            child: Text(
                              '${widget.rankOf[p.id] ?? i + 1}',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                          const SizedBox(width: 4),
                          ClubBadge(
                            club: p.club,
                            iconUrl: widget.clubIcons[p.club],
                          ),
                        ],
                      ),
                      title: GestufterSpielerName(p.name),
                      // **Position und Schnitt statt Vereinsname** (19.10.2026,
                      // auf Ansage): Das Wappen sagt den Verein; der Punkt
                      // allein sagte fast nichts.
                      subtitle: Text(widget.schnitt.zeile(p)),
                      onTap: () => widget.onProfil(p),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: inQueue
                                ? 'Aus Queue entfernen'
                                : 'Zur Queue hinzufügen',
                            icon: Icon(
                              inQueue
                                  ? Icons.bookmark_added_outlined
                                  : Icons.bookmark_add_outlined,
                              color: inQueue ? scheme.primary : null,
                            ),
                            onPressed: () => widget.onToggleQueue(p.id),
                          ),
                          if (widget.canPick)
                            FilledButton(
                              onPressed: () => widget.onPick(p),
                              child: const Text('Draften'),
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _filterChip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: PillChip(
        label: label,
        selected: selected,
        outlined: true,
        onTap: onTap,
      ),
    );
  }
}

/// Draft-Queue (Wunschliste): priorisierte Spieler, per Ziehen sortierbar.
/// Beim Auto-Pick zieht der Server den obersten noch verfügbaren Spieler.
class _QueueTab extends StatelessWidget {
  const _QueueTab({
    required this.players,
    required this.schnitt,
    required this.canPick,
    required this.onPick,
    required this.onRemove,
    required this.onReorder,
    required this.onProfil,
  });

  final ValueChanged<FantasyPlayer> onProfil;
  final DraftSchnitte schnitt;
  final List<FantasyPlayer> players;
  final bool canPick;
  final Future<void> Function(FantasyPlayer) onPick;
  final ValueChanged<String> onRemove;
  final ValueChanged<List<String>> onReorder;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (players.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Queue leer', textAlign: TextAlign.center),
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Ziehen zum Sortieren',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              // Die Regel dahinter steht auf Nachfrage (Design-Ideen
              // Punkt 4).
              const SizedBox(
                height: 20,
                width: 28,
                child: OverflowBox(
                  maxHeight: 44,
                  maxWidth: 44,
                  child: InfoKnopf(
                    titel: 'Wunschliste',
                    text:
                        'Bist du abwesend oder verpasst deinen Pick, wird '
                        'von oben automatisch gedraftet.',
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: players.length,
            onReorderItem: (oldIndex, newIndex) {
              final ids = players.map((p) => p.id).toList();
              final item = ids.removeAt(oldIndex);
              ids.insert(newIndex, item);
              onReorder(ids);
            },
            itemBuilder: (context, i) {
              final p = players[i];
              return ListTile(
                key: ValueKey(p.id),
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: scheme.primary.withValues(alpha: 0.15),
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(fontSize: 11, color: scheme.primary),
                  ),
                ),
                title: GestufterSpielerName(p.name),
                subtitle: Text(schnitt.zeile(p)),
                // Antippen öffnet das Profil; gedraftet wird über den Knopf.
                onTap: () => onProfil(p),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (canPick)
                      FilledButton(
                        onPressed: () => onPick(p),
                        child: const Text('Draften'),
                      ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Entfernen',
                      icon: const Icon(Icons.close),
                      onPressed: () => onRemove(p.id),
                    ),
                    ReorderableDragStartListener(
                      index: i,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(Icons.drag_handle),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Reihenfolge auf dem Platz: Sturm oben, Torwart unten (wie in der
/// Aufstellung).
const _pitchOrder = [
  PlayerPosition.fwd,
  PlayerPosition.mid,
  PlayerPosition.def,
  PlayerPosition.gk,
];

/// Übersicht des eigenen Kaders als Fußballfeld: pro Position die schon
/// gedrafteten Spieler plus Ziel-/Leerplätze aus der Kader-Konfig, damit man
/// beim Draften sofort sieht, wo noch Bedarf ist. Read-only.
class _MyTeamTab extends StatelessWidget {
  const _MyTeamTab({
    required this.byPos,
    required this.roster,
    required this.clubIcons,
  });

  final Map<PlayerPosition, List<FantasyPlayer>> byPos;
  final RosterConfig roster;
  final Map<String, String?> clubIcons;

  /// Feste Startelf-Formation 4-3-3 (TW 1, ABW 4, MF 3, ST 3). Überzählige
  /// Spieler einer Position landen auf der Bank.
  int _starters(PlayerPosition pos) => switch (pos) {
    PlayerPosition.gk => 1,
    PlayerPosition.def => 4,
    PlayerPosition.mid => 3,
    PlayerPosition.fwd => 3,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = byPos.values.fold<int>(0, (a, l) => a + l.length);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Text(
            '$size von ${roster.squadSize} Spielern gedraftet',
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          DunkleInsel(
            child: Container(
              height: 440,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: pitchGradient,
              ),
              child: CustomPaint(
                painter: const PitchLinesPainter(mitStreifen: false),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 4,
                  ),
                  child: Column(
                    children: [
                      for (final pos in _pitchOrder) Expanded(child: _row(pos)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          _bench(context),
        ],
      ),
    );
  }

  /// Bank: überzählige Spieler (über die feste 4-3-3-Startelf hinaus, z. B. der
  /// 5. Abwehrspieler) plus leere Bankplätze bis zur konfigurierten Bankgröße
  /// ([RosterConfig.bench]) — auch schon vor dem Draft sichtbar.
  Widget _bench(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final overflow = <(PlayerPosition, FantasyPlayer)>[];
    for (final pos in _pitchOrder) {
      final players = byPos[pos] ?? const <FantasyPlayer>[];
      for (final p in players.skip(_starters(pos))) {
        overflow.add((pos, p));
      }
    }
    final benchSize = roster.bench;
    if (benchSize <= 0 && overflow.isEmpty) return const SizedBox.shrink();
    final empties = (benchSize - overflow.length).clamp(0, 99);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bank (${overflow.length}/$benchSize)',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (pos, p) in overflow) _benchChip(context, pos, p),
              for (var i = 0; i < empties; i++) _benchEmpty(context),
            ],
          ),
        ],
      ),
    );
  }

  Widget _benchChip(BuildContext context, PlayerPosition pos, FantasyPlayer p) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClubBadge(club: p.club, iconUrl: clubIcons[p.club], size: 22),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _short(p.name).toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: Schrift.ueberschriftGewicht,
                  color: positionColor(pos),
                ),
              ),
              const SizedBox(height: 2),
              PositionPill(pos: pos),
            ],
          ),
        ],
      ),
    );
  }

  Widget _benchEmpty(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.event_seat_outlined,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Text(
            'Bank frei',
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _row(PlayerPosition pos) {
    final players = byPos[pos] ?? const <FantasyPlayer>[];
    final target = _starters(pos);
    // Nur die Startelf-Plätze zeigen; Überzählige stehen auf der Bank.
    final starters = players.take(target).toList();
    final empties = (target - starters.length).clamp(0, 99);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final p in starters) _chip(pos, p),
        for (var i = 0; i < empties; i++) _chip(pos, null),
      ],
    );
  }

  Widget _chip(PlayerPosition pos, FantasyPlayer? p) {
    return SizedBox(
      width: 62,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (p == null)
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.12),
                border: Border.all(color: Colors.white38, width: 1.2),
              ),
              child: const Icon(Icons.add, color: Colors.white54, size: 18),
            )
          else
            Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
              ),
              padding: const EdgeInsets.all(3),
              child: ClubBadge(
                club: p.club,
                iconUrl: clubIcons[p.club],
                size: 38,
              ),
            ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.black38,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              p == null ? pos.short : _short(p.name).toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              // Name/Positionskürzel in der Positionsfarbe.
              style: TextStyle(
                color: positionColor(pos),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _short(String name) {
    final parts = name.trim().split(' ');
    return parts.length > 1 ? parts.last : name;
  }
}

/// Spieler-Tab mit Unter-Tabs: „Verfügbar" (Spielerliste) und „Queue".
class _PlayersTab extends StatelessWidget {
  const _PlayersTab({
    required this.available,
    required this.queue,
    required this.queueCount,
  });

  final Widget available;
  final Widget queue;
  final int queueCount;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          SegmentedTabBar(
            tabs: [
              const Tab(text: 'Verfügbar'),
              Tab(text: 'Queue ($queueCount)'),
            ],
          ),
          Expanded(child: TabBarView(children: [available, queue])),
        ],
      ),
    );
  }
}

/// Eine Board-Spalte: entweder ein echter Teilnehmer oder ein freies
/// Platzhalter-Team (Team N).
class _BoardCol {
  const _BoardCol({
    required this.label,
    this.userId,
    this.mine = false,
    this.autoPick = false,
  });
  final String label;
  final String? userId; // null = Platzhalter
  final bool mine;
  final bool autoPick;
}

// **Das Board trägt keine Flächenfarben mehr.** Es hatte grün für jedes
// beigetretene Team, rot für das ziehende und die volle Positionsfarbe in
// jeder gedrafteten Zelle — gemeldet als „viel zu bunt, man blickt gar nicht
// durch". Geblieben ist Hell für den Zustand und ein 6-Punkt-Punkt für die
// Position.

/// „Nico Schlotterbeck" → „Nico". Leer, wenn der Name nur aus einem Wort
/// besteht — dann trägt die untere Zeile alles, und eine leere Zeile darüber
/// wäre nur Luft.
String _vorname(String voll) {
  final teile = voll.trim().split(RegExp(r'\s+'));
  return teile.length < 2 ? '' : teile.sublist(0, teile.length - 1).join(' ');
}

/// „Nico Schlotterbeck" → „Schlotterbeck". Bei einteiligen Namen der ganze.
String _nachname(String voll) {
  final teile = voll.trim().split(RegExp(r'\s+'));
  return teile.isEmpty ? voll : teile.last;
}

/// Hell — das Zeichen dieser App für „gewählt / das bist du“.

/// Kopfzelle einer Board-Spalte: Kartengrund und Haarlinie, hell für den
/// Zug, neutral für Platzhalter) plus optionales „AUTO"-Badge.
class _BoardHeaderCell extends StatelessWidget {
  const _BoardHeaderCell({
    required this.col,
    required this.isCurrent,
    required this.width,
    required this.scheme,
    required this.child,
  });

  final _BoardCol col;
  final bool isCurrent;
  final double width;
  final ColorScheme scheme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final placeholder = col.userId == null;
    // **Kein grüner Block je Team.** Vorher trug jede beigetretene Spalte eine
    // volle grüne Fläche und die ziehende eine rote — vier bis achtzehn
    // Farbklötze nebeneinander, und der eine, auf den es ankam, ging darin
    // unter. Dasselbe Urteil wie bei den Ligakarten auf dem Startbildschirm:
    // Vier Farbflächen rufen gleich laut.
    //
    // Jetzt: Kartengrund und Haarlinie für alle, **hell** für den, der gerade
    // zieht — dieselbe Auszeichnung, mit der diese App überall „gewählt / das
    // bist du" sagt.
    final grund = isCurrent
        ? Color.alphaBlend(
            Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.16),
            Theme.of(context).cardColor,
          )
        : Theme.of(context).cardColor;
    // Einzeilig, damit alle Kopf-Karten gleich groß bleiben — Auto-Pick zeigt
    // ein kleines Roboter-Symbol inline (live, sobald ein Team abwesend ist).
    // **Derselbe Außenabstand wie die Felder darunter** (1 Punkt). Mit 1,5
    // wuchs jede Spalte im Kopf um einen Punkt mehr als im Raster — bei
    // achtzehn Teams standen die Felder ganz rechts 18 Punkte neben ihrem
    // Namen.
    return Container(
      width: width,
      height: 40,
      margin: const EdgeInsets.all(1),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: placeholder ? null : grund,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isCurrent
              ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55)
              : Theme.of(context).dividerColor,
        ),
      ),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (col.autoPick) ...[
            Tooltip(
              message: 'Auto-Pick (abwesend)',
              child: Icon(
                Icons.auto_mode_outlined,
                size: 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 3),
          ],
          Flexible(child: child),
        ],
      ),
    );
  }
}

/// Draft-Board als Raster: Spalten = Teams (Draft-Reihenfolge, inkl. freier
/// Platzhalter-Teams bis zur Teilnehmerzahl), Zeilen = Runden. Jede Zelle zeigt
/// den Pick-Code (1.01, 1.02 …) und – falls schon gepickt – den Spieler. Der
/// aktuelle Pick ist hervorgehoben.
/// Das Draft-Board: Runden als Zeilen, Teams als Spalten.
///
/// Öffentlich, weil es nach dem Draft ein zweites Zuhause hat: Über die
/// Liga-Einstellungen lässt es sich als [DraftBoardScreen] wieder aufmachen,
/// ohne den ganzen Draft-Raum samt Sekunden-Ticker und Auto-Pick hochzufahren.
class DraftBoard extends StatelessWidget {
  const DraftBoard({
    super.key,
    required this.picks,
    required this.playerById,
    required this.managers,
    required this.maxTeams,
    required this.rounds,
    required this.currentManagerId,
    required this.currentRound,
    required this.myId,
    required this.showPlaceholders,
    this.rechte,
    this.aktuellerPick,
    this.clubIcons = const {},
    this.draftLaeuft = false,
  });

  /// **„AUTO" im Kopf nur, solange dieser Draft läuft** (31.10.2026,
  /// gemeldet: „manche haben noch Auto-Pick vom vorherigen Draft drin").
  /// Der Schalter sagt, wie jemand im laufenden Draft pickt — im Nachschau-
  /// Board und vor dem Start ist er keine Auskunft. Das „AUTO" an einzelnen
  /// Picks bleibt: Es sagt, wie dieser Pick zustande kam.
  final bool draftLaeuft;

  /// Wappen je Verein (`clubIconsProvider`) — klein oben rechts in der Zelle.
  final Map<String, String?> clubIcons;

  /// **Gehandelte Picks des Reset-Drafts** (0145). Ist die Karte gesetzt,
  /// steht ein Pick in der Spalte seines **ursprünglichen** Teams, nach
  /// Pick-Nummer einsortiert — ein Team kann dann zwei Picks in einer Runde
  /// haben, und nach Manager eingeordnet überschrieben sie sich. Gehört der
  /// Pick inzwischen jemand anderem, steht sein Name in der Zelle.
  final Map<PickKey, String>? rechte;

  /// 0-basierter Index des Picks, der gerade dran ist (nur mit [rechte]).
  final int? aktuellerPick;

  final List<DraftPick> picks;
  final Map<String, FantasyPlayer> playerById;
  final List<FantasyManager> managers;
  final int? maxTeams;
  final int rounds;
  final String? currentManagerId;
  final int currentRound;
  final String? myId;

  /// Freie Platzhalter-Teams (Team N) nur im Setup anzeigen. Sobald der Draft
  /// läuft, zählen nur die tatsächlich teilnehmenden Teams — die Pick-Nummern
  /// (1.01 …) richten sich dann nach der echten Teamzahl/Draftorder.
  final bool showPlaceholders;

  static const _colW = 92.0;
  static const _rowH = 60.0;
  static const _labelW = 34.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (managers.isEmpty || rounds <= 0) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Sobald der Draft startet, erscheint hier das Board.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    // Echte Teams nach Draft-Position (Slot 1..); ohne Position stabil ans Ende.
    final real = [...managers]
      ..sort((a, b) {
        final pa = a.draftPosition ?? 1 << 30;
        final pb = b.draftPosition ?? 1 << 30;
        return pa.compareTo(pb);
      });
    // Spalten = echte Teams + freie Platzhalter-Teams bis zur Teilnehmerzahl.
    final cols = <_BoardCol>[
      for (final m in real)
        _BoardCol(
          label: m.display,
          userId: m.userId,
          mine: m.userId == myId,
          autoPick: draftLaeuft && m.autoPick,
        ),
    ];
    final target =
        (showPlaceholders && maxTeams != null && maxTeams! > cols.length)
        ? maxTeams!
        : cols.length;
    for (var i = cols.length; i < target; i++) {
      cols.add(_BoardCol(label: 'Team ${i + 1}'));
    }
    final n = cols.length;
    // Pick je Zelle: normal nach (Runde, Manager), mit gehandelten Picks
    // nach Pick-Nummer (Runde, Spalte) — siehe [rechte].
    int spalteVon(int pickIndex) {
      final pos = pickIndex % n;
      return (pickIndex ~/ n).isEven ? pos : n - 1 - pos;
    }

    final pickByCell = <String, DraftPick>{
      for (final p in picks)
        if (rechte != null)
          '${p.round}:#${spalteVon(p.pickNumber - 1)}': p
        else
          '${p.round}:${p.managerId}': p,
    };
    final nameVon = {for (final m in managers) m.userId: m.display};

    return SingleChildScrollView(
      scrollDirection: Axis.vertical,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Kopfzeile: beigetretene Teams grün, das ziehende Team rot,
            // Platzhalter neutral. Auto-Pick-Teams zeigen ein „AUTO"-Badge.
            Row(
              children: [
                const SizedBox(width: _labelW),
                for (final c in cols)
                  _BoardHeaderCell(
                    col: c,
                    isCurrent: c.userId != null && c.userId == currentManagerId,
                    width: _colW,
                    scheme: scheme,
                    child: Text(
                      c.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: c.userId == null
                            ? scheme.onSurfaceVariant.withValues(alpha: 0.6)
                            : c.mine
                            ? context.farben.gruen
                            : scheme.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
            const Divider(height: 1),
            for (var r = 1; r <= rounds; r++)
              Row(
                children: [
                  SizedBox(
                    width: _labelW,
                    height: _rowH,
                    child: Center(
                      child: Text(
                        'R$r',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  for (var s = 0; s < n; s++)
                    _cell(
                      context,
                      round: r,
                      slot: s,
                      n: n,
                      col: cols[s],
                      pick: cols[s].userId == null
                          ? null
                          : (rechte != null
                                ? pickByCell['$r:#$s']
                                : pickByCell['$r:${cols[s].userId}']),
                      meiner: () {
                        final u = cols[s].userId;
                        if (u == null || myId == null) return false;
                        final b = rechte == null
                            ? u
                            : besitzerVon(rechte!, r, u);
                        return b == myId;
                      }(),
                      besitzerName: () {
                        final u = cols[s].userId;
                        if (rechte == null || u == null) return null;
                        final b = besitzerVon(rechte!, r, u);
                        if (b == u) return null;
                        return b == myId ? 'Dein Pick' : (nameVon[b] ?? '?');
                      }(),
                      isCurrent: rechte != null && aktuellerPick != null
                          ? (aktuellerPick! ~/ n + 1 == r &&
                                spalteVon(aktuellerPick!) == s)
                          : cols[s].userId != null &&
                                cols[s].userId == currentManagerId &&
                                r == currentRound,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _cell(
    BuildContext context, {
    required int round,
    required int slot,
    required int n,
    required _BoardCol col,
    required DraftPick? pick,
    required bool isCurrent,
    String? besitzerName,
    bool meiner = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    // Snake: ungerade Runden vorwärts, gerade rückwärts (0-basiert: round-1).
    final round0 = round - 1;
    final pickInRound = round0.isEven ? slot + 1 : n - slot;
    final code = '$round.${pickInRound.toString().padLeft(2, '0')}';
    final player = pick == null ? null : playerById[pick.playerId];
    // Gedraftet, aber der lokale Pool kennt den Spieler nicht: Der Pool wird
    // einmal je App-Sitzung geladen, `sync-squads` spielt aber täglich Zugänge
    // ein, und der Auto-Pick zieht serverseitig aus der vollen Tabelle. Die
    // Zelle zeigte dann nur ihren Pick-Code — also exakt das Bild eines freien
    // Feldes, obwohl gedraftet wurde. Sie bekommt jetzt Fläche und Text; der
    // Pool lädt parallel nach (siehe _poolNachladenFallsUnbekannt).
    final unbekannt = pick != null && player == null;
    final placeholder = col.userId == null;
    // **Neutrale Fläche, die Position als Strich** (20.10.2026, auf Ansage:
    // „immer noch so viel Farbe auf Farbe auf Farbe, ziemlich
    // unübersichtlich, wenn das Board gefüllt ist").
    //
    // Davor lagen drei Fassungen, und jede ist gemeldet worden: die volle
    // Positionsfarbe je Zelle („viel zu bunt"), gar keine Fläche mit einem
    // 6-Punkt-Punkt („sieht alles so gleich aus … die Punkte sehen
    // beschissen aus") und die gedämpfte Fläche bei 22 %, die gefüllt immer
    // noch über zweihundert getönte Felder ergab. Jetzt trägt die Zelle den
    // Kartengrund (gefüllt eine Spur heller als leer), und die Position steht
    // als **3-Punkt-Strich am linken Rand** — dieselbe Form wie überall sonst
    // in der App (`PositionsStrich`) — oben rechts steht das Vereinswappen. Der
    // Strich ist voll gesättigt, aber schmal: Über das Raster gelesen ergibt
    // er eine Spalte aus Farbmarken, die man überfliegen kann, ohne dass die
    // Fläche ruft.
    final karte = Theme.of(context).cardColor;
    final gefuellt = player != null || unbekannt;
    final grund0 = gefuellt
        ? Color.alphaBlend(scheme.onSurface.withValues(alpha: 0.05), karte)
        : karte;
    // **Eigene Picks grün umrandet, nicht die eigene Spalte heller**
    // (20.10.2026, auf Ansage: „fällt nicht so sehr auf, unschön von der
    // Farbe"). Die Spalte eine Spur heller zu tönen sah man kaum, und seit
    // Picks gehandelt werden, stimmte es auch nicht mehr: Ein abgegebener
    // Pick steht in der eigenen Spalte, ein erhandelter in einer fremden.
    // Grün heißt in dieser App „ich" — als Rahmen und Schrift, nie als
    // Fläche (siehe „Verboten: grün gestochene Flächen").
    final grund = grund0;
    final strich = player == null
        ? null
        : positionColor(player.position, context.farben);

    return Container(
      width: _colW,
      height: _rowH,
      margin: const EdgeInsets.all(1),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: placeholder && player == null ? null : grund,
        borderRadius: BorderRadius.circular(8),
        // **Eine Kante für alle**, und Farbe nur für den Zustand „hier ist
        // gerade jemand dran" — hell, nicht grün: Der Zug läuft nicht, er
        // wartet auf eine Entscheidung.
        // Am Zug: hell. Eigener Pick: grün — auch, wenn er gerade dran ist,
        // dann kräftiger.
        border: Border.all(
          color: meiner
              ? context.farben.gruen.withValues(alpha: isCurrent ? 1 : 0.75)
              : isCurrent
              ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65)
              : Theme.of(context).dividerColor,
          width: meiner ? (isCurrent ? 2 : 1.5) : (isCurrent ? 1.4 : 1),
        ),
      ),
      // **Drei Zeilen statt zwei, und der Nachname führt.** Auf Ansage: die
      // Picknummer klein in die obere linke Ecke, darunter der Vorname, unten
      // der Nachname. Das ist die Ordnung, in der man eine Spielerkarte liest
      // — die Nummer ordnet die Zelle ins Raster ein, der Name ist der
      // Inhalt, und von einem Namen trägt der Nachname die Erkennung.
      //
      // **Beide Namenszeilen schrumpfen, statt zu kappen** (`FittedBox`) —
      // dieselbe Regel wie im Live-Tab und auf den Ligakarten. In 80 Punkten
      // Breite wäre „Schlotterb…" keine Auskunft.
      child: Stack(
        children: [
          if (strich != null)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(width: 3, color: strich),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      code,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: meiner
                            ? context.farben.gruen
                            : scheme.onSurfaceVariant.withValues(
                                alpha: placeholder ? 0.5 : 0.85,
                              ),
                      ),
                    ),
                    if (pick?.isAuto ?? false) ...[
                      const SizedBox(width: 3),
                      Text(
                        'AUTO',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    // **Das Wappen statt des Kürzels** (20.10.2026, auf
                    // Ansage): Die Position sagt schon der Strich am Rand,
                    // der Verein fehlte in der Zelle.
                    if (player != null) ...[
                      const Spacer(),
                      ClubBadge(
                        club: player.club,
                        iconUrl: clubIcons[player.club],
                        size: 14,
                      ),
                    ],
                  ],
                ),
                // Gehandelter Pick: wer ihn jetzt hat. Steht auch nach dem Ziehen
                // da, sonst stünde ein fremder Spieler kommentarlos in der Spalte.
                if (besitzerName != null)
                  Row(
                    children: [
                      Icon(
                        Icons.swap_horiz,
                        size: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 2),
                      Expanded(
                        child: Text(
                          besitzerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                const Spacer(),
                if (player != null) ...[
                  if (_vorname(player.name).isNotEmpty)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _vorname(player.name).toUpperCase(),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.1,
                          color: scheme.onSurface.withValues(alpha: 0.75),
                        ),
                      ),
                    ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _nachname(player.name).toUpperCase(),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.1,
                        fontWeight: Schrift.ueberschriftGewicht,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ] else if (unbekannt)
                  Text(
                    'Wird geladen …',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// **Der Schnitt im Draft-Raum** (19.10.2026, auf Ansage): Ø je Einsatz der
/// **laufenden** Saison, sobald sie einen gewerteten Spieltag hat — sonst
/// der der **Vorsaison**. Zeigt die Vorsaison, steht ihr Jahr dabei („Ø 25/26
/// 8,4"), damit niemand eine alte Zahl für eine neue hält.
/// Zählt im Draft die laufende Saison? Im Rückrunden-Draft (`reset`) immer,
/// sonst ab Spieltag 3 — also sobald zwei Spieltage gewertet sind.
bool laufendeSaisonZaehlt({required String phase, required int gewertet}) =>
    phase == 'reset' || gewertet >= 2;

class DraftSchnitte {
  DraftSchnitte._(this._saison, this._regeln, this._jahr);

  factory DraftSchnitte.aus({
    required Map<int, Map<String, PlayerMatchStats>>? laufend,
    required List<int> abgepfiffen,
    required Map<int, Map<String, PlayerMatchStats>>? vorsaison,
    required int saison,
    required FantasyScoringRules regeln,
  }) {
    final fertig = gewerteteRunden(abgepfiffen, laufend?.keys ?? const []);
    final aktuell = {
      for (final e in (laufend ?? const {}).entries)
        if (fertig.contains(e.key)) e.key: e.value,
    };
    if (aktuell.isNotEmpty) return DraftSchnitte._(aktuell, regeln, null);
    final alt = vorsaison ?? const <int, Map<String, PlayerMatchStats>>{};
    String zwei(int j) => (j % 100).toString().padLeft(2, '0');
    final jahr = '${zwei(saison - 1)}/${zwei(saison)}';
    return DraftSchnitte._(alt, regeln, alt.isEmpty ? null : jahr);
  }

  final Map<int, Map<String, PlayerMatchStats>> _saison;
  final FantasyScoringRules _regeln;

  /// Saison der Zahl, wenn es die Vorsaison ist; sonst `null`.
  final String? _jahr;

  final _cache = <String, SpielerSchnitt?>{};

  SpielerSchnitt? _von(FantasyPlayer p) => _cache.putIfAbsent(
    p.id,
    () => _saison.isEmpty
        ? null
        : spielerSchnitt(
            saison: _saison,
            spielerId: p.id,
            position: p.position,
            regeln: _regeln,
          ),
  );

  double? von(FantasyPlayer p) => _von(p)?.punkteJeEinsatz;

  /// Gesamtpunkte, `null` ohne Daten.
  double? gesamt(FantasyPlayer p) => _von(p)?.gesamt;

  /// „ABW · 92,4 Pkt. · Ø 8,4" (16.12.2026, auf Ansage: erst die
  /// Gesamtpunkte, nach denen sortiert wird, dann der Schnitt; ohne
  /// Spielzahl), bei der Vorsaison „ABW · 25/26 · 92,4 Pkt. · Ø 8,4".
  /// Ohne Einsatz nur die Position.
  String zeile(FantasyPlayer p) {
    final s = _von(p);
    final schnitt = s?.punkteJeEinsatz;
    if (s == null || schnitt == null) return p.position.label;
    // Kurze Position, sonst bricht die Zeile um.
    return '${p.position.short} · ${_jahr == null ? '' : '$_jahr · '}'
        '${formatPoints(s.gesamt)} Pkt. · Ø ${formatPoints(schnitt)}';
  }
}

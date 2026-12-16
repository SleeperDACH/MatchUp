import 'logic/gemeldeter_kader.dart';
import 'dart:async';
import 'logic/wertungs_kader.dart';
import 'logic/h2h_grundlage.dart';
import 'logic/reset_draft.dart';
import 'logic/draft_rechte.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_config.dart';
import '../../core/data/live_mit_rueckfall.dart';
import '../../core/data/openligadb/openligadb_provider.dart';
import '../../core/logic/round_robin.dart';
import '../../core/logic/vereins_kuerzel.dart';
import '../../core/models/chat_message.dart';
import '../../core/models/models.dart';
import '../auth/providers.dart';
import '../tippspiel/providers.dart'
    show chatLastReadProvider, sportsProviderFor;
import 'data/db_fantasy_data_provider.dart';
import 'data/draft_repository.dart';
import 'data/fantasy_data_provider.dart';
import 'data/fantasy_league_repository.dart';
import 'data/fantasy_stats_source.dart';
import 'data/round_scoring_service.dart';
import 'data/seed_player_pool.dart';
import 'logic/aufstellungs_prognose.dart';
import 'logic/draft_ranking.dart';
import 'logic/fantasy_scoring_engine.dart';
import 'logic/fortschreibung.dart';
import 'logic/siegchance.dart';
import 'models/fantasy_models.dart';
import 'models/ausfall_historie.dart';
import 'models/player_absence.dart';
import 'models/roster_move.dart';
import 'models/trade.dart';
import 'logic/waiver_fenster.dart';

final fantasyLeagueRepositoryProvider = Provider<FantasyLeagueRepository>(
  (ref) => FantasyLeagueRepository(Supabase.instance.client),
);

final draftRepositoryProvider = Provider<DraftRepository>(
  (ref) => DraftRepository(Supabase.instance.client),
);

/// Datenquelle für Spielerpool und (später) Live-Punkte. Mit Server der
/// DB-Pool; ohne Konfiguration der Offline-Seed.
final fantasyDataProvider = Provider<FantasyDataProvider>(
  (ref) => AppConfig.isSupabaseConfigured
      ? DbFantasyDataProvider(Supabase.instance.client)
      : const SeedFantasyDataProvider(),
);

/// Startjahr der aktuellen Fantasy-Saison (Bundesliga-Rhythmus).
final fantasySeasonProvider = Provider<int>(
  (ref) => Leagues.bundesliga.seasonFor(DateTime.now()),
);

/// Die eigenen Fantasy-Ligen — **live**.
///
/// War ein `FutureProvider` und lud damit genau einmal. Ein gestarteter Draft
/// oder eine neu beigetretene Liga erschien erst nach einem vollständigen
/// App-Neustart; gemeldet wurde das als Performance-Problem.
final myFantasyLeaguesProvider = StreamProvider<List<FantasyLeague>>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return Stream.value(const <FantasyLeague>[]);
  return ref.watch(fantasyLeagueRepositoryProvider).myLeaguesStream();
});

/// Die Mitglieder einer Liga — **live**.
///
/// Ebenfalls vorher ein `FutureProvider`. Der Draft-Raum hat das mit einem
/// `ref.invalidate` alle zwei Sekunden überdeckt — eine Notlösung, die die
/// Liste nur *dort* aktuell hielt und dafür im Sekundentakt abfragte. Die ist
/// mit dieser Umstellung entfallen.
///
/// `asyncMap` statt `map`: Der Stream ist nur die Klingel (siehe
/// [FantasyLeagueRepository.memberChanges]), die Liste mit Namen und Avataren
/// kommt aus der vollständigen Abfrage.
/// **Und die Liste hängt nicht an der Realtime-Verbindung.** Scheitert das
/// Abonnement beim Start (`RealtimeSubscribeException`, Status `timedOut`),
/// wirft der Strom, und die Mitglieder kommen gar nicht — der MatchUp-Tab
/// stünde dann auf „Matchups konnten nicht geladen werden", obwohl die
/// gewöhnliche Abfrage sie liefert. [liveMitRueckfall] holt den Schnappschuss
/// über HTTP und verbindet sich mit wachsendem Abstand neu.
final fantasyManagersProvider =
    StreamProvider.family<List<FantasyManager>, String>((ref, leagueId) {
      final repo = ref.watch(fantasyLeagueRepositoryProvider);
      return liveMitRueckfall(
        abfrage: () => repo.managers(leagueId),
        strom: () => repo
            .memberChanges(leagueId)
            .asyncMap((_) => repo.managers(leagueId)),
      );
    });

/// Verwaiste Teams einer Liga (für die Admin-Zuweisung).
final vacantTeamsProvider = FutureProvider.family<List<FantasyManager>, String>(
  (ref, leagueId) {
    return ref.watch(fantasyLeagueRepositoryProvider).vacantTeams(leagueId);
  },
);

/// Nach Draft-Start beigetretene Mitglieder ohne Team (warten auf Zuweisung).
final pendingMembersProvider =
    FutureProvider.family<List<FantasyManager>, String>((ref, leagueId) {
      return ref
          .watch(fantasyLeagueRepositoryProvider)
          .pendingMembers(leagueId);
    });

/// Aktuelle Kader der Liga in Echtzeit (Draft + Free Agency).
///
/// **Nach einem Reset (0143) ein [WertungsKader]**: nach außen derselbe
/// aktuelle Kader, dazu der Kader vor dem Reset für die Wertung der
/// Hinrunde ([kaderFuerRunde]). Ohne Reset die schlichte Liste.
final leagueRosterProvider = StreamProvider.family<List<RosterEntry>, String>((
  ref,
  leagueId,
) {
  final reset = ref.watch(_resetKaderProvider(leagueId));
  return ref
      .watch(fantasyLeagueRepositoryProvider)
      .rosterStream(leagueId)
      .map(
        (r) => reset == null
            ? r
            : WertungsKader(
                r,
                vorReset: reset.vorher,
                ersteRundeNachReset: reset.ersteRunde,
              ),
      );
});

/// Kader vor dem Reset und erste Runde danach — `null` ohne Reset oder
/// solange Protokoll oder Spielplan laden. Ein Wert mit Inhaltsgleichheit:
/// Im Reset-Draft ändert jeder Pick Liga und Protokoll, und ohne sie würde
/// der Kaderstrom bei jedem Pick neu abonniert.
final _resetKaderProvider = Provider.family<ResetKader?, String>((
  ref,
  leagueId,
) {
  final info = ref.watch(
    myFantasyLeaguesProvider.select((v) {
      final l = v.valueOrNull?.where((l) => l.id == leagueId).firstOrNull;
      return l?.resetErfolgtAt == null ? null : l!.season;
    }),
  );
  if (info == null) return null;
  final moves = ref.watch(rosterMovesProvider(leagueId)).valueOrNull;
  final fixtures = ref.watch(fantasySeasonFixturesProvider).valueOrNull;
  if (moves == null || fixtures == null) return null;
  final erste = ersteRundeNachReset(fixtures, FantasyLeague.resetTermin(info));
  if (erste == null) return null;
  return ResetKader(kaderVorReset(moves), erste);
});

/// Live-Stream der Chat-Nachrichten einer Fantasy-Liga (älteste zuerst).
final fantasyMessagesProvider =
    StreamProvider.family<List<ChatMessage>, String>((ref, leagueId) {
      return ref.watch(fantasyLeagueRepositoryProvider).messageStream(leagueId);
    });

/// Ungelesene Nachrichten im Liga-Chat? Lokale „gelesen bis"-Marke pro Gerät
/// (teilt sich den generischen Marker mit dem Tippspiel-Chat; Schlüssel =
/// league_id, kollidiert nicht mit den Runden-IDs).
final fantasyUnreadChatProvider = Provider.family<bool, String>((
  ref,
  leagueId,
) {
  final myId = ref.watch(currentUserProvider)?.id;
  final lastRead = ref.watch(chatLastReadProvider(leagueId));
  final messages =
      ref.watch(fantasyMessagesProvider(leagueId)).valueOrNull ?? const [];
  return messages.any(
    (m) =>
        m.userId != myId && (lastRead == null || m.createdAt.isAfter(lastRead)),
  );
});

/// Trade-Angebote einer Liga (RLS: nur eigene Beteiligung) in Echtzeit.
final leagueTradesProvider = StreamProvider.family<List<TradeOffer>, String>((
  ref,
  leagueId,
) {
  return ref.watch(fantasyLeagueRepositoryProvider).tradesStream(leagueId);
});

/// Anzahl offener Trade-Angebote, die an mich gerichtet sind (eingehend,
/// noch nicht beantwortet) — für den auffälligen Hinweis am Trade-Button.
final incomingTradeOffersProvider = Provider.family<int, String>((
  ref,
  leagueId,
) {
  final myId = ref.watch(currentUserProvider)?.id;
  if (myId == null) return 0;
  final trades =
      ref.watch(leagueTradesProvider(leagueId)).valueOrNull ?? const [];
  return trades.where((t) => t.toManager == myId && t.status.isPending).length;
});

/// Meine **vorgemerkten** Trades: angenommen, aber die Spieler haben den Kader
/// noch nicht gewechselt.
///
/// Seit Migration 0088 greift ein Tausch erst 12 Stunden nach dem letzten
/// Spiel der Runde — sonst nähme er einem Manager mitten in der Wertung einen
/// Spieler aus der Elf. Dazwischen liegt ein Zustand, den es vorher nicht gab
/// und den der Kader-Tab zeigen muss: „abgemacht, aber noch nicht vollzogen".
final vorgemerkteTradesProvider = Provider.family<List<TradeOffer>, String>((
  ref,
  leagueId,
) {
  final myId = ref.watch(currentUserProvider)?.id;
  if (myId == null) return const [];
  final trades =
      ref.watch(leagueTradesProvider(leagueId)).valueOrNull ?? const [];
  return [
    for (final t in trades)
      if (t.wartetAufAusfuehrung &&
          (t.fromManager == myId || t.toManager == myId))
        t,
  ]..sort(
    (a, b) => (a.executeAfter ?? a.createdAt).compareTo(
      b.executeAfter ?? b.createdAt,
    ),
  );
});

/// Einzelnes Trade-Angebot samt Positionen (für die Chat-Karte).
final tradeDetailProvider =
    FutureProvider.family<
      ({TradeOffer trade, List<TradeItem> items, List<TradePick> picks})?,
      String
    >((ref, tradeId) {
      return ref.watch(fantasyLeagueRepositoryProvider).tradeById(tradeId);
    });

/// Positionen aller eigenen Trades, gruppiert nach `trade_id` (Echtzeit).
final tradeItemsProvider = StreamProvider<Map<String, List<TradeItem>>>((ref) {
  return ref.watch(fantasyLeagueRepositoryProvider).tradeItemsStream().map((
    items,
  ) {
    final byTrade = <String, List<TradeItem>>{};
    for (final it in items) {
      byTrade.putIfAbsent(it.tradeId, () => []).add(it);
    }
    return byTrade;
  });
});

/// Picks aller eigenen Trades, gruppiert nach `trade_id` (Echtzeit, 0145).
final tradePicksProvider = StreamProvider<Map<String, List<TradePick>>>((ref) {
  return ref.watch(fantasyLeagueRepositoryProvider).tradePicksStream().map((
    picks,
  ) {
    final byTrade = <String, List<TradePick>>{};
    for (final p in picks) {
      byTrade.putIfAbsent(p.tradeId, () => []).add(p);
    }
    return byTrade;
  });
});

/// Gehandelte Picks für den Reset-Draft, als Nachschlagetabelle (0145).
final draftRechteProvider = StreamProvider.family<Map<PickKey, String>, String>(
  (ref, leagueId) {
    return ref
        .watch(fantasyLeagueRepositoryProvider)
        .draftRechteStream(leagueId)
        .map(rechteKarte);
  },
);

/// **Alle Picks des Reset-Drafts mit ihrem Besitzer.** Vor dem Reset in der
/// Reihenfolge der aktuellen Tabelle (Tabellenletzter zuerst, Snake) — wo
/// man gerade stünde. Ab dem Reset-Draft in der festgeschriebenen Folge
/// (`reset_position`). `null`, solange etwas lädt oder die Liga keinen Reset
/// hat.
final resetPicksProvider = Provider.family<List<PickSlot>?, String>((
  ref,
  leagueId,
) {
  final league = ref
      .watch(myFantasyLeaguesProvider)
      .valueOrNull
      ?.where((l) => l.id == leagueId)
      .firstOrNull;
  if (league == null || !league.resetAktiv) return null;
  final rechte = ref.watch(draftRechteProvider(leagueId)).valueOrNull;
  if (rechte == null) return null;
  List<String>? reihenfolge;
  if (league.resetErfolgtAt != null) {
    final managers = ref.watch(fantasyManagersProvider(leagueId)).valueOrNull;
    final mitPosition = [
      for (final m in managers ?? const <FantasyManager>[])
        if (m.resetPosition != null) m,
    ]..sort((a, b) => a.resetPosition!.compareTo(b.resetPosition!));
    if (mitPosition.isNotEmpty) {
      reihenfolge = [for (final m in mitPosition) m.userId];
    }
  }
  reihenfolge ??= [
    for (final m in ref.watch(resetReihenfolgeProvider(leagueId)) ?? const [])
      m.userId,
  ];
  if (reihenfolge.isEmpty) return null;
  return resetPicks(
    reihenfolge: reihenfolge,
    runden: league.rounds,
    rechte: rechte,
    fest: league.resetErfolgtAt != null,
  );
});

/// Spieler-IDs auf dem Waiver-Wire (nach Drop claim-only) in Echtzeit.
final waiverPlayersProvider = StreamProvider.family<Set<String>, String>((
  ref,
  leagueId,
) {
  return ref
      .watch(fantasyLeagueRepositoryProvider)
      .waiverPlayersStream(leagueId);
});

/// Eigene Waiver-Anträge der Liga in Echtzeit.
final myWaiverClaimsProvider = StreamProvider.family<List<WaiverClaim>, String>(
  (ref, leagueId) {
    return ref
        .watch(fantasyLeagueRepositoryProvider)
        .myWaiverClaimsStream(leagueId);
  },
);

/// **Ausfälle je Spieler** — verletzt oder gesperrt (Echtzeit).
///
/// Leer im lokalen Modus; die Oberfläche zeigt dann schlicht kein Symbol.
final absencesProvider = StreamProvider<Map<String, PlayerAbsence>>((ref) {
  if (!AppConfig.isSupabaseConfigured) {
    return Stream.value(const <String, PlayerAbsence>{});
  }
  return ref.watch(fantasyLeagueRepositoryProvider).absencesStream();
});

/// **Ausfall-Historie eines Spielers** fürs Profil. Lädt neu, wenn sich die
/// aktuellen Ausfälle ändern — dieselbe Klingel wie die Ausfallzeile.
final ausfallHistorieProvider = FutureProvider.autoDispose
    .family<AusfallHistorie?, String>((ref, playerId) async {
      if (!AppConfig.isSupabaseConfigured) return null;
      ref.watch(absencesProvider);
      try {
        return await ref
            .read(fantasyLeagueRepositoryProvider)
            .ausfallHistorie(playerId);
      } catch (_) {
        // Älterer Server ohne 0173: der Abschnitt bleibt einfach weg.
        return null;
      }
    });

/// **Kaderbewegungen der Liga**, jüngste zuerst (Echtzeit).
final rosterMovesProvider = StreamProvider.family<List<RosterMove>, String>((
  ref,
  leagueId,
) {
  return ref.watch(fantasyLeagueRepositoryProvider).rosterMovesStream(leagueId);
});

/// Was im Transfers-Bereich auf **mich** wartet: eingehende Trade-Angebote
/// plus eigene offene Waiver-Anträge.
///
/// Beides zusammen, weil die Zeile in der Übersicht eine Zahl trägt und nicht
/// zwei — und weil es dieselbe Frage beantwortet: „muss ich da hin?"
final offeneTransfersProvider = Provider.family<int, String>((ref, leagueId) {
  final eingehend = ref.watch(incomingTradeOffersProvider(leagueId));
  final antraege =
      ref.watch(myWaiverClaimsProvider(leagueId)).valueOrNull ??
      const <WaiverClaim>[];
  return eingehend + antraege.where((c) => c.status.isPending).length;
});

/// Nächste Runde + Waiver-Deadline (2 Tage vor Anstoß) der Saison.
final waiverWindowProvider = FutureProvider<({int? round, DateTime? deadline})>(
  (ref) {
    final season = ref.watch(fantasySeasonProvider);
    return ref.watch(fantasyLeagueRepositoryProvider).waiverWindow(season);
  },
);

/// Alle manuellen Aufstellungen einer Liga in Echtzeit (alle Spieltage).
final leagueLineupsProvider =
    StreamProvider.family<List<FantasyLineup>, String>((ref, leagueId) {
      return ref.watch(fantasyLeagueRepositoryProvider).lineupsStream(leagueId);
    });

/// Aufstellungs-Deadline (erster Anstoß) eines Spieltags der Saison.
final roundDeadlineProvider = FutureProvider.family<DateTime?, int>((
  ref,
  round,
) {
  final season = ref.watch(fantasySeasonProvider);
  return ref
      .watch(fantasyLeagueRepositoryProvider)
      .roundDeadline(season, round);
});

final playerPoolProvider = FutureProvider<List<FantasyPlayer>>((ref) {
  final season = ref.watch(fantasySeasonProvider);
  return ref.watch(fantasyDataProvider).getPlayerPool(season: season);
});

/// Vereinslogos (kanonischer Name → Icon-URL) aus der Bundesliga-Tabelle,
/// um bei Spielern das Vereinswappen zu zeigen. Fällt auf die Vorsaison
/// zurück, falls die aktuelle Tabelle noch leer ist (Saisonstart).
///
/// **Die Wappen kommen von Sportmonks, OpenLigaDB ist nur noch Rückfall.**
/// Gemeldet: „Das Bayer-Leverkusen-Logo fehlt." OpenLigaDB verweist für
/// Leverkusen auf eine fremde Seite, die mit 403 antwortet — bei einer
/// Gemeinschaftsdatenbank kann jede Bildadresse so verschwinden. Sportmonks
/// liefert seine Wappen aus dem eigenen CDN und steckt ohnehin im Spielplan,
/// den die App schon geladen hat; das kostet keinen Abruf.
///
/// Der Schlüssel bleibt der Vereinsname aus `players.club`
/// (OpenLigaDB-Form), denn danach schlagen alle Aufrufer nach. Zugeordnet
/// wird über [vereinKanonisch]: Sportmonks schreibt „FC Köln", der Kader
/// „1. FC Köln".
final clubIconsProvider = FutureProvider<Map<String, String?>>((ref) async {
  final season = ref.watch(fantasySeasonProvider);
  final provider = OpenLigaDbProvider();
  var rows = await provider.getTable(Leagues.bundesliga, season);
  if (rows.isEmpty) {
    rows = await provider.getTable(Leagues.bundesliga, season - 1);
  }
  final sportmonks = <String, String>{};
  try {
    final fixtures = await ref.watch(fantasySeasonFixturesProvider.future);
    for (final f in fixtures) {
      for (final t in [f.home, f.away]) {
        final url = t.iconUrl;
        if (url != null && url.isNotEmpty) {
          sportmonks[vereinKanonisch(t.name)] = url;
        }
      }
    }
  } catch (_) {
    // Ohne Spielplan bleibt es bei OpenLigaDB — lieber alte Wappen als keine.
  }
  return {
    for (final r in rows)
      r.team.name: sportmonks[vereinKanonisch(r.team.name)] ?? r.team.iconUrl,
  };
});

// ------------------------------------------------------------------
// Draft (Realtime)
// ------------------------------------------------------------------

/// Liga-Zustand in Echtzeit (Draft-Status, Picks, Deadline).
final draftLeagueProvider = StreamProvider.family<FantasyLeague?, String>((
  ref,
  leagueId,
) {
  return ref.watch(draftRepositoryProvider).leagueStream(leagueId);
});

/// Alle Picks der Liga in Echtzeit.
final draftPicksProvider = StreamProvider.family<List<DraftPick>, String>((
  ref,
  leagueId,
) {
  return ref.watch(draftRepositoryProvider).picksStream(leagueId);
});

/// Eigene Draft-Queue (Spieler-IDs nach Rang) in Echtzeit.
final draftQueueProvider = StreamProvider.family<List<String>, String>((
  ref,
  leagueId,
) {
  return ref.watch(draftRepositoryProvider).queueStream(leagueId);
});

// ------------------------------------------------------------------
// Scoring (Stats-Feed: serverseitig gespiegelt, Fallback live OpenLigaDB)
// ------------------------------------------------------------------

final roundScoringServiceProvider = Provider<RoundScoringService>(
  (ref) => RoundScoringService(),
);

/// Quelle der Roh-Stats: mit Supabase die Tabelle player_match_stats
/// (Quelle der Wahrheit, Schema bereit für Assists/Karten/Minuten), sonst
/// bzw. als Fallback die Live-Berechnung aus OpenLigaDB.
final fantasyStatsSourceProvider = Provider<FantasyStatsSource>((ref) {
  final live = LiveStatsSource(ref.watch(roundScoringServiceProvider));
  return AppConfig.isSupabaseConfigured
      ? DbStatsSource(Supabase.instance.client, live)
      : live;
});

/// Roh-Aggregate der letzten Saison je Spieler (aus player_season_totals) —
/// Basis für die Draft-Reihung „bester zuerst". Leer im lokalen Modus.
final lastSeasonTotalsProvider = FutureProvider<Map<String, SeasonTotals>>((
  ref,
) async {
  if (!AppConfig.isSupabaseConfigured) return const {};
  final lastSeason = ref.watch(fantasySeasonProvider) - 1;
  final rows = await Supabase.instance.client
      .from('player_season_totals')
      .select()
      .eq('season', lastSeason);
  return {
    for (final r in rows) r['player_id'] as String: SeasonTotals.fromJson(r),
  };
});

/// **Die voraussichtliche Elf** eines Vereins für einen Spieltag.
///
/// Quelle ist Sportmonks (`predictedLineups`, im gebuchten Plan enthalten),
/// gespiegelt von der Edge Function `sync-predicted-lineups`. Gelesen wird
/// über Verein und Spieltag, nicht über die Fixture-ID: Die Prognose hängt an
/// der Sportmonks-Spiegelung, die App an der von OpenLigaDB — dieselbe Partie
/// steht in `fixtures` unter zwei IDs.
///
/// `null` heißt **noch keine Prognose**, nicht „keiner spielt". Sportmonks
/// stellt sie erst ein bis zwei Tage vor Anpfiff bereit (gemessen 29.08.2026);
/// die Oberfläche muss diesen Zustand eigens zeigen.
final prognoseElfProvider =
    FutureProvider.family<PrognoseElf?, ({String club, int runde})>((
      ref,
      k,
    ) async {
      if (!AppConfig.isSupabaseConfigured) return null;
      final season = ref.watch(fantasySeasonProvider);
      final rows = await Supabase.instance.client
          .from('predicted_lineups_v')
          .select()
          .eq('season', season)
          .eq('round', k.runde)
          .eq('club', k.club);
      return PrognoseElf.ausZeilen(
        k.club,
        List<Map<String, dynamic>>.from(rows),
      );
    });

/// **Die gemeldeten Aufstellungen eines Spieltags** — für S11/Bank/X im
/// MatchUp (`logic/gemeldeter_kader.dart`). Fragt rund um die Anstöße alle
/// zwei Minuten nach, sonst nicht.
final gemeldeteKaderProvider = FutureProvider.autoDispose
    .family<GemeldeteKader, int>((ref, runde) async {
      if (!AppConfig.isSupabaseConfigured) return GemeldeteKader.leer;
      final season = ref.watch(fantasySeasonProvider);
      final spiele =
          ref.watch(fantasySeasonFixturesProvider).valueOrNull ??
          const <Fixture>[];
      final warte = naechsteKaderPruefung([
        for (final f in spiele)
          if (f.round == runde) f.kickoff,
      ], DateTime.now());
      if (warte != null) {
        final t = Timer(warte, ref.invalidateSelf);
        ref.onDispose(t.cancel);
      }
      final rows = await Supabase.instance.client
          .from('predicted_lineups_v')
          .select('club,player_id,bank,bestaetigt')
          .eq('season', season)
          .eq('round', runde)
          .eq('bestaetigt', true);
      return GemeldeteKader.ausZeilen(List<Map<String, dynamic>>.from(rows));
    });

/// **Die fortgeschriebene Elf** eines Vereins — die Rückfallebene für die
/// Tage, an denen es noch keine Prognose gibt.
///
/// Sportmonks liefert erst ein bis zwei Tage vor Anpfiff; nachgemessen am
/// 08.09.2026, drei bis fünf Tage vor dem 3. Spieltag, standen für **alle
/// neun** Partien null Einträge. Bis dahin zeigt die App die letzte gemeldete
/// Elf, Ausfälle durch den nominellen Ersatz getauscht — dieselbe
/// Trefferquote wie die gekaufte Prognose (77 % gegen 77 %, gemessen über die
/// Saison 2025/26), nur Tage früher.
///
/// Gerechnet wird in `logic/fortschreibung.dart`; hier steht nur, woher die
/// vier Zutaten kommen. `null` heißt: Es gibt keine gemeldete Elf, aus der
/// sich etwas fortschreiben ließe.
final fortgeschriebeneElfProvider = FutureProvider.family<PrognoseElf?, String>(
  (ref, club) async {
    final spiele = await ref.watch(fantasySeasonFixturesProvider.future);
    final zuletzt = letztesGespieltes(spiele, club);
    if (zuletzt == null) return null;

    final letzte = await ref.watch(
      prognoseElfProvider((club: club, runde: zuletzt.round)).future,
    );
    if (letzte == null) return null;

    final pool = await ref.watch(playerPoolProvider.future);
    final kader = [
      for (final p in pool)
        if (vereinKanonisch(p.club) == vereinKanonisch(club)) p,
    ];

    final ausfaelle =
        ref.watch(absencesProvider).valueOrNull ??
        const <String, PlayerAbsence>{};

    // **Minuten über die ganze Saison, nicht nur den letzten Spieltag.** Wer
    // nominell der Ersatz ist, zeigt sich an der Einsatzzeit über mehrere
    // Spiele; ein einzelner Spieltag, an dem der Stammspieler pausierte, würde
    // sonst den Falschen nach vorn holen.
    final saison =
        ref.watch(seasonStatsProvider).valueOrNull ??
        const <int, Map<String, PlayerMatchStats>>{};
    final minuten = <String, int>{};
    for (final runde in saison.values) {
      for (final e in runde.entries) {
        minuten[e.key] = (minuten[e.key] ?? 0) + e.value.minutes;
      }
    }

    return fortgeschriebeneElf(
      letzte: letzte,
      ausRunde: zuletzt.round,
      vereinsKader: kader,
      faelltAus: faelltAusFuer(ausfaelle, kader),
      minuten: minuten,
    );
  },
);

/// Aktueller bzw. letzter Bundesliga-Spieltag (Standard für die Anzeige).
/// Alle Bundesliga-Fixtures der Fantasy-Saison (Anstoßzeiten, Teams,
/// Ergebnisse) — Basis für die Spieltags-Anzeige und den aktuellen Spieltag.
/// **Dieselbe Quelle wie überall sonst** (05.09.2026). Bis dahin stand hier
/// fest `OpenLigaDbProvider()`, während Live-Tab, Vereinsseite und der Server
/// längst Sportmonks lesen. Zwei Folgen hatte das, und beide sind gemeldet
/// worden:
///
/// * **Ein Spiel aus der Fantasy-Liga öffnete eine leere Detailseite.** Die
///   Fixture-IDs hießen `openligadb:…`, und `matchDetailProvider` leitet den
///   Adapter aus dem Präfix ab — für OpenLigaDB gibt es weder Aufstellung noch
///   Spielverlauf. Gemeldet als „keine Aufstellung, keine Spieldetails, keine
///   Tabelle, nichts".
/// * **Client und Server meinten verschiedene Spielpläne.** Genau daran hing
///   schon einmal „man kann ihn aufnehmen, es passiert überhaupt nichts": Die
///   Waiver-Regeln des Servers rechnen seit 0107 ausschließlich über
///   `sportmonks:`-Zeilen.
///
/// **Der Preis ist die Schreibweise der Vereinsnamen.** `players.club` trägt
/// die OpenLigaDB-Form („1. FC Köln"), Sportmonks schreibt kürzer („FC Köln").
/// Jeder Vergleich zwischen Kader und Spielplan läuft deshalb über
/// [vereinKanonisch] — dieselbe Reparatur, die der Server in Migration 0108
/// hinter sich hat, jetzt auch hier.
final fantasySeasonFixturesProvider = FutureProvider<List<Fixture>>((ref) {
  final season = ref.watch(fantasySeasonProvider);
  return sportsProviderFor(
    Leagues.bundesliga,
  ).getSeasonFixtures(Leagues.bundesliga, season);
});

/// Aktueller Fantasy-Spieltag: er läuft bis zur **Waiver-Frist**, also Montag
/// 15:00 (in englischen Wochen Donnerstag 15:00).
///
/// Vorher galten 24 Stunden nach dem letzten Anpfiff — eine Zahl, die je
/// Spieltag woanders hinfiel: mal Montag 17:30, an einem Spieltag mit
/// Sonntagabendspiel erst 19:30. Jetzt ist es derselbe Zeitpunkt, an dem auch
/// die Waiver-Anträge vergeben werden: Ein Termin in der Woche, nicht drei.
final fantasyCurrentRoundProvider = FutureProvider<int>((ref) async {
  final fixtures = await ref.watch(fantasySeasonFixturesProvider.future);
  return currentFantasyRound(fixtures, DateTime.now());
});

/// **Der Spieltag, den man aufstellt** — nicht der, den man anschaut.
///
/// Die beiden fallen einen Tag lang auseinander: Ein beendeter Spieltag bleibt
/// nach [currentFantasyRound] noch 24 Stunden stehen, damit man die Abrechnung
/// sieht. Für die *Aufstellung* ist das aber die falsche Antwort — sobald das
/// letzte Spiel abgepfiffen ist, plant man den nächsten.
///
/// Gemeldet als handfeste Lücke: Zwischen der Waiver-Frist (Montag 15:00) und
/// dem Spieltagswechsel (24 h nach dem letzten Anpfiff, hier Montag 17:30)
/// konnte man Spieler holen, sie aber nirgends hinstellen — der
/// Aufstellungs-Schirm zeigte noch den alten, komplett gesperrten Spieltag.
///
/// Der Server hat damit nichts zu tun: `fantasy_set_lineup` prüft je Spieler
/// nur dessen eigenen Anpfiff und nähme eine Aufstellung für den nächsten
/// Spieltag jederzeit an. Der Riegel war allein die Oberfläche.
final fantasyAufstellungsRundeProvider = FutureProvider<int>((ref) async {
  final fixtures = await ref.watch(fantasySeasonFixturesProvider.future);
  return aufstellungsRunde(fixtures, DateTime.now());
});

/// Pure Regel für [fantasyAufstellungsRundeProvider].
///
/// Ist die laufende Runde **vollständig abgepfiffen**, zählt die nächste. Gibt
/// es keine nächste, bleibt es bei der letzten — am Saisonende gibt es nichts
/// mehr aufzustellen, und eine Runde 35 wäre eine Erfindung.
int aufstellungsRunde(List<Fixture> fixtures, DateTime now) {
  final aktuell = currentFantasyRound(fixtures, now);
  final dieser = [
    for (final f in fixtures)
      if (f.round == aktuell) f,
  ];
  if (dieser.isEmpty) return aktuell;
  if (!dieser.every((f) => f.status == FixtureStatus.finished)) return aktuell;
  final spaeter = [
    for (final f in fixtures)
      if (f.round > aktuell) f.round,
  ];
  if (spaeter.isEmpty) return aktuell;
  return spaeter.reduce((a, b) => a < b ? a : b);
}

/// Pure Regel für [fantasyCurrentRoundProvider]: bis zur Waiver-Frist.
int currentFantasyRound(List<Fixture> fixtures, DateTime now) {
  if (fixtures.isEmpty) return 1;
  final runden = {for (final f in fixtures) f.round}.toList()..sort();
  for (final r in runden) {
    final frist = waiverFrist(fixtures, r);
    if (frist == null || now.isBefore(frist)) return r;
  }
  return runden.last; // Saison vorbei → letzter Spieltag.
}

/// **Der Spieltag der Spieltagspunkte in der Übersicht** (16.12.2026, auf
/// Ansage: „erst 24 Stunden vor Anpfiff des nächsten Spieltags zurück auf
/// 0"). [currentFantasyRound] springt schon an der Waiver-Frist (Montag
/// 15:00) weiter — die Balken stünden dann bis zum Wochenende auf null.
/// Hier bleibt der vorige Spieltag stehen, bis der nächste in 24 Stunden
/// anfängt.
int spieltagspunkteRunde(List<Fixture> fixtures, DateTime now) {
  final aktuell = currentFantasyRound(fixtures, now);
  final dieser = [
    for (final f in fixtures)
      if (f.round == aktuell) f.kickoff,
  ];
  if (dieser.isEmpty) return aktuell;
  final erster = dieser.reduce((a, b) => a.isBefore(b) ? a : b);
  if (!now.isBefore(erster.subtract(const Duration(hours: 24)))) {
    return aktuell;
  }
  final frueher = [
    for (final f in fixtures)
      if (f.round < aktuell) f.round,
  ];
  if (frueher.isEmpty) return aktuell;
  return frueher.reduce((a, b) => a > b ? a : b);
}

/// Provider zu [spieltagspunkteRunde].
final fantasySpieltagspunkteRundeProvider = FutureProvider<int>((ref) async {
  final fixtures = await ref.watch(fantasySeasonFixturesProvider.future);
  return spieltagspunkteRunde(fixtures, DateTime.now());
});

/// **Ist der Rückblick auf [runde] veröffentlicht?** (19.10.2026, auf
/// Ansage: „erst mit dem Umstellen auf den nächsten Spieltag").
///
/// Der Wechsel ist die Waiver-Frist der Runde — derselbe Zeitpunkt, an dem
/// [currentFantasyRound] weiterspringt und der Server die Push-Meldung
/// schickt (`fantasy_rueckblick_melden`, 0141). Vorher war der Rückblick ab
/// dem letzten Abpfiff sichtbar, also schon Sonntagabend.
bool rueckblickVeroeffentlicht(
  List<Fixture> fixtures,
  int runde,
  DateTime now,
) {
  final frist = waiverFrist(fixtures, runde);
  return frist != null && !now.isBefore(frist);
}

/// **Der Spieltag, den der Rückblick auf der Übersicht zeigt** — der zuletzt
/// veröffentlichte ([rueckblickVeroeffentlicht]), und zwar **bis zum Anstoß
/// des nächsten**. Danach führt die laufende Paarung.
///
/// `null` heißt: nichts zurückzublicken.
int? recapRunde(List<Fixture> fixtures, DateTime now) {
  final runden = {for (final f in fixtures) f.round}.toList()..sort();
  int? veroeffentlicht;
  for (final r in runden) {
    if (rueckblickVeroeffentlicht(fixtures, r, now)) veroeffentlicht = r;
  }
  if (veroeffentlicht == null) return null;
  final naechsterLaeuft = fixtures.any(
    (f) => f.round > veroeffentlicht! && !f.kickoff.toLocal().isAfter(now),
  );
  return naechsterLaeuft ? null : veroeffentlicht;
}

/// Alle Spieltage, deren Rückblick veröffentlicht ist, aufsteigend — für die
/// Auswahl im Tabellen-Reiter. Mit einem Wecker auf die nächste Frist.
final veroeffentlichteRueckblickeProvider = Provider<List<int>>((ref) {
  final fixtures =
      ref.watch(fantasySeasonFixturesProvider).valueOrNull ?? const <Fixture>[];
  final jetzt = DateTime.now();
  final runden = {for (final f in fixtures) f.round}.toList()..sort();
  final fertig = [
    for (final r in runden)
      if (rueckblickVeroeffentlicht(fixtures, r, jetzt)) r,
  ];
  DateTime? naechste;
  for (final r in runden) {
    final frist = waiverFrist(fixtures, r);
    if (frist != null &&
        frist.isAfter(jetzt) &&
        (naechste == null || frist.isBefore(naechste))) {
      naechste = frist;
    }
  }
  if (naechste != null) {
    final t = Timer(
      naechste.difference(jetzt) + const Duration(seconds: 5),
      ref.invalidateSelf,
    );
    ref.onDispose(t.cancel);
  }
  return fertig;
});

/// Der Spieltag des Rückblicks — `null`, solange es keinen gibt.
final fantasyRecapRundeProvider = FutureProvider<int?>((ref) async {
  final fixtures = await ref.watch(fantasySeasonFixturesProvider.future);
  return recapRunde(fixtures, DateTime.now());
});

/// Läuft der Spieltag gerade? „Live" ist das Fenster vom **ersten Anpfiff**
/// bis zum **letzten Abpfiff**: sobald der früheste Anstoß der Runde vorbei
/// ist und noch nicht alle Partien beendet sind (inkl. der Pausen zwischen
/// den Spielen an verschiedenen Tagen). Vor dem ersten Anstoß und nach dem
/// letzten Abpfiff ist die Runde nicht live.
bool roundIsLive(List<Fixture> roundFixtures, DateTime now) {
  if (roundFixtures.isEmpty) return false;
  final firstKick = roundFixtures
      .map((f) => f.kickoff)
      .reduce((a, b) => a.isBefore(b) ? a : b);
  if (now.isBefore(firstKick)) return false;
  final allFinished = roundFixtures.every(
    (f) => f.status == FixtureStatus.finished,
  );
  return !allFinished;
}

/// Takt, in dem die Punkte eines laufenden Spieltags nachgeladen werden.
///
/// Serverseitig holt `sync-stats` im Minutentakt (Migration 0080); häufiger
/// nachzufragen brächte nichts als Last. Etwas darunter zu bleiben sorgt
/// dafür, dass ein neuer Serverstand im Schnitt nach einer halben Minute auf
/// dem Schirm steht.
const _liveStatsTakt = Duration(seconds: 30);

/// Läuft dieser Spieltag gerade? (Erster Anpfiff bis letzter Abpfiff.)
final roundIsLiveProvider = Provider.family<bool, int>((ref, round) {
  final fixtures = ref.watch(fantasySeasonFixturesProvider).valueOrNull;
  if (fixtures == null) return false;
  return roundIsLive(
    fixtures.where((f) => f.round == round).toList(),
    DateTime.now(),
  );
});

/// Ist der Spieltag **abgepfiffen** — also jede Partie beendet?
///
/// Anders als [roundIsLiveProvider]: „nicht live" heißt auch vor dem ersten
/// Anpfiff, „abgepfiffen" nur danach. Der Wochen-Recap hängt daran — er ist
/// eine Bilanz, und eine Bilanz über einen halb gespielten Spieltag ist keine.
final rundeAbgepfiffenProvider = Provider.family<bool, int>((ref, round) {
  ref.watch(fantasySeasonFixturesProvider);
  return ref.watch(abgepfiffeneRundenProvider).contains(round);
});

/// Wie lange nach dem Anpfiff ein Spiel spätestens als abgepfiffen gilt,
/// auch wenn der Spielplan auf dem Gerät noch „läuft" sagt.
const spielDauerSicher = Duration(hours: 3);

/// **Ist dieser Spieltag durch?** Rein, damit es prüfbar ist.
///
/// Durch heißt: jedes Spiel beendet — nach dem Spielplan **oder nach der
/// Uhr** (Anpfiff plus [spielDauerSicher]). Der Spielplan auf dem Gerät wird
/// nur nachgeladen, solange jemand hinsieht; ohne die Uhr galt ein Spieltag
/// auf einem Gerät als beendet und auf dem nächsten nicht, und die Tabellen
/// gingen auseinander (gemeldet 19.10.2026).
bool rundeDurch(List<Fixture> spiele, DateTime jetzt) =>
    spiele.isNotEmpty &&
    spiele.every(
      (f) =>
          f.status == FixtureStatus.finished ||
          jetzt.isAfter(f.kickoff.add(spielDauerSicher)),
    );

/// Alle **abgepfiffenen** Spieltage der Saison, aufsteigend — die Spieltage,
/// für die es einen Recap zum Nachschlagen gibt.
final abgepfiffeneRundenProvider = Provider<List<int>>((ref) {
  final fixtures =
      ref.watch(fantasySeasonFixturesProvider).valueOrNull ?? const <Fixture>[];
  final jetzt = DateTime.now();
  final proRunde = <int, List<Fixture>>{};
  for (final f in fixtures) {
    (proRunde[f.round] ??= []).add(f);
  }
  final fertig = [
    for (final e in proRunde.entries)
      if (rundeDurch(e.value, jetzt)) e.key,
  ]..sort();

  // **Ein Wecker auf den nächsten Zeitpunkt, an dem ein Spieltag nach der
  // Uhr durch ist** — sonst bliebe die Liste bis zum nächsten Laden des
  // Spielplans stehen. Einmalig statt periodisch, dieselbe Bauart wie beim
  // Live-Takt; ohne anstehenden Spieltag gibt es keinen.
  DateTime? naechste;
  for (final e in proRunde.entries) {
    if (fertig.contains(e.key)) continue;
    final ende = e.value
        .map((f) => f.kickoff.add(spielDauerSicher))
        .reduce((a, b) => a.isAfter(b) ? a : b);
    if (ende.isAfter(jetzt) && (naechste == null || ende.isBefore(naechste))) {
      naechste = ende;
    }
  }
  if (naechste != null) {
    final t = Timer(
      naechste.difference(jetzt) + const Duration(seconds: 5),
      ref.invalidateSelf,
    );
    ref.onDispose(t.cancel);
  }
  return fertig;
});

/// **Nur die abgepfiffenen Spieltage, für die es Daten gibt.**
///
/// Der Nenner der Head-to-Head-Bilanz. Sie stand vorher über *allen* Runden
/// mit Statistikzeilen — also auch über der laufenden, und die trägt schon
/// mittags Zwischenstände. Im MatchUp-Bereich stand damit am Samstagnachmittag
/// bereits eine Niederlage, obwohl der Spieltag noch lief und sich das bis
/// Sonntagabend drehen kann. Gemeldet am 05.09.2026.
///
/// **Eine Bilanz ist ein Ergebnis, kein Zwischenstand.** Der laufende Spieltag
/// hat seinen eigenen Ort — die Punkte im MatchUp-Kasten, die live mitzählen
/// und dort auch so heißen.
Set<int> gewerteteRunden(List<int> abgepfiffen, Iterable<int> mitDaten) {
  final fertig = abgepfiffen.toSet();
  return {
    for (final r in mitDaten)
      if (fertig.contains(r)) r,
  };
}

/// Roh-Leistungsdaten aller Poolspieler für einen Spieltag.
///
/// **Lädt nach, solange der Spieltag läuft.** Vorher war das ein einfacher
/// `FutureProvider`: einmal geladen, nie wieder — die Punkte standen also auf
/// dem Stand, den der Schirm beim Öffnen vorfand, und bewegten sich während
/// des Spiels nicht. Für „Live-Punkte" reicht es nicht, dass der Server sie
/// schreibt; der Client muss auch hinsehen.
///
/// Ein einmaliger `Timer` statt `Timer.periodic`: Nach dem Neuladen baut sich
/// der Provider ohnehin neu auf und stellt den nächsten. Läuft nichts, wird
/// kein Timer gestellt — außerhalb der Spielfenster fragt die App also nicht.
final roundStatsProvider =
    FutureProvider.family<Map<String, PlayerMatchStats>, int>((
      ref,
      round,
    ) async {
      final pool = await ref.watch(playerPoolProvider.future);
      final season = ref.watch(fantasySeasonProvider);
      final stats = await ref
          .watch(fantasyStatsSourceProvider)
          .roundStats(pool: pool, season: season, round: round);

      if (ref.watch(roundIsLiveProvider(round))) {
        final timer = Timer(_liveStatsTakt, () {
          // Die Spielpläne mit auffrischen: Ohne sie bliebe der Spieltag nach dem
          // Abpfiff für immer „live", und die App fragte bis zum Neustart weiter.
          ref.invalidate(fantasySeasonFixturesProvider);
          // **Und die Ausfälle.** Wer verletzt vom Platz geht, steht Minuten
          // später in `verletzt_ausgewechselt` — geschrieben von demselben
          // `sync-stats`-Lauf, der auch diese Punkte liefert. Die Klingel im
          // Repository hängt an `player_absences`, und die rührt sich dabei
          // nicht; ohne diese Zeile käme die Verletzung erst beim nächsten
          // App-Start an.
          ref.invalidate(absencesProvider);
          ref.invalidateSelf();
        });
        ref.onDispose(timer.cancel);
      }
      return stats;
    });

/// Alle gespielten Spieltage der Saison (Spieltag → Spieler-ID → Stats);
/// Grundlage der Head-to-Head-Bilanz. Leer ohne serverseitige Stats.
final seasonStatsProvider = FutureProvider<Map<int, Map<String, PlayerMatchStats>>>((
  ref,
) async {
  final season = ref.watch(fantasySeasonProvider);
  // **Die Statistik ist nie älter als der letzte abgepfiffene Spieltag**
  // (19.10.2026, gemeldet: „jedem werden unterschiedliche Tabellen
  // angezeigt"). Sie wurde einmal je Sitzung geladen; sprang danach ein
  // Spieltag auf „abgepfiffen", zählte die Tabelle ihn mit den
  // Zwischenständen vom Laden. Jetzt hängt sie an der Liste der
  // abgepfiffenen Spieltage: Kommt einer dazu, wird neu geladen.
  //
  // Erst auf den Spielplan warten, damit beim Start nicht zweimal geladen
  // wird (einmal mit leerer Liste, einmal mit der echten). **`read`, nicht
  // `watch`:** Der Spielplan lädt während eines Spieltags alle 30 s nach; mit
  // `watch` holte jedes Nachladen die ganze Saison neu. Gehört wird allein auf
  // die Liste der abgepfiffenen Spieltage darunter. Scheitert der Spielplan,
  // lädt die Statistik trotzdem.
  try {
    await ref.read(fantasySeasonFixturesProvider.future);
  } catch (_) {}
  ref.watch(abgepfiffeneRundenProvider.select((l) => l.join(',')));
  return ref.watch(fantasyStatsSourceProvider).seasonStats(season: season);
});

/// Statistik der **Vorsaison** — für den Draft vor dem ersten Spieltag
/// (19.10.2026): Solange die laufende Saison keinen gewerteten Spieltag hat,
/// zeigt der Draft-Raum den Schnitt der letzten Saison. Leer, wenn die
/// Datenbank sie nicht hat (Stand 19.10.2026: nur 2026 gespiegelt).
final vorsaisonStatsProvider =
    FutureProvider<Map<int, Map<String, PlayerMatchStats>>>((ref) {
      final season = ref.watch(fantasySeasonProvider);
      return ref
          .watch(fantasyStatsSourceProvider)
          .seasonStats(season: season - 1);
    });

/// Mein H2H-Tabellenplatz in einer Liga — `null`, solange nichts feststeht:
/// Draft nicht fertig, weniger als zwei Manager, Daten noch nicht geladen
/// oder noch kein Spieltag gewertet.
///
/// Die Rechnung lag früher im `FantasyRankChip`-Widget. Für die Liga-Karte
/// auf dem Homescreen wird sie aber als **Wert** gebraucht (steht ein Platz
/// fest, verdrängt er den Zustandstext) — und ein Widget kann man nicht
/// fragen, ob es etwas gezeichnet hat. Der Chip liest jetzt hier mit, damit
/// es die Wertung nicht zweimal gibt.
final myFantasyRankProvider = Provider.family<({int rank, int total})?, String>(
  (ref, leagueId) {
    final league = ref
        .watch(myFantasyLeaguesProvider)
        .valueOrNull
        ?.where((l) => l.id == leagueId)
        .firstOrNull;
    if (league == null || league.draftStatus != DraftStatus.done) return null;

    final myId = ref.watch(currentUserProvider)?.id;
    final managers = ref.watch(fantasyManagersProvider(leagueId)).valueOrNull;
    final pool = ref.watch(playerPoolProvider).valueOrNull;
    final roster = ref.watch(leagueRosterProvider(leagueId)).valueOrNull;
    final seasonStats = ref.watch(seasonStatsProvider).valueOrNull;
    final lineups = ref.watch(leagueLineupsProvider(leagueId)).valueOrNull;

    if (myId == null ||
        managers == null ||
        managers.length < 2 ||
        pool == null ||
        roster == null ||
        seasonStats == null) {
      return null;
    }

    final playerById = {for (final p in pool) p.id: p};
    final ids = managers.map((m) => m.userId).toList()
      ..sort((a, b) {
        final pa =
            managers.firstWhere((m) => m.userId == a).draftPosition ?? 1 << 30;
        final pb =
            managers.firstWhere((m) => m.userId == b).draftPosition ?? 1 << 30;
        return pa != pb ? pa.compareTo(pb) : a.compareTo(b);
      });

    final totalsByRound = <int, Map<String, double>>{
      for (final entry in seasonStats.entries)
        entry.key: effectiveTotalsForRound(
          stats: entry.value,
          round: entry.key,
          managers: managers,
          roster: roster,
          playerById: playerById,
          lineups: lineups ?? const <FantasyLineup>[],
          scoring: league.scoring,
          rosterConfig: league.roster,
        ),
    };
    final standings = h2hStandings(
      ids,
      totalsByRound,
      remisGrenze: league.remisGrenze ?? 0,
      bilanz: league.remisGrenze == null,
    );
    // Vor dem ersten gewerteten Spieltag stehen alle auf null — das ist kein
    // Tabellenplatz, sondern eine Reihenfolge nach Zufall.
    if (standings.every((r) => r.played == 0)) return null;

    final idx = standings.indexWhere((r) => r.managerId == myId);
    if (idx < 0) return null;
    return (rank: idx + 1, total: managers.length);
  },
);

/// **Wie stark die Wochensummen dieser Liga schwanken** — die Grundlage der
/// Siegchance, oder `null`, solange sich nichts messen lässt.
///
/// Der Block, der die Summen je Spieltag rechnet, steht im Code an vier
/// Stellen (oben, Fantasy-Tabelle, Playoff-Baum, MatchUp-Tab). Für die
/// Streuung kommt er **nicht** ein fünftes Mal dazu: Sie wird hier einmal
/// gemessen, und beide Karten — MatchUp-Tab und Liga-Übersicht — lesen
/// dasselbe Ergebnis. Zwei Karten, die für dasselbe Duell verschiedene
/// Wahrscheinlichkeiten zeigen, wären schlimmer als gar keine.
///
/// **Gemessen wird nur über abgepfiffene Spieltage.** Ein laufender trägt
/// mittags Zwischenstände und ließe die Liga ruhiger aussehen, als sie ist —
/// dieselbe Falle, wegen der die H2H-Bilanz schon auf `gewerteteRunden`
/// filtert.
final fantasyWochenStreuungProvider = Provider.family<double?, String>((
  ref,
  leagueId,
) {
  final league = ref
      .watch(myFantasyLeaguesProvider)
      .valueOrNull
      ?.where((l) => l.id == leagueId)
      .firstOrNull;
  final managers = ref.watch(fantasyManagersProvider(leagueId)).valueOrNull;
  final pool = ref.watch(playerPoolProvider).valueOrNull;
  final roster = ref.watch(leagueRosterProvider(leagueId)).valueOrNull;
  final lineups = ref.watch(leagueLineupsProvider(leagueId)).valueOrNull;
  final seasonStats = ref.watch(seasonStatsProvider).valueOrNull;
  final abgepfiffen = ref.watch(abgepfiffeneRundenProvider);

  if (league == null ||
      managers == null ||
      pool == null ||
      roster == null ||
      seasonStats == null) {
    return null;
  }

  final playerById = {for (final p in pool) p.id: p};
  final fertig = gewerteteRunden(abgepfiffen, seasonStats.keys);
  final totalsByRound = <int, Map<String, double>>{
    for (final entry in seasonStats.entries)
      if (fertig.contains(entry.key))
        entry.key: effectiveTotalsForRound(
          stats: entry.value,
          round: entry.key,
          managers: managers,
          roster: roster,
          playerById: playerById,
          lineups: lineups ?? const <FantasyLineup>[],
          scoring: league.scoring,
          rosterConfig: league.roster,
        ),
  };
  return streuung(totalsByRound);
});

/// **Wächter: Kennt der Spielerpool jeden aufgestellten Spieler?**
/// (19.10.2026)
///
/// Die Tabelle summiert die Elf über den Pool. Fehlt dort ein Spieler — ein
/// Neuzugang aus `sync-squads`, nachdem das Gerät den Pool geladen hat —,
/// fielen seine Punkte auf diesem Gerät stillschweigend weg, und die Tabelle
/// wich von der aller anderen ab. Dieselbe Falle wie beim leeren Feld im
/// Draft-Brett: „nicht gefunden" wurde gerendert wie „nichts".
///
/// Liefert `true`, solange etwas fehlt, und lädt den Pool **einmal je
/// fehlender Menge** nach (sonst liefe ein Spieler, den es auch auf dem
/// Server nicht mehr gibt, in eine Schleife).
final poolVollstaendigProvider = Provider.family<bool, String>((ref, leagueId) {
  final pool = ref.watch(playerPoolProvider).valueOrNull;
  final lineups = ref.watch(leagueLineupsProvider(leagueId)).valueOrNull;
  if (pool == null || lineups == null) return true;
  final bekannt = {for (final p in pool) p.id};
  final fehlend = <String>{
    for (final l in lineups)
      for (final id in l.playerIds)
        if (!bekannt.contains(id)) id,
  };
  if (fehlend.isEmpty) return true;
  final schluessel = (fehlend.toList()..sort()).join(',');
  if (_poolNachgeladenFuer.add(schluessel)) {
    Future.microtask(() => ref.invalidate(playerPoolProvider));
  }
  return false;
});

final _poolNachgeladenFuer = <String>{};

/// **Pick-Folge des Reset-Drafts** (0143): die Manager vom Tabellenletzten
/// zum Ersten — aus derselben Rechnung wie der Tabellen-Reiter
/// (`h2hGrundlage` + `h2hStandings`). `null`, solange etwas lädt.
final resetReihenfolgeProvider = Provider.family<List<FantasyManager>?, String>(
  (ref, leagueId) {
    final league = ref
        .watch(myFantasyLeaguesProvider)
        .valueOrNull
        ?.where((l) => l.id == leagueId)
        .firstOrNull;
    final managers = ref.watch(fantasyManagersProvider(leagueId)).valueOrNull;
    final pool = ref.watch(playerPoolProvider).valueOrNull;
    final roster = ref.watch(leagueRosterProvider(leagueId)).valueOrNull;
    final lineups = ref.watch(leagueLineupsProvider(leagueId)).valueOrNull;
    final stats = ref.watch(seasonStatsProvider).valueOrNull;
    if (league == null ||
        managers == null ||
        pool == null ||
        roster == null ||
        lineups == null ||
        stats == null) {
      return null;
    }
    final g = h2hGrundlage(
      league: league,
      managers: managers,
      roster: roster,
      lineups: lineups,
      playerById: {for (final p in pool) p.id: p},
      seasonStats: stats,
      abgepfiffen: ref.watch(abgepfiffeneRundenProvider),
    );
    final standings = h2hStandings(
      g.ids,
      g.summen,
      remisGrenze: g.remis,
      bilanz: g.bilanz,
    );
    final byId = {for (final m in managers) m.userId: m};
    return [
      for (final id in resetReihenfolge(standings))
        if (byId[id] != null) byId[id]!,
    ];
  },
);

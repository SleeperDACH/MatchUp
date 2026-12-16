import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/chat_message.dart';
import '../../leagues/models/join_request.dart';
import '../../../core/data/stream_dubletten.dart';
import '../models/fantasy_models.dart';
import '../models/ausfall_historie.dart';
import '../models/player_absence.dart';
import '../models/roster_move.dart';
import '../models/trade.dart';
import '../logic/draft_rechte.dart';
import '../logic/fantasy_scoring_rules.dart';
import '../../../core/data/live_mit_rueckfall.dart';

/// Dedupliziert Waiver-Anträge nach `id`. Der Supabase-Realtime-Stream kann
/// denselben Antrag doppelt liefern (Initial-Snapshot + Insert-Event); ohne
/// Dedup erschien er doppelt in der Liste und das zweite Stornieren schlug
/// fehl (Server: „Antrag nicht gefunden oder schon abgearbeitet"). Reihenfolge
/// bleibt erhalten (Map behält Einfüge-Reihenfolge).
List<WaiverClaim> dedupWaiverClaimsById(List<WaiverClaim> claims) {
  final byId = <String, WaiverClaim>{};
  for (final c in claims) {
    byId[c.id] = c;
  }
  return byId.values.toList();
}

/// Fantasy-Liga-Verwaltung gegen Supabase. RLS sorgt dafür, dass nur
/// die eigenen Ligen sichtbar sind.
class FantasyLeagueRepository {
  FantasyLeagueRepository(this._client);

  final SupabaseClient _client;

  Future<List<FantasyLeague>> myLeagues() async {
    final rows = await _client
        .from('fantasy_leagues')
        .select()
        .order('created_at', ascending: false);
    return rows.map(FantasyLeague.fromJson).toList();
  }

  /// Dieselbe Liste **live**.
  ///
  /// Die Ligaliste war ein `FutureProvider`: einmal geladen, nie wieder. Ein
  /// gestarteter Draft, ein neuer Beitritt, eine neue Liga — nichts davon kam
  /// an, bis jemand die App komplett schloss und neu öffnete. Genau das war
  /// als „Performance-Problem" gemeldet.
  ///
  /// Die Auswahl übernimmt weiter die RLS (`is_fantasy_member(id) or
  /// created_by = auth.uid()`), für den Stream genauso wie für die Abfrage —
  /// die Liste bleibt also dieselbe, sie steht jetzt nur nicht mehr still.
  /// **Und sie hängt nicht an der Realtime-Verbindung.** `.stream()` holt den
  /// ersten Schnappschuss und abonniert in einem Zug; scheitert das
  /// Abonnement (`RealtimeSubscribeException`, Status `timedOut` — gemeldet
  /// am 05.09.2026), wirft der ganze Strom, und die Liste kommt gar nicht.
  /// Dabei liefert [myLeagues] sie über eine gewöhnliche Abfrage jederzeit:
  /// Der Fehler betrifft das Zuhören, nicht das Lesen. [liveMitRueckfall]
  /// trennt beides und verbindet sich mit wachsendem Abstand neu.
  Stream<List<FantasyLeague>> myLeaguesStream() => liveMitRueckfall(
    abfrage: myLeagues,
    strom: () => _client
        .from('fantasy_leagues')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map(
          (rows) =>
              ohneDubletten(rows, ['id']).map(FantasyLeague.fromJson).toList(),
        ),
  );

  Future<FantasyLeague> createLeague({
    required String name,
    required FantasyMode mode,
    required int season,
    required DraftPickTime pickTime,
    FantasyScoringRules scoring = FantasyScoringRules.standard,
    RosterConfig roster = RosterConfig.standard,
    int? maxTeams,
    String draftOrderMode = 'auto',
    int? pauseStart,
    int? pauseEnd,
    int? playoffTeams,
    int? playoffWeeks,
    int? tradeDeadlineOffset,
    String visibility = 'private',
    String joinPolicy = 'open',
    bool tipEnabled = false,
    double? remisGrenze = FantasyLeague.remisGrenzeStandard,
    bool resetAktiv = false,
  }) async {
    final userId = _client.auth.currentUser!.id;
    final row = await _client
        .from('fantasy_leagues')
        .insert({
          'name': name.trim(),
          'mode': mode.name,
          'season': season,
          'draft_pick_seconds': pickTime.seconds,
          'scoring': scoring.toJson(),
          'roster': roster.toJson(),
          'created_by': userId,
          'max_teams': maxTeams,
          'draft_order_mode': draftOrderMode,
          'draft_pause_start': pauseStart,
          'draft_pause_end': pauseEnd,
          'playoff_teams': playoffTeams,
          'playoff_weeks': playoffWeeks,
          'trade_deadline_offset': tradeDeadlineOffset,
          'visibility': visibility,
          'join_policy': joinPolicy,
          'tip_enabled': tipEnabled,
          'remis_grenze': remisGrenze,
          // Nur mitschicken, wenn an: Eine ältere Datenbank ohne die Spalte
          // (vor 0143) nähme sonst gar keine Liga mehr an.
          if (resetAktiv) 'reset_aktiv': true,
        })
        .select()
        .single();
    return FantasyLeague.fromJson(row);
  }

  /// Unentschieden bei knappem Ausgang setzen (`null` = aus). Nur der
  /// Ersteller (RLS). Ein Trigger meldet die Änderung im Liga-Chat — sie
  /// wertet alle Spieltage der Saison neu.
  ///
  /// `select` hängt dran, weil ein `update`, das wegen der RLS keine Zeile
  /// trifft, für PostgREST kein Fehler ist — die Oberfläche meldete sonst
  /// „Gespeichert".
  Future<void> updateRemisGrenze(String leagueId, double? grenze) async {
    final rows = await _client
        .from('fantasy_leagues')
        .update({'remis_grenze': grenze})
        .eq('id', leagueId)
        .select('id');
    if (rows.isEmpty) {
      throw Exception(
        'Nicht gespeichert — nur der Ersteller darf die '
        'Unentschieden-Regel ändern.',
      );
    }
  }

  /// **Reset zur Winterpause** ein/aus (0143). Nur der Ersteller (RLS), und
  /// nur bis zum 24.12. — danach lehnt ein Trigger ab.
  Future<void> updateResetAktiv(String leagueId, bool an) async {
    final rows = await _client
        .from('fantasy_leagues')
        .update({'reset_aktiv': an})
        .eq('id', leagueId)
        .select('id');
    if (rows.isEmpty) {
      throw Exception(
        'Nicht gespeichert — nur der Ersteller darf den Reset '
        'ändern.',
      );
    }
  }

  /// Schaltet das ligainterne Tippspiel für die Liga ein/aus (nur Ersteller,
  /// RLS). Steuert die Anzeige der Tippspiel-Option auf der Übersicht.
  Future<void> setTipEnabled(String leagueId, bool enabled) => _client
      .from('fantasy_leagues')
      .update({'tip_enabled': enabled})
      .eq('id', leagueId);

  /// Löscht eine Fantasy-Liga endgültig (nur Ersteller, per RLS). Abhängige
  /// Daten (Mitglieder, Kader, Lineups, Waiver, Draft) gehen per Cascade mit.
  Future<void> deleteLeague(String leagueId) =>
      _client.from('fantasy_leagues').delete().eq('id', leagueId);

  /// Setzt das Liga-Logo (Bild-URL oder Emoji+Farbe; alles `null` = entfernen).
  /// Nur der Ersteller darf ändern (RLS).
  Future<void> setLogo(
    String leagueId, {
    String? url,
    String? emoji,
    String? color,
  }) => _client
      .from('fantasy_leagues')
      .update({'logo_url': url, 'logo_emoji': emoji, 'logo_color': color})
      .eq('id', leagueId);

  /// Ein Teilnehmer (nicht der Ersteller) verlässt die Liga; seine
  /// ligagebundenen Daten werden serverseitig entfernt.
  Future<void> leaveLeague(String leagueId) =>
      _client.rpc('leave_fantasy_league', params: {'p_league_id': leagueId});

  // --- Trades ---------------------------------------------------------

  /// Trade-Angebote der Liga in Echtzeit (RLS: nur eigene Beteiligung).
  Stream<List<TradeOffer>> tradesStream(String leagueId) => _client
      .from('fantasy_trades')
      .stream(primaryKey: ['id'])
      .eq('league_id', leagueId)
      .order('created_at')
      .map(
        (rows) => ohneDubletten(rows, ['id']).map(TradeOffer.fromJson).toList(),
      );

  /// Alle Positionen der eigenen Trades in Echtzeit (RLS-gefiltert), im
  /// Client per `trade_id` gruppiert.
  Stream<List<TradeItem>> tradeItemsStream() => _client
      .from('fantasy_trade_items')
      .stream(primaryKey: ['trade_id', 'player_id'])
      .map(
        (rows) => ohneDubletten(rows, [
          'trade_id',
          'player_id',
        ]).map(TradeItem.fromJson).toList(),
      );

  /// Gehandelte Picks für den Reset-Draft (0145) in Echtzeit. Fehlt ein
  /// Pick, gehört er seinem ursprünglichen Team (`besitzerVon`).
  Stream<List<DraftRecht>> draftRechteStream(String leagueId) => _client
      .from('fantasy_draft_rechte')
      .stream(primaryKey: ['league_id', 'runde', 'ursprung'])
      .eq('league_id', leagueId)
      .map(
        (rows) => ohneDubletten(rows, [
          'league_id',
          'runde',
          'ursprung',
        ]).map(DraftRecht.fromJson).toList(),
      );

  /// Picks in den eigenen Trades in Echtzeit (RLS-gefiltert).
  Stream<List<TradePick>> tradePicksStream() => _client
      .from('fantasy_trade_picks')
      .stream(primaryKey: ['trade_id', 'runde', 'ursprung'])
      .map(
        (rows) => ohneDubletten(rows, [
          'trade_id',
          'runde',
          'ursprung',
        ]).map(TradePick.fromJson).toList(),
      );

  /// Erstellt ein Angebot und gibt dessen ID zurück (für die Chat-Verknüpfung).
  Future<String> proposeTrade(
    String leagueId,
    String toManager, {
    required List<String> offerPlayers,
    required List<String> requestPlayers,
    List<PickKey> offerPicks = const [],
    List<PickKey> requestPicks = const [],
    String? message,
    String? counterOf,
  }) async {
    List<Map<String, Object>> alsJson(List<PickKey> picks) => [
      for (final p in picks) {'runde': p.runde, 'ursprung': p.ursprung},
    ];
    final id = await _client.rpc(
      'fantasy_propose_trade',
      params: {
        'p_league_id': leagueId,
        'p_to_manager': toManager,
        'p_offer_players': offerPlayers,
        'p_request_players': requestPlayers,
        'p_message': message,
        'p_counter_of': counterOf,
        // Nur mitschicken, wenn es Picks gibt — so funktioniert das Angebot
        // auch gegen eine Datenbank ohne 0145.
        if (offerPicks.isNotEmpty) 'p_offer_picks': alsJson(offerPicks),
        if (requestPicks.isNotEmpty) 'p_request_picks': alsJson(requestPicks),
      },
    );
    return id as String;
  }

  /// Einzelnes Angebot samt Positionen (für die Chat-Karte).
  Future<({TradeOffer trade, List<TradeItem> items, List<TradePick> picks})?>
  tradeById(String tradeId) async {
    final row = await _client
        .from('fantasy_trades')
        .select(
          '*, fantasy_trade_items(giver, player_id), '
          'fantasy_trade_picks(giver, runde, ursprung)',
        )
        .eq('id', tradeId)
        .maybeSingle();
    if (row == null) return null;
    final items = [
      for (final m in (row['fantasy_trade_items'] as List? ?? const []))
        TradeItem(
          tradeId: tradeId,
          giver: m['giver'] as String,
          playerId: m['player_id'] as String,
        ),
    ];
    final picks = [
      for (final m in (row['fantasy_trade_picks'] as List? ?? const []))
        TradePick.fromJson({
          ...(m as Map<String, dynamic>),
          'trade_id': tradeId,
        }),
    ];
    return (trade: TradeOffer.fromJson(row), items: items, picks: picks);
  }

  Future<void> respondTrade(String tradeId, bool accept) => _client.rpc(
    'fantasy_respond_trade',
    params: {'p_trade_id': tradeId, 'p_accept': accept},
  );

  Future<void> cancelTrade(String tradeId) =>
      _client.rpc('fantasy_cancel_trade', params: {'p_trade_id': tradeId});

  /// Ändert die Pickzeit nachträglich — nur vor dem Draft (Status `setup`).
  /// RLS erlaubt das Update nur dem Ersteller.
  Future<void> updatePickTime(String leagueId, DraftPickTime pickTime) =>
      _client
          .from('fantasy_leagues')
          .update({'draft_pick_seconds': pickTime.seconds})
          .eq('id', leagueId)
          // Vor dem ersten Draft und vor dem Reset-Draft (0143).
          .inFilter('draft_status', ['setup', 'reset']);

  /// Draft-Einstellungen (Pickzeit, Runden über die roster-JSONB,
  /// Slow-Draft-Pause) — nur vor dem Draft (`.eq('draft_status','setup')`
  /// erzwingt das serverseitig; RLS erlaubt es nur dem Ersteller).
  Future<void> updateDraftSettings(
    String leagueId, {
    required DraftPickTime pickTime,
    required RosterConfig roster,
    required int? pauseStart,
    required int? pauseEnd,
    required String orderMode,
  }) => _client
      .from('fantasy_leagues')
      .update({
        'draft_pick_seconds': pickTime.seconds,
        'roster': roster.toJson(),
        'draft_pause_start': pauseStart,
        'draft_pause_end': pauseEnd,
        'draft_order_mode': orderMode,
      })
      .eq('id', leagueId)
      // Vor dem ersten Draft und vor dem Reset-Draft (0143).
      .inFilter('draft_status', ['setup', 'reset']);

  /// Nur die Kader-Konfiguration schreiben — **ohne** den Setup-Filter.
  ///
  /// [updateDraftSettings] filtert auf `draft_status = 'setup'`, weil sich
  /// Rundenzahl und Pickzeit nach dem Start nicht mehr ändern dürfen. Für die
  /// Kader-Limits gilt das Gegenteil: Sie regeln auch Free Agency, Waiver und
  /// Trades, also die ganze Saison über.
  ///
  /// `select()` am Ende ist Absicht. PostgREST meldet ein `update`, das **null
  /// Zeilen** trifft, nicht als Fehler — die Oberfläche hätte „Gespeichert"
  /// gesagt, während nichts geschah. Genau diese stille Variante hatte die
  /// Teilnehmerzahl schon einmal (siehe CLAUDE.md). Kommt nichts zurück, war
  /// es die RLS: Nur der Ersteller darf seine Liga verwalten.
  Future<void> updateRosterLimits(String leagueId, RosterConfig roster) async {
    final rows = await _client
        .from('fantasy_leagues')
        .update({'roster': roster.toJson()})
        .eq('id', leagueId)
        .select('id');
    if (rows.isEmpty) {
      throw Exception(
        'Nicht gespeichert — nur der Ersteller darf die '
        'Kader-Limits ändern.',
      );
    }
  }

  /// Manuelle Draft-Reihenfolge setzen (Ersteller, nur im Setup). Die
  /// Positionen ergeben sich aus der Reihenfolge von [orderedUserIds].
  Future<void> setDraftOrder(String leagueId, List<String> orderedUserIds) =>
      _client.rpc(
        'set_fantasy_draft_order',
        params: {'p_league_id': leagueId, 'p_user_ids': orderedUserIds},
      );

  /// Liga umbenennen (nur der Ersteller, per RLS erzwungen). 3–64 Zeichen.
  Future<void> renameLeague(String leagueId, String name) => _client
      .from('fantasy_leagues')
      .update({'name': name.trim()})
      .eq('id', leagueId);

  /// Liga-Einstellungen (Teilnehmer-Limit) — ebenfalls nur vor dem Draft.
  /// Teilnehmerzahl setzen (nur Ersteller — das erzwingt die RLS-Policy
  /// „Ersteller verwaltet seine Fantasy-Liga").
  ///
  /// Hier stand zusätzlich `.eq('draft_status', 'setup')`. Als Sicherung war
  /// das untauglich: Ein `update`, das keine Zeile trifft, ist in PostgREST
  /// kein Fehler — der Aufrufer bekam „Gespeichert" gemeldet und nichts war
  /// gespeichert. Wann die Zahl änderbar ist, entscheidet die Oberfläche
  /// sichtbar (`_editable`); was erlaubt ist, entscheidet die RLS. Eine
  /// stille dritte Meinung dazwischen hat niemandem geholfen.
  Future<void> updateLeagueSettings(
    String leagueId, {
    required int? maxTeams,
  }) => _client
      .from('fantasy_leagues')
      .update({'max_teams': maxTeams})
      .eq('id', leagueId);

  /// Sichtbarkeit / Beitrittsmodus setzen (nur Ersteller, RLS). `private`
  /// ignoriert `joinPolicy`; wird der Konsistenz halber auf `open` gesetzt.
  Future<void> updateVisibility(
    String leagueId, {
    required String visibility,
    required String joinPolicy,
  }) => _client
      .from('fantasy_leagues')
      .update({
        'visibility': visibility,
        'join_policy': visibility == 'public' ? joinPolicy : 'open',
      })
      .eq('id', leagueId);

  /// Einzelne Liga laden (für Mitglieder per RLS lesbar).
  Future<FantasyLeague> fetchLeague(String leagueId) async {
    final row = await _client
        .from('fantasy_leagues')
        .select()
        .eq('id', leagueId)
        .single();
    return FantasyLeague.fromJson(row);
  }

  /// Freier Beitritt zu einer öffentlichen Liga (join_policy `open`).
  Future<FantasyLeague> joinPublic(String leagueId) async {
    final id = await _client.rpc<String>(
      'join_public_fantasy_league',
      params: {'p_id': leagueId},
    );
    final row = await _client
        .from('fantasy_leagues')
        .select()
        .eq('id', id)
        .single();
    return FantasyLeague.fromJson(row);
  }

  /// Beitrittsanfrage an eine öffentliche Liga (join_policy `invite`).
  Future<void> requestJoin(String leagueId) => _client.rpc<void>(
    'request_join_fantasy_league',
    params: {'p_id': leagueId},
  );

  /// Offene Beitrittsanfragen einer Liga (nur für den Admin sichtbar, live).
  Stream<List<JoinRequest>> pendingRequests(String leagueId) => _client
      .from('fantasy_join_requests')
      .stream(primaryKey: ['league_id', 'user_id'])
      .eq('league_id', leagueId)
      .map(
        (rows) => ohneDubletten(rows, [
          'league_id',
          'user_id',
        ]).map(JoinRequest.fromJson).toList(),
      );

  /// Anfrage annehmen (`accept: true`) oder ablehnen — nur Admin.
  Future<void> respondRequest(
    String leagueId,
    String userId, {
    required bool accept,
  }) => _client.rpc<void>(
    'respond_fantasy_join_request',
    params: {'p_league': leagueId, 'p_user': userId, 'p_accept': accept},
  );

  /// Playoff-Einstellungen (Teams, Wochen je Runde, Trade-Deadline-Offset) —
  /// nur vor dem Draft.
  Future<void> updatePlayoffSettings(
    String leagueId, {
    required int teams,
    required int weeks,
    required int tradeDeadlineOffset,
  }) => _client
      .from('fantasy_leagues')
      .update({
        'playoff_teams': teams,
        'playoff_weeks': weeks,
        'trade_deadline_offset': tradeDeadlineOffset,
      })
      .eq('id', leagueId)
      // Vor dem ersten Draft und vor dem Reset-Draft (0143).
      .inFilter('draft_status', ['setup', 'reset']);

  Future<FantasyLeague> joinLeague(String inviteCode) async {
    final leagueId = await _client.rpc<String>(
      'join_fantasy_league',
      params: {'p_invite_code': inviteCode.trim()},
    );
    final row = await _client
        .from('fantasy_leagues')
        .select()
        .eq('id', leagueId)
        .single();
    return FantasyLeague.fromJson(row);
  }

  Future<List<FantasyManager>> managers(String leagueId) async {
    final rows = await _client
        .from('fantasy_league_members')
        .select(
          'user_id, team_name, draft_position, reset_position, waiver_priority, vacant, pending, auto_pick, profiles(username, avatar_url, avatar_emoji, avatar_color)',
        )
        .eq('league_id', leagueId)
        .eq('vacant', false)
        .eq('pending', false)
        .order('joined_at');
    return rows.map(FantasyManager.fromJson).toList();
  }

  /// Klingel für Änderungen an der Mitgliederliste einer Liga.
  ///
  /// [managers] braucht den eingebetteten Join auf `profiles` (Name, Avatar),
  /// und ein Supabase-`.stream()` kann keine Joins. Deshalb meldet dieser
  /// Stream nur, **dass** sich etwas geändert hat; die vollständige Abfrage
  /// wird darauf neu geholt. Die erste Ausgabe kommt sofort (Snapshot), das
  /// Erstladen läuft also über denselben Weg.
  Stream<List<Map<String, dynamic>>> memberChanges(String leagueId) => _client
      .from('fantasy_league_members')
      .stream(primaryKey: ['league_id', 'user_id'])
      .eq('league_id', leagueId);

  /// Verwaiste Teams (verlassen/gekickt) — der Admin kann sie neu zuweisen.
  Future<List<FantasyManager>> vacantTeams(String leagueId) async {
    final rows = await _client
        .from('fantasy_league_members')
        .select(
          'user_id, team_name, draft_position, reset_position, waiver_priority, vacant, pending, profiles(username, avatar_url, avatar_emoji, avatar_color)',
        )
        .eq('league_id', leagueId)
        .eq('vacant', true)
        .order('joined_at');
    return rows.map(FantasyManager.fromJson).toList();
  }

  /// Nach Draft-Start beigetretene Mitglieder ohne Team; warten auf eine
  /// Zuweisung durch den Admin (sofern ein Team frei ist).
  Future<List<FantasyManager>> pendingMembers(String leagueId) async {
    final rows = await _client
        .from('fantasy_league_members')
        .select(
          'user_id, team_name, draft_position, reset_position, waiver_priority, vacant, pending, profiles(username, avatar_url, avatar_emoji, avatar_color)',
        )
        .eq('league_id', leagueId)
        .eq('pending', true)
        .order('joined_at');
    return rows.map(FantasyManager.fromJson).toList();
  }

  /// Setzt den eigenen ligaspezifischen Teamnamen (leer = löschen). Nur der
  /// eigene Eintrag wird geändert (RPC, security definer).
  Future<void> setTeamName(String leagueId, String name) => _client.rpc(
    'fantasy_set_team_name',
    params: {'p_league_id': leagueId, 'p_name': name},
  );

  Future<void> kickMember(String leagueId, String userId) => _client.rpc(
    'fantasy_kick_member',
    params: {'p_league_id': leagueId, 'p_user': userId},
  );

  /// Übergibt die Adminrechte an ein aktives Mitglied (nur der Admin).
  Future<void> transferOwnership(String leagueId, String newOwnerId) =>
      _client.rpc(
        'fantasy_transfer_ownership',
        params: {'p_league_id': leagueId, 'p_new_owner': newOwnerId},
      );

  /// Übergibt die Adminrechte an ein Mitglied und verlässt danach die Liga
  /// (atomar, nur der Admin).
  Future<void> transferAndLeaveLeague(String leagueId, String newOwnerId) =>
      _client.rpc(
        'fantasy_transfer_and_leave',
        params: {'p_league_id': leagueId, 'p_new_owner': newOwnerId},
      );

  Future<void> assignTeam(String leagueId, String vacantUser, String newUser) =>
      _client.rpc(
        'fantasy_assign_team',
        params: {
          'p_league_id': leagueId,
          'p_vacant_user': vacantUser,
          'p_new_user': newUser,
        },
      );

  Future<void> adminDrop(String leagueId, String target, String playerId) =>
      _client.rpc(
        'fantasy_admin_drop',
        params: {
          'p_league_id': leagueId,
          'p_target': target,
          'p_player_id': playerId,
        },
      );

  Future<void> adminAdd(String leagueId, String target, String playerId) =>
      _client.rpc(
        'fantasy_admin_add',
        params: {
          'p_league_id': leagueId,
          'p_target': target,
          'p_player_id': playerId,
        },
      );

  /// Nutzer per Benutzername suchen (für die Team-Zuweisung durch den Admin).
  Future<List<({String id, String username})>> searchProfiles(
    String query,
  ) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final me = _client.auth.currentUser?.id;
    var builder = _client
        .from('profiles')
        .select('id, username')
        .ilike('username', '%$q%');
    if (me != null) builder = builder.neq('id', me);
    final rows = await builder.order('username').limit(20);
    return [
      for (final r in rows)
        (id: r['id'] as String, username: r['username'] as String),
    ];
  }

  /// Aktuelle Kader der Liga in Echtzeit (Draft + Free Agency).
  ///
  /// **Hängt nicht an der Verbindung** — siehe [liveMitRueckfall]. Ein
  /// abgerissener Kanal ließ den Kader sonst auf dem Stand des App-Starts
  /// stehen, und ein Tausch schien nicht gespeichert.
  Stream<List<RosterEntry>> rosterStream(String leagueId) => liveMitRueckfall(
    abfrage: () => roster(leagueId),
    strom: () => _client
        .from('fantasy_rosters')
        .stream(primaryKey: ['league_id', 'player_id'])
        .eq('league_id', leagueId)
        .map(
          (rows) => ohneDubletten(rows, [
            'league_id',
            'player_id',
          ]).map(RosterEntry.fromJson).toList(),
        ),
  );

  /// Derselbe Kader als gewöhnliche Abfrage.
  Future<List<RosterEntry>> roster(String leagueId) async {
    final rows = await _client
        .from('fantasy_rosters')
        .select()
        .eq('league_id', leagueId);
    return rows.map(RosterEntry.fromJson).toList();
  }

  /// Live-Stream des ligainternen Chats (älteste zuerst, neue unten).
  ///
  /// **Der Verlauf hängt nicht an der Verbindung** — siehe
  /// [liveMitRueckfall]. Ein Kanalfehler ließ den Chat sonst leer stehen.
  Stream<List<ChatMessage>> messageStream(String leagueId) => liveMitRueckfall(
    abfrage: () => messages(leagueId),
    strom: () => _client
        .from('fantasy_league_messages')
        .stream(primaryKey: ['id'])
        .eq('league_id', leagueId)
        .order('created_at', ascending: true)
        .map(
          (rows) =>
              ohneDubletten(rows, ['id']).map(ChatMessage.fromJson).toList(),
        ),
  );

  /// Dieselben Nachrichten als gewöhnliche Abfrage.
  Future<List<ChatMessage>> messages(String leagueId) async {
    final rows = await _client
        .from('fantasy_league_messages')
        .select()
        .eq('league_id', leagueId)
        .order('created_at', ascending: true);
    return rows.map(ChatMessage.fromJson).toList();
  }

  Future<void> sendMessage(
    String leagueId,
    String body, {
    String? replyTo,
  }) async {
    final userId = _client.auth.currentUser!.id;
    await _client.from('fantasy_league_messages').insert({
      'league_id': leagueId,
      'user_id': userId,
      'body': body.trim(),
      'reply_to': ?replyTo,
    });
  }

  Future<void> dropPlayer(String leagueId, String playerId) => _client.rpc(
    'fantasy_drop_player',
    params: {'p_league_id': leagueId, 'p_player_id': playerId},
  );

  Future<void> addFreeAgent(
    String leagueId,
    String addPlayerId, {
    String? dropPlayerId,
  }) => _client.rpc(
    'fantasy_add_free_agent',
    params: {
      'p_league_id': leagueId,
      'p_add_player_id': addPlayerId,
      'p_drop_player_id': dropPlayerId,
    },
  );

  // ----------------------------------------------------------------
  // Waiver-Wire
  // ----------------------------------------------------------------

  /// **Ausfälle** (verletzt oder gesperrt) je Spieler.
  ///
  /// Gelesen über `player_absences_v`, und **`ueberholt` fällt heraus**: Die
  /// Quelle führt Spieler teils jahrelang als ausgefallen, obwohl sie längst
  /// wieder spielen — gemessen waren es acht von 85. Ein „verletzt" an einem
  /// Spieler, der gerade neunzig Minuten gemacht hat, sähe aus wie eine
  /// Auskunft.
  ///
  /// **Die Klingel hängt an der Tabelle, die Auskunft an der Sicht.** Vorher
  /// lief `.stream()` direkt auf `player_absences_v` — und eine Sicht steht
  /// in keiner Realtime-Publication, das geht in Postgres gar nicht. Der erste
  /// Schnappschuss kam damit an, **jede spätere Änderung nicht**: Die Ausfälle
  /// standen auf dem Stand des App-Starts, während der Server stündlich neue
  /// holte. Jetzt meldet die Basistabelle nur, *dass* sich etwas geändert hat,
  /// und die vollständige Abfrage kommt hinterher — dieselbe Bauart wie bei
  /// den Ligamitgliedern, die eine Sicht mit Join brauchen.
  Stream<Map<String, PlayerAbsence>> absencesStream() => _client
      .from('player_absences')
      .stream(primaryKey: ['id'])
      .asyncMap(
        (_) async => (await _client.from('player_absences_v').select())
            .cast<Map<String, dynamic>>(),
      )
      .map((rows) {
        final out = <String, PlayerAbsence>{};
        for (final r in ohneDubletten(rows, const ['id'])) {
          if (r['ueberholt'] == true) continue;
          final a = PlayerAbsence.fromJson(r);
          final da = out[a.playerId];
          if (da == null || a.schlaegt(da)) out[a.playerId] = a;
        }
        return out;
      });

  /// **Ausfall-Historie eines Spielers** (0173): alle je gesehenen Ausfälle
  /// samt Beleg, warum sie vorbei sind, und die Spiele, in deren offiziellem
  /// Kader er fehlte.
  Future<AusfallHistorie> ausfallHistorie(String playerId) async {
    final eintraege = await _client
        .from('player_absence_history_v')
        .select()
        .eq('player_id', playerId);
    final fehlspiele = await _client
        .from('player_fehlspiele_v')
        .select('round, kickoff')
        .eq('player_id', playerId);
    return AusfallHistorie.aus(
      eintraege: [
        for (final r in eintraege.cast<Map<String, dynamic>>())
          AusfallEintrag.fromJson(r),
      ],
      fehlspiele: [
        for (final r in fehlspiele.cast<Map<String, dynamic>>())
          Fehlspiel.fromJson(r),
      ],
      jetzt: DateTime.now(),
    );
  }

  /// **Kaderbewegungen der Liga** in Echtzeit, jüngste zuerst.
  ///
  /// Quelle ist `fantasy_roster_moves` (0096) — ein Protokoll, das ein Trigger
  /// füllt. Ohne das gäbe es keine Abgänge: Eine gelöschte Kaderzeile
  /// hinterlässt nichts.
  Stream<List<RosterMove>> rosterMovesStream(String leagueId) => _client
      .from('fantasy_roster_moves')
      .stream(primaryKey: ['id'])
      .eq('league_id', leagueId)
      .order('passiert_am', ascending: false)
      .limit(300)
      .map(
        (rows) => [
          for (final r in ohneDubletten(rows, const ['id']))
            RosterMove.fromJson(r),
        ],
      );

  /// Spieler-IDs, die aktuell auf dem Waiver-Wire liegen (claim-only).
  Stream<Set<String>> waiverPlayersStream(String leagueId) => _client
      .from('fantasy_waiver_players')
      .stream(primaryKey: ['league_id', 'player_id'])
      .eq('league_id', leagueId)
      .map(
        (rows) => {
          for (final r in rows)
            if (DateTime.parse(
              r['clears_at'] as String,
            ).isAfter(DateTime.now()))
              r['player_id'] as String,
        },
      );

  /// Eigene Waiver-Anträge der Liga in Echtzeit (RLS: nur die eigenen).
  /// Nach `id` dedupliziert — der Realtime-Stream kann denselben Antrag sonst
  /// doppelt liefern (Initial-Snapshot + Insert-Event), was zu doppelten
  /// Kacheln und einem Fehler beim zweiten Stornieren führte.
  Stream<List<WaiverClaim>> myWaiverClaimsStream(String leagueId) => _client
      .from('fantasy_waiver_claims')
      .stream(primaryKey: ['id'])
      .eq('league_id', leagueId)
      .order('created_at')
      .map(
        (rows) =>
            dedupWaiverClaimsById(rows.map(WaiverClaim.fromJson).toList()),
      );

  /// Nächste Runde + Waiver-Deadline (2 Tage vor Anstoß). Beide null, wenn
  /// kein Spieltag mehr ansteht.
  Future<({int? round, DateTime? deadline})> waiverWindow(int season) async {
    final res = await _client.rpc(
      'fantasy_next_waiver_window',
      params: {'p_season': season},
    );
    // PostgREST liefert je nach Version ein Objekt oder ein 1-Element-Array.
    final row = res is List
        ? (res.isEmpty ? null : res.first as Map<String, dynamic>)
        : res as Map<String, dynamic>?;
    if (row == null) return (round: null, deadline: null);
    final deadline = row['deadline'];
    return (
      round: row['round'] as int?,
      deadline: deadline == null ? null : DateTime.parse(deadline as String),
    );
  }

  Future<void> submitWaiverClaim(
    String leagueId,
    String addPlayerId, {
    String? dropPlayerId,
    int rank = 1,
  }) => _client.rpc(
    'fantasy_submit_waiver_claim',
    params: {
      'p_league_id': leagueId,
      'p_add_player_id': addPlayerId,
      'p_drop_player_id': dropPlayerId,
      'p_rank': rank,
    },
  );

  Future<void> cancelWaiverClaim(String claimId) => _client.rpc(
    'fantasy_cancel_waiver_claim',
    params: {'p_claim_id': claimId},
  );

  // ----------------------------------------------------------------
  // Manuelle Aufstellung
  // ----------------------------------------------------------------

  /// Alle Aufstellungen der Liga in Echtzeit (für „Mein Team" & Tabelle);
  /// nach Spieltag wird im Client gefiltert.
  ///
  /// **Hängt nicht an der Verbindung** — siehe [liveMitRueckfall]. Gemeldet:
  /// „Unten steht ‚gespeichert', aber im MatchUp-Tab sehe ich die alte
  /// Mannschaft — nicht bei allen, nur bei manchen." Der Server hatte jede
  /// Änderung, nur kam sie auf dem Gerät nie an: Riss die Realtime-Verbindung
  /// ab, stand die Liste für den Rest der Sitzung auf dem Stand des Starts,
  /// und der Aufstellungs-Schirm baute sich beim Wiederöffnen daraus neu auf.
  Stream<List<FantasyLineup>> lineupsStream(String leagueId) =>
      liveMitRueckfall(
        abfrage: () => lineups(leagueId),
        strom: () => _client
            .from('fantasy_lineups')
            .stream(primaryKey: ['league_id', 'manager_id', 'season', 'round'])
            .eq('league_id', leagueId)
            .map(
              (rows) => ohneDubletten(rows, [
                'league_id',
                'manager_id',
                'season',
                'round',
              ]).map(FantasyLineup.fromJson).toList(),
            ),
      );

  /// Dieselben Aufstellungen als gewöhnliche Abfrage.
  Future<List<FantasyLineup>> lineups(String leagueId) async {
    final rows = await _client
        .from('fantasy_lineups')
        .select()
        .eq('league_id', leagueId);
    return rows.map(FantasyLineup.fromJson).toList();
  }

  /// Aufstellungs-Deadline (erster Anstoß des Spieltags); null, wenn der
  /// Spieltag (noch) nicht in den gespiegelten Fixtures liegt.
  Future<DateTime?> roundDeadline(int season, int round) async {
    final ts = await _client.rpc<String?>(
      'fantasy_round_deadline',
      params: {'p_season': season, 'p_round': round},
    );
    return ts == null ? null : DateTime.parse(ts);
  }

  Future<void> setLineup(String leagueId, int round, List<String> playerIds) =>
      _client.rpc(
        'fantasy_set_lineup',
        params: {
          'p_league_id': leagueId,
          'p_round': round,
          'p_player_ids': playerIds,
        },
      );
}

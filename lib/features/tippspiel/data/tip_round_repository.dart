import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/odds/frozen_odds.dart';
import '../../../core/models/models.dart';
import '../../leagues/models/join_request.dart';
import '../models/chat_message.dart';
import '../models/tip.dart';
import '../models/tip_round.dart';
import '../../../core/data/live_mit_rueckfall.dart';

/// Tipprunden-Verwaltung gegen Supabase. RLS sorgt dafür, dass nur die
/// eigenen Runden sichtbar sind.
class TipRoundRepository {
  TipRoundRepository(this._client);

  final SupabaseClient _client;

  /// Die MatchUp Tippliga, für jeden sichtbar; `null`, wenn es keine gibt.
  Future<Tippliga?> tippliga() async {
    final rows = await _client.rpc<List<dynamic>>('tippliga');
    if (rows.isEmpty) return null;
    return Tippliga.fromJson(rows.first as Map<String, dynamic>);
  }

  /// Tritt der Tippliga bei (mehrfach harmlos) und liefert die Runde.
  Future<TipRound> tippligaBeitreten() async {
    final id = await _client.rpc<String>('tippliga_beitreten');
    return fetchRound(id);
  }

  Future<List<TipRound>> myRounds() async {
    final rows = await _client
        .from('tip_rounds')
        .select()
        .order('created_at', ascending: false);
    return rows.map(TipRound.fromJson).toList();
  }

  Future<TipRound> createRound({
    required String name,
    required List<LeagueInfo> leagues,
    required int season,
    ScoringRules rules = ScoringRules.kicktippDefault,
    String visibility = 'private',
    String joinPolicy = 'open',
  }) async {
    final userId = _client.auth.currentUser!.id;
    // Der Trigger tip_rounds_add_creator macht den Ersteller automatisch
    // zum Mitglied. Primär-Liga = erste; league_ids = alle Wettbewerbe.
    final row = await _client
        .from('tip_rounds')
        .insert({
          'name': name.trim(),
          'league_id': leagues.first.id,
          'league_ids': [for (final l in leagues) l.id],
          'season': season,
          'created_by': userId,
          'scoring': rules.toJson(),
          'visibility': visibility,
          'join_policy': joinPolicy,
        })
        .select()
        .single();
    return TipRound.fromJson(row);
  }

  /// Aktualisiert Wertung & Modi einer Runde (nur der Ersteller, per RLS).
  Future<void> updateScoring(String roundId, ScoringRules rules) => _client
      .from('tip_rounds')
      .update({'scoring': rules.toJson()})
      .eq('id', roundId);

  /// Sichtbarkeit / Beitrittsmodus setzen (nur Ersteller, RLS).
  Future<void> updateVisibility(
    String roundId, {
    required String visibility,
    required String joinPolicy,
  }) => _client
      .from('tip_rounds')
      .update({
        'visibility': visibility,
        'join_policy': visibility == 'public' ? joinPolicy : 'open',
      })
      .eq('id', roundId);

  Future<TipRound> joinRound(String inviteCode) async {
    final roundId = await _client.rpc<String>(
      'join_tip_round',
      params: {'p_invite_code': inviteCode.trim()},
    );
    final row = await _client
        .from('tip_rounds')
        .select()
        .eq('id', roundId)
        .single();
    return TipRound.fromJson(row);
  }

  /// Einzelne Runde laden (für Mitglieder per RLS lesbar).
  Future<TipRound> fetchRound(String roundId) async {
    final row = await _client
        .from('tip_rounds')
        .select()
        .eq('id', roundId)
        .single();
    return TipRound.fromJson(row);
  }

  /// Die mit einer Fantasy-Liga gekoppelte Tipprunde (oder null). Sichtbar für
  /// Mitglieder (RLS). Grundlage für den „Tippspiel öffnen"-Button.
  Future<TipRound?> fantasyTipRound(String fantasyLeagueId) async {
    final row = await _client
        .from('tip_rounds')
        .select()
        .eq('fantasy_league_id', fantasyLeagueId)
        .maybeSingle();
    return row == null ? null : TipRound.fromJson(row);
  }

  /// Koppelt eine frisch erstellte Tipprunde an eine Fantasy-Liga und übernimmt
  /// deren aktive Mitglieder (nur der Fantasy-Admin, per SECURITY-DEFINER-RPC).
  Future<void> linkFantasyTipRound(String roundId, String fantasyLeagueId) =>
      _client.rpc(
        'link_fantasy_tip_round',
        params: {'p_round_id': roundId, 'p_league_id': fantasyLeagueId},
      );

  /// Freier Beitritt zu einer öffentlichen Runde (join_policy `open`).
  Future<TipRound> joinPublic(String roundId) async {
    final id = await _client.rpc<String>(
      'join_public_tip_round',
      params: {'p_id': roundId},
    );
    final row = await _client.from('tip_rounds').select().eq('id', id).single();
    return TipRound.fromJson(row);
  }

  /// Beitrittsanfrage an eine öffentliche Runde (join_policy `invite`).
  Future<void> requestJoin(String roundId) =>
      _client.rpc<void>('request_join_tip_round', params: {'p_id': roundId});

  /// Offene Beitrittsanfragen einer Runde (nur für den Admin sichtbar, live).
  Stream<List<JoinRequest>> pendingRequests(String roundId) => _client
      .from('tip_join_requests')
      .stream(primaryKey: ['round_id', 'user_id'])
      .eq('round_id', roundId)
      .map((rows) => rows.map(JoinRequest.fromJson).toList());

  /// Anfrage annehmen (`accept: true`) oder ablehnen — nur Admin.
  Future<void> respondRequest(
    String roundId,
    String userId, {
    required bool accept,
  }) => _client.rpc<void>(
    'respond_tip_join_request',
    params: {'p_round': roundId, 'p_user': userId, 'p_accept': accept},
  );

  /// Alle Mitglieder der Liga — auch die, die noch keinen Tipp abgegeben
  /// haben (wichtig: neue Mitglieder sollen sofort sichtbar sein).
  ///
  /// [nur] beschränkt auf diese Nutzer — für den Tabellen-Ausschnitt des
  /// Globalen Tippspiels, das nicht alle Mitglieder lädt.
  Future<List<RoundMember>> members(String roundId, {Set<String>? nur}) async {
    if (nur != null && nur.isEmpty) return const [];
    final rows = await _alleSeiten((von, bis) {
      var q = _client
          .from('tip_round_members')
          .select(
            'user_id, team_name, profiles(username, avatar_url, avatar_emoji, avatar_color)',
          )
          .eq('round_id', roundId);
      if (nur != null) q = q.inFilter('user_id', nur.toList());
      return q.order('user_id').range(von, bis);
    });
    return rows.map(RoundMember.fromJson).toList();
  }

  /// Ausschnitt der Rangliste vom Server (0169): die ersten [oben] Plätze und
  /// [umfeld] Plätze um mich herum, mit Platz vor [vor] für die Pfeile.
  Future<List<RanglistenZeile>> rangliste(
    String roundId, {
    int oben = 10,
    int umfeld = 2,
    DateTime? vor,
  }) async {
    final rows = await _client.rpc<List<dynamic>>(
      'tipp_rangliste',
      params: {
        'p_round': roundId,
        'p_oben': oben,
        'p_umfeld': umfeld,
        'p_vor': vor?.toUtc().toIso8601String(),
      },
    );
    return [
      for (final r in rows) RanglistenZeile.fromJson(r as Map<String, dynamic>),
    ];
  }

  /// Spieltag-Wertung vom Server (0171): Punkte aus [spiele]
  /// (`{id, h, a}` — Spiel-ID mit Stand, auch laufende), die ersten [oben]
  /// Plätze und [umfeld] um mich.
  Future<List<RanglistenZeile>> spieltag(
    String roundId,
    List<dynamic> spiele, {
    int oben = 5,
    int umfeld = 1,
  }) async {
    final rows = await _client.rpc<List<dynamic>>(
      'tipp_spieltag',
      params: {
        'p_round': roundId,
        'p_spiele': spiele,
        'p_oben': oben,
        'p_umfeld': umfeld,
      },
    );
    return [
      for (final r in rows)
        RanglistenZeile.fromJson({
          ...(r as Map<String, dynamic>),
          'platz_vorher': r['platz'],
        }),
    ];
  }

  /// **Alle Seiten einer Abfrage.** Der Server liefert je Abfrage höchstens
  /// 1000 Zeilen (`max_rows`) und schneidet still ab. Gefunden am
  /// 18.11.2026: Ein Tippspiel mit 4 Mitgliedern hätte gegen Saisonende mehr
  /// als 1000 Tipps, und die Tabelle hätte die überzähligen nie gesehen.
  /// [abfrage] muss stabil sortiert sein, sonst überlappen die Seiten.
  Future<List<Map<String, dynamic>>> _alleSeiten(
    PostgrestTransformBuilder<List<Map<String, dynamic>>> Function(
      int von,
      int bis,
    )
    abfrage,
  ) async {
    const seite = 1000;
    final alle = <Map<String, dynamic>>[];
    for (var von = 0; ; von += seite) {
      final rows = await abfrage(von, von + seite - 1);
      alle.addAll(rows);
      if (rows.length < seite) return alle;
    }
  }

  /// Setzt den eigenen ligaspezifischen Teamnamen (leer = löschen). Nur der
  /// eigene Eintrag wird geändert (RPC, security definer).
  Future<void> setTeamName(String roundId, String name) => _client.rpc(
    'tip_set_team_name',
    params: {'p_round_id': roundId, 'p_name': name},
  );

  /// Alle für mich sichtbaren Tipps der Liga: eigene immer, fremde
  /// erst nach Anstoß (erzwingt die RLS-Policy serverseitig).
  ///
  /// [nur] beschränkt auf diese Nutzer (Ausschnitt des Globalen Tippspiels).
  Future<List<MemberTip>> allTips(String roundId, {Set<String>? nur}) async {
    if (nur != null && nur.isEmpty) return const [];
    final rows = await _alleSeiten((von, bis) {
      var q = _client
          .from('tips')
          .select('user_id, fixture_id, home_goals, away_goals')
          .eq('round_id', roundId);
      if (nur != null) q = q.inFilter('user_id', nur.toList());
      return q.order('user_id').order('fixture_id').range(von, bis);
    });
    return rows.map(MemberTip.fromJson).toList();
  }

  /// Existenz-Auskunft: Set aus `userId|fixtureId` aller bereits abgegebenen
  /// Tipps der Runde — ohne die Tipp-Werte. Für das Schloss-Symbol vor
  /// Anstoß (Gegner hat getippt). Serverseitig nur für Mitglieder.
  Future<Set<String>> tipPresence(String roundId, {Set<String>? nur}) async {
    if (nur != null && nur.isEmpty) return const {};
    final rows = await _alleSeiten((von, bis) {
      var q = _client.rpc<List<Map<String, dynamic>>>(
        'round_tip_presence',
        params: {'p_round_id': roundId},
      );
      if (nur != null) q = q.inFilter('user_id', nur.toList());
      return q.order('user_id').order('fixture_id').range(von, bis);
    });
    return {for (final r in rows) '${r['user_id']}|${r['fixture_id']}'};
  }

  /// Zum Anstoß eingefrorene Quoten je Fixture (für den Quoten-Bonus).
  /// Öffentlich lesbar; der Schlüssel ist die globale Fixture-ID, daher
  /// genügt ein Map über alle gespeicherten Spiele.
  Future<Map<String, FrozenOdds>> frozenOdds() async {
    final rows = await _client
        .from('fixture_odds')
        .select('fixture_id, home_win, draw, away_win');
    return {
      for (final r in rows) r['fixture_id'] as String: FrozenOdds.fromJson(r),
    };
  }

  /// Live-Stream der Chat-Nachrichten einer Liga (älteste zuerst). Läuft
  /// über Supabase Realtime; die RLS lässt nur Mitglieder mitlesen.
  Stream<List<ChatMessage>> messageStream(String roundId) {
    // **Der Verlauf hängt nicht an der Verbindung.** Ein Kanalfehler beim
    // Öffnen — gemeldet als `SocketException: Connection reset by peer` —
    // ließ den Chat sonst leer stehen, obwohl die Nachrichten über HTTP
    // jederzeit zu holen sind.
    return liveMitRueckfall(
      abfrage: () => messages(roundId),
      strom: () => _client
          .from('tip_round_messages')
          .stream(primaryKey: ['id'])
          .eq('round_id', roundId)
          // Älteste zuerst (Supabase sortiert sonst absteigend) — so stehen
          // neue Nachrichten unten.
          .order('created_at', ascending: true)
          .map((rows) => rows.map(ChatMessage.fromJson).toList()),
    );
  }

  /// Dieselben Nachrichten als gewöhnliche Abfrage — die Grundlage oben.
  Future<List<ChatMessage>> messages(String roundId) async {
    final rows = await _client
        .from('tip_round_messages')
        .select()
        .eq('round_id', roundId)
        .order('created_at', ascending: true);
    return rows.map(ChatMessage.fromJson).toList();
  }

  /// Schreibt eine Nachricht in den Liga-Chat (nur als Mitglied erlaubt,
  /// erzwingt die RLS-Policy serverseitig).
  Future<void> sendMessage(
    String roundId,
    String body, {
    String? replyTo,
  }) async {
    final userId = _client.auth.currentUser!.id;
    await _client.from('tip_round_messages').insert({
      'round_id': roundId,
      'user_id': userId,
      'body': body.trim(),
      'reply_to': ?replyTo,
    });
  }

  /// Löscht eine Tipprunde endgültig (nur der Ersteller, per RLS). Mitglieder,
  /// Tipps und Chat gehen per Cascade mit.
  Future<void> deleteRound(String roundId) =>
      _client.from('tip_rounds').delete().eq('id', roundId);

  /// Verlässt eine Tipprunde (nur Mitglieder, nicht der Ersteller) — per
  /// SECURITY-DEFINER-RPC. Entfernt die eigene Mitgliedschaft samt eigener
  /// Tipps und Bonustipp-Antworten.
  Future<void> leaveRound(String roundId) =>
      _client.rpc('leave_tip_round', params: {'p_round_id': roundId});

  /// Übergibt die Adminrechte an ein anderes Mitglied und verlässt danach
  /// die Runde (atomar, per SECURITY-DEFINER-RPC). Nur der Ersteller.
  Future<void> transferAndLeaveRound(String roundId, String newOwnerId) =>
      _client.rpc(
        'transfer_and_leave_tip_round',
        params: {'p_round_id': roundId, 'p_new_owner': newOwnerId},
      );

  /// Übergibt nur die Adminrechte an ein anderes Mitglied (ohne selbst
  /// auszutreten). Nur der Ersteller, per SECURITY-DEFINER-RPC.
  Future<void> transferOwnership(String roundId, String newOwnerId) =>
      _client.rpc(
        'transfer_tip_round_ownership',
        params: {'p_round_id': roundId, 'p_new_owner': newOwnerId},
      );

  /// Benennt eine Tipprunde um (nur der Ersteller, per RLS). 3–64 Zeichen.
  Future<void> renameRound(String roundId, String name) => _client
      .from('tip_rounds')
      .update({'name': name.trim()})
      .eq('id', roundId);

  /// Setzt das Runden-Logo (Bild-URL oder Emoji+Farbe; alles `null` =
  /// entfernen). Nur der Ersteller darf ändern (RLS).
  Future<void> setLogo(
    String roundId, {
    String? url,
    String? emoji,
    String? color,
  }) => _client
      .from('tip_rounds')
      .update({'logo_url': url, 'logo_emoji': emoji, 'logo_color': color})
      .eq('id', roundId);

  /// Trägt einen Tipp für ein Mitglied nach (nur der Ersteller, auch nach
  /// Anstoß) — per SECURITY-DEFINER-RPC.
  Future<void> adminSetTip(
    String roundId,
    String userId,
    String fixtureId,
    int home,
    int away,
  ) => _client.rpc(
    'tip_admin_set_tip',
    params: {
      'p_round_id': roundId,
      'p_user': userId,
      'p_fixture_id': fixtureId,
      'p_home': home,
      'p_away': away,
    },
  );

  /// Mehrere Tipps eines Mitglieds **in einem Rutsch** nachtragen.
  ///
  /// Serverseitig alles oder nichts (`tip_admin_set_tips`, Migration 0126).
  /// Neun Einzelaufrufe je Spieltag hätten die Runde halb nachgetragen
  /// zurücklassen können, wenn einer davon scheitert — und niemand hätte es
  /// gesehen.
  ///
  /// [tipps] je Eintrag `{fixtureId, home, away}`. Gibt zurück, wie viele
  /// Zeilen geschrieben wurden.
  Future<int> adminSetTips(
    String roundId,
    String userId,
    List<({String fixtureId, int home, int away})> tipps,
  ) async {
    if (tipps.isEmpty) return 0;
    final res = await _client.rpc(
      'tip_admin_set_tips',
      params: {
        'p_round_id': roundId,
        'p_user': userId,
        'p_tipps': [
          for (final t in tipps)
            {'fixture_id': t.fixtureId, 'home': t.home, 'away': t.away},
        ],
      },
    );
    return (res as num?)?.toInt() ?? tipps.length;
  }

  /// Alle abgegebenen Bonustipp-Antworten der Runde (RLS: nur Mitglieder).
  Future<List<BonusAnswer>> bonusAnswers(String roundId) async {
    final rows = await _client
        .from('tip_bonus_answers')
        .select('user_id, question, team_id, team_name')
        .eq('round_id', roundId);
    return rows.map(BonusAnswer.fromJson).toList();
  }

  /// Setzt die eigenen Team-Antworten einer Bonustipp-Frage (ersetzt die
  /// bisherigen — für „Absteiger" können es zwei Teams sein). Die Deadline
  /// (vor dem ersten Spieltag) erzwingt die RLS serverseitig.
  Future<void> setBonusAnswers({
    required String roundId,
    required String question,
    required List<({String id, String name})> teams,
  }) async {
    final userId = _client.auth.currentUser!.id;
    await _client
        .from('tip_bonus_answers')
        .delete()
        .eq('round_id', roundId)
        .eq('user_id', userId)
        .eq('question', question);
    if (teams.isEmpty) return;
    final now = DateTime.now().toIso8601String();
    await _client.from('tip_bonus_answers').insert([
      for (final t in teams)
        {
          'round_id': roundId,
          'user_id': userId,
          'question': question,
          'team_id': t.id,
          'team_name': t.name,
          'updated_at': now,
        },
    ]);
  }
}

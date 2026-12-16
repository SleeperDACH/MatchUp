import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/stream_dubletten.dart';
import '../models/fantasy_models.dart';

/// Draft-Operationen und Realtime-Streams. Alle schreibenden Aktionen
/// laufen über server-autoritative RPCs (Snake-Reihenfolge, Pickzeit und
/// Auto-Pick werden in der DB erzwungen).
class DraftRepository {
  DraftRepository(this._client);

  final SupabaseClient _client;

  /// Hält die Reihenfolge des Draft-Raums für den Auto-Pick fest (0177).
  /// Der erste Aufruf je Draft gilt, spätere ändern nichts.
  Future<void> ranglisteSetzen(String leagueId, List<String> spielerIds) =>
      _client.rpc(
        'fantasy_draft_rangliste_setzen',
        params: {'p_league_id': leagueId, 'p_spieler': spielerIds},
      );

  Future<void> startDraft(String leagueId) =>
      _client.rpc('start_fantasy_draft', params: {'p_league_id': leagueId});

  /// Reset-Draft starten (0143). [reihenfolge] = Pick-Folge der ersten Runde,
  /// Tabellenletzter zuerst; danach Snake.
  Future<void> startResetDraft(String leagueId, List<String> reihenfolge) =>
      _client.rpc(
        'fantasy_reset_draft_starten',
        params: {'p_league_id': leagueId, 'p_reihenfolge': reihenfolge},
      );

  /// Admin: Draft anhalten bzw. weiterlaufen lassen (0140). Die Restzeit des
  /// laufenden Picks bleibt erhalten.
  Future<void> pausieren(String leagueId) =>
      _client.rpc('fantasy_draft_pausieren', params: {'p_league_id': leagueId});
  Future<void> fortsetzen(String leagueId) => _client.rpc(
    'fantasy_draft_fortsetzen',
    params: {'p_league_id': leagueId},
  );

  Future<void> makePick(String leagueId, String playerId) => _client.rpc(
    'fantasy_make_pick',
    params: {'p_league_id': leagueId, 'p_player_id': playerId},
  );

  /// Löst einen Auto-Pick aus, falls die Pickzeit abgelaufen ist oder der
  /// aktuelle Manager abwesend (Auto-Modus) ist. Idempotent (Row-Lock).
  Future<void> autopickIfExpired(String leagueId) => _client.rpc(
    'fantasy_autopick_if_expired',
    params: {'p_league_id': leagueId},
  );

  /// Eigene Draft-Queue (Wunschliste) in Echtzeit, nach Rang sortiert.
  Stream<List<String>> queueStream(String leagueId) => _client
      .from('fantasy_draft_queue')
      .stream(primaryKey: ['league_id', 'manager_id', 'player_id'])
      .eq('league_id', leagueId)
      .order('rank')
      // Nur die eigene Queue; zusätzlich deduplizieren, da der Supabase-Stream
      // beim Zusammenspiel von Snapshot und Realtime-Events kurzzeitig
      // dieselbe Zeile doppelt liefern kann.
      .map((rows) {
        final seen = <String>{};
        final out = <String>[];
        for (final r in rows) {
          final id = r['player_id'] as String;
          if (seen.add(id)) out.add(id);
        }
        return out;
      });

  /// Ersetzt die eigene Queue durch die übergebene, geordnete Liste.
  Future<void> setQueue(String leagueId, List<String> playerIds) => _client.rpc(
    'fantasy_set_queue',
    params: {'p_league_id': leagueId, 'p_player_ids': playerIds},
  );

  /// Auto-Modus (abwesend) setzen: false beim Betreten, true beim Verlassen
  /// des Draft-Raums.
  Future<void> setAutoPick(String leagueId, bool on) => _client.rpc(
    'fantasy_set_auto_pick',
    params: {'p_league_id': leagueId, 'p_on': on},
  );

  /// Liga-Zustand in Echtzeit (Draft-Status, picks_made, Deadline).
  Stream<FantasyLeague?> leagueStream(String leagueId) => _client
      .from('fantasy_leagues')
      .stream(primaryKey: ['id'])
      .eq('id', leagueId)
      .map((rows) => rows.isEmpty ? null : FantasyLeague.fromJson(rows.first));

  /// Alle Picks der Liga in Echtzeit, nach Pick-Nummer sortiert.
  /// Der Schlüssel muss dem echten Primärschlüssel entsprechen
  /// (`league_id, phase, pick_number`). **Die Spalte `phase` bleibt Teil des
  /// Schlüssels**, auch wenn es seit dem Wegfall von Dynasty nur noch den
  /// Wert `'startup'` gibt: Den Primärschlüssel einer Tabelle mit Hunderten
  /// Picks umzubauen wäre eine riskante Migration ohne Gewinn. Wer ihn hier
  /// kürzt, ohne das Schema zu ändern, bekommt den alten Fehler zurück —
  /// Supabase hielte dann verschiedene Zeilen für dieselbe.
  Stream<List<DraftPick>> picksStream(String leagueId) => _client
      .from('draft_picks')
      .stream(primaryKey: ['league_id', 'phase', 'pick_number'])
      .eq('league_id', leagueId)
      .map(
        (rows) =>
            (ohneDubletten(rows, [
                'league_id',
                'phase',
                'pick_number',
              ]).map(DraftPick.fromJson).toList())
              ..sort((a, b) => a.pickNumber.compareTo(b.pickNumber)),
      );
}

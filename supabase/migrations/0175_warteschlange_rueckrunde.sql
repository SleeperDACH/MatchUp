-- 0175: Warteschlange für den Reset-Draft schon in der Hinrunde (16.12.2026,
-- auf Ansage: „in den Draft-Raum für die Rückrunde reingehen und schonmal
-- die Warteschlange bzw. die Merkliste bearbeiten").
--
-- Bisher leerte der Reset (fantasy_reset_ausfuehren, 0143) alle
-- Warteschlangen der Liga — eine in der Hinrunde vorbereitete Liste wäre am
-- 24.12. weg gewesen. Jetzt:
--
-- * Der Reset lässt die Warteschlangen stehen. Der Auto-Pick im Reset-Draft
--   zieht daraus wie in jedem Draft (verfügbar = in keinem Kader, und die
--   Kader sind nach dem Reset leer).
-- * Geleert wird stattdessen, wenn ein Draft endet (draft_status → done):
--   Was dann noch drinsteht, sind die Reste des abgeschlossenen Drafts. Die
--   Liste für die Rückrunde beginnt damit leer.
-- * Bestand: Reste des ersten Drafts in Ligen, deren Draft fertig ist
--   (MatchUp! #1: 72 Einträge), werden einmalig geleert.

create or replace function public.fantasy_reset_ausfuehren(p_league_id uuid)
returns boolean
language plpgsql
security definer
set search_path to 'public'
as $function$
declare l record;
begin
  select * into l from fantasy_leagues where id = p_league_id for update;
  if l.id is null or not l.reset_aktiv or l.reset_erfolgt_at is not null
     or l.draft_status <> 'done'
     or now() < public.fantasy_reset_termin(l.season) then
    return false;
  end if;

  update fantasy_trades set status = 'cancelled'
   where league_id = p_league_id
     and (status in ('pending', 'countered')
          or (status = 'accepted' and executed_at is null));
  update fantasy_waiver_claims set status = 'cancelled'
   where league_id = p_league_id and status = 'pending';
  delete from fantasy_waiver_players where league_id = p_league_id;
  -- Warteschlangen bleiben (0175): sie sind für diesen Draft vorbereitet.

  perform set_config('matchup.reset', '1', true);
  delete from fantasy_rosters where league_id = p_league_id;
  perform set_config('matchup.reset', '0', true);

  update fantasy_leagues
     set draft_status = 'reset', draft_phase = 'reset', picks_made = 0,
         current_pick_deadline = null, draft_pausiert_rest = null,
         reset_erfolgt_at = now()
   where id = p_league_id;

  perform public.fantasy_post_system_message(p_league_id,
    '🔄 Reset zur Winterpause: Alle Kader sind geleert. Die Tabelle bleibt. '
    || 'Der Admin startet den Draft für die Rückrunde — der Tabellenletzte '
    || 'pickt zuerst.');
  return true;
end $function$;

create or replace function public.fantasy_queue_nach_draft_leeren()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.draft_status is distinct from old.draft_status
     and new.draft_status = 'done' then
    delete from fantasy_draft_queue where league_id = new.id;
  end if;
  return new;
end$$;

revoke all on function public.fantasy_queue_nach_draft_leeren() from public, anon, authenticated;

drop trigger if exists fantasy_queue_nach_draft_leeren on public.fantasy_leagues;
create trigger fantasy_queue_nach_draft_leeren
  after update of draft_status on public.fantasy_leagues
  for each row execute function public.fantasy_queue_nach_draft_leeren();

-- Bestand: Reste abgeschlossener Drafts.
delete from public.fantasy_draft_queue q
 using public.fantasy_leagues l
 where l.id = q.league_id
   and l.draft_status = 'done';

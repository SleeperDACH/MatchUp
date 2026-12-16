-- 0176 — Abgeschlossene Trades sieht die ganze Liga, Meldungen kurz
-- (16.12.2026, auf Ansage: „Wenn ein Trade gemacht wurde, muss der im Chat
-- besser angezeigt werden, so ungefähr wie die Trade-Karte … Dort müssen auch
-- die Picks zu sehen sein. … eine Benachrichtigung an die ganze Liga: ‚Ein
-- Trade wurde abgeschlossen' … nicht viel Text, sehr clean. Das gilt auch für
-- sämtliche anderen Nachrichten, wie zum Beispiel den Wochenbericht").
--
-- 1) Lesen: Bisher sahen nur die beiden Beteiligten einen Trade (0025, 0145).
--    Der Liga-Chat setzte Trades deshalb aus dem Kaderprotokoll zusammen —
--    dort stehen nur Spieler, keine Picks, und erst nach dem Vollzug am
--    Spieltagsende. Jetzt sieht jedes Ligamitglied **angenommene** Trades
--    samt Spielern und Picks. Offene, abgelehnte und zurückgezogene Angebote
--    bleiben unter den Beteiligten.
-- 2) Push: Ein angenommener Trade meldet sich bei der Liga mit dem
--    Liganamen als Titel und „Trade abgeschlossen · A ⇄ B" als Text — die
--    Spielerliste fiel weg (die steht im Chat); ein Tipp öffnet den
--    Liga-Chat (`kategorie` liga_chat). Der Anbieter bekommt weiter
--    „Trade angenommen".
-- 3) Wochenrückblick und Tipp-Erinnerung in derselben Form (auf Ansage:
--    „das Gleiche gilt für den Wochenrückblick und die Tipperinnerungen:
--    oben die Liga, unten die Nachricht").

-- 1) ---------------------------------------------------------------------
create policy "Liga sieht angenommene Trades"
  on public.fantasy_trades for select
  using (status = 'accepted' and public.is_fantasy_member(league_id));

create policy "Liga sieht Positionen angenommener Trades"
  on public.fantasy_trade_items for select
  using (exists (
    select 1 from public.fantasy_trades t
     where t.id = fantasy_trade_items.trade_id
       and t.status = 'accepted'
       and public.is_fantasy_member(t.league_id)));

create policy "Liga sieht Picks angenommener Trades"
  on public.fantasy_trade_picks for select
  using (exists (
    select 1 from public.fantasy_trades t
     where t.id = fantasy_trade_picks.trade_id
       and t.status = 'accepted'
       and public.is_fantasy_member(t.league_id)));

-- Die Positionen kamen bisher ohne Realtime aus — der Chat soll einen
-- angenommenen Trade sofort zeigen.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public' and tablename = 'fantasy_trade_items') then
    alter publication supabase_realtime add table public.fantasy_trade_items;
  end if;
end$$;

-- 2) ---------------------------------------------------------------------
create or replace function public.push_trade()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_liga text; v_von text; v_an text; r record;
begin
  select name into v_liga from fantasy_leagues where id = new.league_id;
  select username into v_von from profiles where id = new.from_manager;
  select username into v_an from profiles where id = new.to_manager;

  if tg_op = 'INSERT' and new.status = 'pending' then
    perform public.push_anlegen(
      new.to_manager, 'trades',
      'Neues Trade-Angebot',
      format('%s · %s', coalesce(v_von, 'Ein Manager'), v_liga),
      jsonb_build_object('art', 'fantasy', 'id', new.league_id::text),
      format('trade-neu:%s', new.id));
    return null;
  end if;

  if tg_op <> 'UPDATE' or new.status is not distinct from old.status
     or new.status not in ('accepted', 'rejected') then
    return null;
  end if;

  perform public.push_anlegen(
    new.from_manager, 'trades',
    case new.status when 'accepted' then 'Trade angenommen'
                    else 'Trade abgelehnt' end,
    format('%s · %s', coalesce(v_an, 'Der Manager'), v_liga),
    jsonb_build_object('art', 'fantasy', 'id', new.league_id::text),
    format('trade-%s:%s', new.status, new.id));

  if new.status <> 'accepted' then return null; end if;

  for r in select user_id from fantasy_league_members
            where league_id = new.league_id
              and user_id not in (new.from_manager, new.to_manager)
              and not coalesce(vacant, false)
              and not coalesce(pending, false) loop
    -- Oben der Liganame, darunter was passiert ist und wer (auf Ansage);
    -- ein Tipp öffnet direkt den Liga-Chat, dort steht die Trade-Karte.
    perform public.push_anlegen(
      r.user_id, 'trades',
      v_liga,
      format('Trade abgeschlossen · %s ⇄ %s',
             coalesce(v_von, 'Ein Manager'), coalesce(v_an, 'ein Manager')),
      jsonb_build_object('art', 'fantasy', 'id', new.league_id::text,
                         'kategorie', 'liga_chat'),
      format('trade-liga:%s:%s', new.id, r.user_id));
  end loop;
  return null;
end$$;

-- 3) ---------------------------------------------------------------------
create or replace function public.fantasy_rueckblick_melden(
  p_league_id uuid,
  p_runde int
) returns integer
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_name text; v_status text; m record; n int := 0;
begin
  select name, draft_status into v_name, v_status
    from fantasy_leagues where id = p_league_id;
  if v_name is null or v_status <> 'done' then return 0; end if;

  for m in
    select user_id from fantasy_league_members
     where league_id = p_league_id
       and not coalesce(vacant, false)
       and not coalesce(pending, false)
  loop
    if public.push_anlegen(
         m.user_id,
         'wochenrueckblick',
         v_name,
         'Wochenrückblick · Spieltag ' || p_runde,
         jsonb_build_object('art', 'fantasy', 'id', p_league_id::text,
                            'kategorie', 'wochenrueckblick',
                            'runde', p_runde),
         'rueckblick:' || p_league_id || ':' || p_runde || ':' || m.user_id)
    then
      n := n + 1;
    end if;
  end loop;
  return n;
end
$$;

revoke all on function public.fantasy_rueckblick_melden(uuid, int)
  from public, anon, authenticated;

-- 3b) Tipp-Erinnerung (sonst unverändert aus 0156) -----------------------
create or replace function public.push_tipp_erinnerungen()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  r record;
  v_anzahl int := 0;
  v_schluessel text;
  v_zeit text;
begin
  for r in
    with offen as (
      select m.user_id,
             tr.id   as round_id,
             tr.name as runde,
             z.minuten,
             f.kickoff,
             f.id    as fixture_id
        from tip_rounds tr
        join tip_round_members m on m.round_id = tr.id
        left join push_einstellungen e on e.user_id = m.user_id
        -- Standard: 2 Stunden und 30 Minuten (0137).
        cross join lateral unnest(coalesce(e.tipp_zeiten, array[120, 30]))
             as z(minuten)
        join fixtures f on f.league_id = tr.league_id
                       and f.season = tr.season
                       and f.status = 'scheduled'
                       and f.kickoff >  now() + make_interval(mins => z.minuten - 20)
                       and f.kickoff <= now() + make_interval(mins => z.minuten)
       where not exists (select 1 from tips t
                          where t.round_id = tr.id
                            and t.user_id = m.user_id
                            and t.fixture_id = f.id)
    )
    select user_id,
           minuten,
           kickoff as anstoss,
           count(distinct fixture_id) as spiele,
           count(distinct round_id) as runden,
           min(round_id::text) as eine_runde,
           string_agg(distinct runde, ' · ' order by runde) as namen
      from offen
     group by user_id, minuten, kickoff
  loop
    v_zeit := to_char(r.anstoss, 'YYYYMMDDHH24MI');
    v_schluessel := format('tipps:%s:%s:%s', r.user_id, v_zeit, r.minuten);
    -- Auch versandte Aufträge zählen (0136), und die im alten Format.
    continue when exists (
      select 1 from push_auftraege
       where schluessel = v_schluessel
          or schluessel like format('tipps:%%:%s:%s:%s', r.user_id, v_zeit, r.minuten));
    -- **Oben die Runde, unten die Nachricht** (0176, auf Ansage) — wie
    -- Trade und Wochenrückblick. Mehrere Runden stehen oben zusammen.
    if public.push_anlegen(
      r.user_id, 'tipps',
      r.namen,
      format('Noch nicht getippt · %s %s, %s',
             r.spiele,
             case when r.spiele = 1 then 'Spiel' else 'Spiele' end,
             to_char(r.anstoss at time zone 'Europe/Berlin', 'HH24:MI')),
      case when r.runden = 1
           then jsonb_build_object('art', 'tipprunde', 'id', r.eine_runde)
           else null end,
      v_schluessel)
    then
      v_anzahl := v_anzahl + 1;
    end if;
  end loop;
  return v_anzahl;
end$function$;

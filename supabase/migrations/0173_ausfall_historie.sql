-- Ausfall-Historie im Spielerprofil (12.12.2026).
--
-- Gemeldet: „Können wir eine Verletzungshistorie in die Spielerprofile
-- einbauen, damit man sieht, was der Spieler hatte und vor allem, warum er
-- als nicht verletzt eingestuft ist, nachdem er eine Verletzung hatte? Bei
-- Mittelstädt und ter Horst fehlt mir die Info."
--
-- `player_absences` ist eine Liste des **Jetzt**: `sync-absences` überspringt
-- abgeschlossene Ausfälle und löscht, was die Quelle nicht mehr meldet. Sobald
-- ein Spieler wieder gesund ist, ist jede Spur weg — auch die Antwort auf
-- „warum gilt er jetzt als fit?".
--
-- Die Quelle hat die Vergangenheit trotzdem: Die Ausfallliste **je Spiel**
-- (`fixtures/…?include=sidelined.sideline`) führt auch abgeschlossene Einträge
-- samt Beginn, Ende und `completed`. Mittelstädt zum Beispiel: Platzwunde
-- 11.10.–18.10. (2 Spiele), Muskelprobleme 05.12.–11.12. (2 Spiele).
--
-- Drei Teile:
--   1. `player_absence_history`: jeder Eintrag, den `sync-absences` je
--      gesehen hat. Wird nur ergänzt, nie gelöscht.
--   2. `player_absence_history_v`: die Einträge plus die eigenen
--      Beobachtungen (verletzt ausgewechselt), dazu **die Belege, warum der
--      Ausfall vorbei ist**: erster Einsatz danach, erster offizieller Kader
--      danach, Ende laut Quelle.
--   3. `player_fehlspiele_v`: abgepfiffene Spiele seines Vereins mit
--      offiziellem Kader, in dem er fehlte. Die App zeigt die, die kein
--      Eintrag erklärt, als „Nicht im Kader · keine Meldung" (ter Horst am
--      12. Spieltag: weder verletzt gemeldet noch im Kader).

create table if not exists public.player_absence_history (
  id bigint primary key,
  player_id text not null,
  kategorie text not null,
  type_id integer,
  seit date,
  bis date,
  spiele_verpasst integer,
  abgeschlossen boolean not null default false,
  erstmals_gesehen timestamptz not null default now(),
  zuletzt_gesehen timestamptz not null default now()
);

create index if not exists player_absence_history_player_idx
  on public.player_absence_history (player_id);

alter table public.player_absence_history enable row level security;

drop policy if exists "Ausfall-Historie ist fuer alle lesbar"
  on public.player_absence_history;
create policy "Ausfall-Historie ist fuer alle lesbar"
  on public.player_absence_history for select using (true);

-- Was heute schon bekannt ist, ist der erste Stand der Historie.
insert into public.player_absence_history
  (id, player_id, kategorie, type_id, seit, bis, spiele_verpasst)
select id, player_id, kategorie, type_id, seit, bis, spiele_verpasst
  from public.player_absences
on conflict (id) do nothing;

create or replace view public.player_absence_history_v
with (security_invoker = true) as
with einsatz as (
  select s.player_id, f.round, f.kickoff, s.minutes
    from player_match_stats s
    join players p on p.id = s.player_id
    join fixtures f
      on f.season = s.season and f.round = s.round
     and f.league_id = 'bundesliga'
     and (fantasy_verein_kanonisch(f.home_name) = fantasy_verein_kanonisch(p.club)
       or fantasy_verein_kanonisch(f.away_name) = fantasy_verein_kanonisch(p.club))
   where s.minutes > 0
), kader as (
  select pl.player_id, f.round, f.kickoff, coalesce(pl.bank, false) as bank
    from predicted_lineups pl
    join fixtures f on f.id = pl.fixture_id
   where pl.bestaetigt and f.league_id = 'bundesliga'
), karte as (
  select s.player_id, (f.kickoff)::date as tag, s.yellow, s.second_yellow, s.red
    from player_match_stats s
    join players p on p.id = s.player_id
    join fixtures f
      on f.season = s.season and f.round = s.round
     and f.league_id = 'bundesliga'
     and (fantasy_verein_kanonisch(f.home_name) = fantasy_verein_kanonisch(p.club)
       or fantasy_verein_kanonisch(f.away_name) = fantasy_verein_kanonisch(p.club))
   where s.yellow + s.second_yellow + s.red > 0
), eintraege as (
  select h.id, h.player_id, h.kategorie, h.type_id, h.seit, h.bis,
         h.spiele_verpasst, h.abgeschlossen,
         coalesce(t.name_de,
           case when h.kategorie = 'suspended' then 'Sperre' else 'Verletzung' end
         ) as grund,
         'gemeldet'::text as quelle,
         null::integer as runde, null::integer as minute
    from player_absence_history h
    left join sideline_types t on t.id = h.type_id
   -- Europapokal-Meldeliste, keine Bundesliga-Auskunft (0123).
   where coalesce(h.type_id, 0) <> 1612
  union all
  select ('-1000000000'::integer - (v.season * 100 + v.round)),
         v.player_id, 'injury', null, (f.kickoff at time zone 'Europe/Berlin')::date,
         null, null, false, 'Verletzt ausgewechselt', 'ausgewechselt',
         v.round, v.minute
    from verletzt_ausgewechselt v
    join fixtures f on f.id = v.fixture_id
)
select e.*,
       exists (
         select 1 from player_absences_v a
          where a.id = e.id and a.player_id = e.player_id and not a.ueberholt
       ) as aktiv,
       (e.type_id = any (array[1608, 1610, 1611]) and e.seit is not null
        and not exists (
          select 1 from karte k
           where k.player_id = e.player_id
             and k.tag between e.seit - 10 and e.seit + 1
             and case e.type_id
                   when 1608 then k.red > 0
                   when 1610 then k.second_yellow > 0 or k.red > 0
                   else k.yellow > 0
                 end)) as nicht_bundesliga,
       w.round as wieder_runde, w.minutes as wieder_minuten, w.kickoff as wieder_am,
       k.round as kader_runde, k.bank as kader_bank, k.kickoff as kader_am
  from eintraege e
  left join lateral (
    select x.round, x.minutes, x.kickoff from einsatz x
     where x.player_id = e.player_id and e.seit is not null
       and (x.kickoff at time zone 'Europe/Berlin')::date > e.seit
     order by x.kickoff limit 1
  ) w on true
  left join lateral (
    select x.round, x.bank, x.kickoff from kader x
     where x.player_id = e.player_id and e.seit is not null
       and (x.kickoff at time zone 'Europe/Berlin')::date > e.seit
     order by x.kickoff limit 1
  ) k on true;

create or replace view public.player_fehlspiele_v
with (security_invoker = true) as
select p.id as player_id, f.id as fixture_id, f.round, f.kickoff
  from players p
  join fixtures f
    on f.league_id = 'bundesliga'
   and f.status = 'finished'
   and f.season = (select max(season) from fixtures where league_id = 'bundesliga')
   and (fantasy_verein_kanonisch(f.home_name) = fantasy_verein_kanonisch(p.club)
     or fantasy_verein_kanonisch(f.away_name) = fantasy_verein_kanonisch(p.club))
 -- Nur Spiele, für die sein Verein einen offiziellen Kader gemeldet hat:
 -- Ohne Kader wissen wir nicht, ob er fehlte.
 where exists (
         select 1 from predicted_lineups pl
          where pl.fixture_id = f.id and pl.bestaetigt
            and fantasy_verein_kanonisch(pl.club) = fantasy_verein_kanonisch(p.club))
   and not exists (
         select 1 from predicted_lineups pl
          where pl.fixture_id = f.id and pl.bestaetigt and pl.player_id = p.id)
   -- Erst ab seinem ersten Einsatz der Saison: davor war er womöglich noch
   -- gar nicht im Verein.
   and f.kickoff >= (
         select min(f2.kickoff)
           from player_match_stats s
           join fixtures f2
             on f2.season = s.season and f2.round = s.round
            and f2.league_id = 'bundesliga'
            and (fantasy_verein_kanonisch(f2.home_name) = fantasy_verein_kanonisch(p.club)
              or fantasy_verein_kanonisch(f2.away_name) = fantasy_verein_kanonisch(p.club))
          where s.player_id = p.id and s.minutes > 0 and s.season = f.season);

grant select on public.player_absence_history, public.player_absence_history_v,
  public.player_fehlspiele_v to anon, authenticated;

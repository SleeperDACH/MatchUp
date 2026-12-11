-- 0171: Spieltag-Wertung einer Tipprunde auf dem Server (11.12.2026, auf
-- Ansage: „Spieltag" auch in der Übersicht des Globalen Tippspiels).
--
-- Die Übersicht zeigt die Punkte aller Teilnehmer aus den Spielen der
-- aktuellen Do–Mi-Woche, laufende Spiele eingerechnet. In privaten Runden
-- rechnet das die App aus allen Tipps; im Globalen Tippspiel lädt sie nur den
-- Ausschnitt aus 0169 und blendete den Spieltag deshalb aus.
--
-- **Die Spiele samt Stand kommen vom Aufrufer** (`p_spiele`: [{id, h, a}]),
-- nicht aus `fixtures`: Dort steht ein laufendes Spiel bis zum Abpfiff als
-- `scheduled` ohne Stand (Spiegelung alle 10 Min.), die App kennt den
-- Live-Stand. Die Funktion liest nur und zeigt dem Aufrufer, was er ohnehin
-- sieht — ein falscher Stand verfälscht allein seine eigene Anzeige.
--
-- Wertung wie 0169 (exakt / Tordifferenz / Tendenz / falsch aus `scoring`),
-- ohne Quoten-Bonus. Platz nach Wettkampf-Art, Ausschnitt: die ersten
-- `p_oben` und `p_umfeld` um den Aufrufer.
-- Rollback: drop function public.tipp_spieltag(uuid, jsonb, int, int);

create or replace function public.tipp_spieltag(
  p_round  uuid,
  p_spiele jsonb,
  p_oben   int default 5,
  p_umfeld int default 1
)
returns table (
  user_id    uuid,
  punkte     int,
  platz      int,
  mitglieder int
)
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_scoring jsonb;
  v_ich     uuid := auth.uid();
begin
  select r.scoring into v_scoring from tip_rounds r where r.id = p_round;
  if v_scoring is null then
    return;
  end if;
  if not exists (select 1 from tip_round_members m
                  where m.round_id = p_round and m.user_id = v_ich) then
    return;
  end if;

  return query
  with spiele as (
    select s->>'id' as id, (s->>'h')::int as h, (s->>'a')::int as a
      from jsonb_array_elements(coalesce(p_spiele, '[]'::jsonb)) s
     where s->>'h' is not null and s->>'a' is not null
  ),
  wertung as (
    select t.user_id,
           case
             when t.home_goals = s.h and t.away_goals = s.a
               then coalesce((v_scoring->>'exact')::int, 0)
             when t.home_goals - t.away_goals = s.h - s.a
               then coalesce((v_scoring->>'goalDiff')::int, 0)
             when sign(t.home_goals - t.away_goals) = sign(s.h - s.a)
               then coalesce((v_scoring->>'tendency')::int, 0)
             else coalesce((v_scoring->>'wrongTip')::int, 0)
           end as p
      from tips t
      join spiele s on s.id = t.fixture_id
     where t.round_id = p_round
  ),
  summen as (
    select m.user_id, coalesce(sum(w.p), 0)::int as pkt
      from tip_round_members m
      left join wertung w on w.user_id = m.user_id
     where m.round_id = p_round
     group by m.user_id
  ),
  geordnet as (
    select s.user_id, s.pkt,
           rank() over (order by s.pkt desc)::int as platz,
           row_number() over (order by s.pkt desc, lower(coalesce(p.username, '')), s.user_id) as nr,
           count(*) over ()::int as mitglieder
      from summen s
      left join profiles p on p.id = s.user_id
  ),
  meine as (
    select g.nr from geordnet g where g.user_id = v_ich
  )
  select g.user_id, g.pkt, g.platz, g.mitglieder
    from geordnet g
   where g.nr <= p_oben
      or exists (select 1 from meine x where abs(g.nr - x.nr) <= p_umfeld)
   order by g.nr;
end
$function$;

grant execute on function public.tipp_spieltag(uuid, jsonb, int, int) to authenticated;

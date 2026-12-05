-- 0170: Ein Anpfiff je Liga und Anstoßzeit statt je Spiel (05.12.2026, auf
-- Ansage: „Wenn jetzt 5 Spiele gleichzeitig starten, dann reicht eine
-- Mitteilung ‚Bundesliga Anpfiff 1. Halbzeit'").
--
-- Die Quelle schaltet gleichzeitige Spiele nicht gleichzeitig um: Am
-- 05.12.2026 lagen zwischen Leipzig–Mainz und Freiburg–Hoffenheim (beide
-- 15:30) 70 Sekunden. Deshalb wird gesammelt:
--
-- * Je Nutzer, Liga und **geplanter** Anstoßzeit ein Auftrag (Schlüssel
--   `anpfiff:<liga>:<anstoß>:<user>`). Jedes weitere Spiel des Blocks, das
--   der Nutzer verfolgt, wird in den offenen Auftrag eingetragen.
-- * Der Auftrag wartet (`nicht_vor`), bis **alle** Spiele der Liga mit dieser
--   Anstoßzeit angepfiffen sind — dann geht er sofort raus —, höchstens aber
--   2 Minuten nach dem ersten Anpfiff.
-- * Ein Spiel, das erst nach dem Versand anpfeift, kommt als eigene Meldung.
--
-- Ein Spiel: Titel „Anpfiff", Text „Union – Hamburg", Ziel das Spiel (wie
-- bisher). Mehrere: Titel „Bundesliga · Anpfiff 1. Halbzeit", Text die
-- Paarungen, Ziel leer (Startbildschirm).
--
-- Rollback: Funktion aus 0167 erneut einspielen; die Spalte `nicht_vor`
-- kann stehen bleiben.

alter table public.push_auftraege add column if not exists nicht_vor timestamptz;

-- Der Versand holt nur fällige Aufträge.
create or replace function public.push_auftraege_holen(p_limit int, p_max int)
returns setof public.push_auftraege
language sql
security definer
set search_path to 'public'
as $$
  update push_auftraege a
     set in_arbeit_seit = now()
   where a.id in (
     select id from push_auftraege
      where gesendet_at is null
        and versuche < p_max
        and (nicht_vor is null or nicht_vor <= now())
        and (in_arbeit_seit is null or in_arbeit_seit < now() - interval '2 minutes')
      order by erstellt_at
      limit p_limit
      for update skip locked)
  returning a.*;
$$;
revoke all on function public.push_auftraege_holen(int, int) from public, anon, authenticated;
grant execute on function public.push_auftraege_holen(int, int) to service_role;

create or replace function public.push_liga_name(p_liga text)
returns text language sql immutable as $$
  select case p_liga
    when 'bundesliga' then 'Bundesliga'
    when 'bundesliga2' then '2. Bundesliga'
    when 'liga3' then '3. Liga'
    when 'frauen_bundesliga' then 'Frauen-Bundesliga'
    when 'dfb_pokal' then 'DFB-Pokal'
    else null end
$$;

-- Trägt den Anpfiff eines Spiels bei allen Empfängern ein (dieselben wie
-- `push_live_an_fans`: Favoriten ∪ Vereins-Abo ∪ Liga-Abo).
create or replace function public.push_anpfiff_sammeln(p jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare
  r         record;
  v_liga    text;
  v_anstoss timestamptz;
  v_name    text;
  v_paar    text := format('%s – %s', p->>'heim', p->>'gast');
  v_basis   text;
  v_key     text;
  v_offen   push_auftraege;
  v_spiele  jsonb;
  v_anzahl  int := 0;
begin
  select league_id, kickoff into v_liga, v_anstoss
    from fixtures where id = p->>'fixture_id';
  if v_liga is null or v_anstoss is null then
    -- Ohne Liga oder Anstoß kein Block: wie bisher einzeln.
    return public.push_live_an_fans(p, 'live_anpfiff', 'Anpfiff', v_paar, 'anpfiff');
  end if;
  v_name := coalesce(public.push_liga_name(v_liga), 'Anpfiff');
  v_basis := format('anpfiff:%s:%s', v_liga, extract(epoch from v_anstoss)::bigint);

  for r in
    select user_id from user_favorites
     where fav_type = 'team'
       and key in (p->>'heim_key', p->>'gast_key')
    union
    select user_id from push_live_abos
     where art = 'verein' and schluessel in (p->>'heim_key', p->>'gast_key')
    union
    select user_id from push_live_abos
     where art = 'liga' and schluessel = v_liga
  loop
    v_key := format('%s:%s', v_basis, r.user_id);

    select * into v_offen from push_auftraege
     where schluessel = v_key and gesendet_at is null
     for update;

    if found then
      -- In den offenen Auftrag eintragen (doppelte Läufe zählen nicht).
      continue when coalesce(v_offen.ziel->'spiele', '[]'::jsonb)
                    ? (p->>'fixture_id');
      v_spiele := coalesce(v_offen.ziel->'spiele', '[]'::jsonb)
                  || to_jsonb(p->>'fixture_id');
      update push_auftraege
         set titel = format('%s · Anpfiff 1. Halbzeit', v_name),
             text = text || ', ' || v_paar,
             ziel = jsonb_build_object('spiele', v_spiele)
       where id = v_offen.id;
      v_anzahl := v_anzahl + 1;
    elsif exists (select 1 from push_auftraege where schluessel = v_key) then
      -- Der Block ist schon raus: Nachzügler einzeln, sofort.
      if public.push_anlegen(
        r.user_id, 'live_anpfiff', 'Anpfiff', v_paar,
        jsonb_build_object('art', 'spiel', 'id', p->>'fixture_id'),
        format('live:%s:anpfiff:%s', p->>'fixture_id', r.user_id))
      then
        v_anzahl := v_anzahl + 1;
      end if;
    elsif public.push_anlegen(
      r.user_id, 'live_anpfiff', 'Anpfiff', v_paar,
      jsonb_build_object('art', 'spiel', 'id', p->>'fixture_id',
                         'spiele', jsonb_build_array(p->>'fixture_id')),
      v_key)
    then
      update push_auftraege
         set nicht_vor = now() + interval '2 minutes'
       where schluessel = v_key and gesendet_at is null;
      v_anzahl := v_anzahl + 1;
    end if;
  end loop;
  return v_anzahl;
end$$;

-- Sind alle Spiele des Blocks (Liga + Anstoßzeit) angepfiffen, werden die
-- gesammelten Aufträge sofort fällig. Gibt die Zahl der freigegebenen zurück.
create or replace function public.push_anpfiff_freigeben(p_fixture text)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_liga    text;
  v_anstoss timestamptz;
  v_n       int;
begin
  select league_id, kickoff into v_liga, v_anstoss
    from fixtures where id = p_fixture;
  if v_liga is null or v_anstoss is null then return 0; end if;

  if exists (
    select 1 from fixtures f
      left join push_live_stand s on s.fixture_id = f.id
     where f.league_id = v_liga and f.kickoff = v_anstoss
       and f.id like 'sportmonks:%'
       and coalesce(s.zustand, 'NS') in ('NS', 'TBA', 'DELAYED', 'POSTPONED_PENDING')
       and f.status is distinct from 'postponed'
       and f.status is distinct from 'cancelled')
  then
    return 0;
  end if;

  update push_auftraege
     set nicht_vor = now()
   where gesendet_at is null
     and schluessel like format('anpfiff:%s:%s:%%', v_liga,
                                extract(epoch from v_anstoss)::bigint)
     and nicht_vor > now();
  get diagnostics v_n = row_count;
  return v_n;
end$$;

revoke all on function public.push_anpfiff_sammeln(jsonb) from public, anon, authenticated;
revoke all on function public.push_anpfiff_freigeben(text) from public, anon, authenticated;
revoke all on function public.push_liga_name(text) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.push_live_abgleich(p jsonb)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_alt     push_live_stand;
  v_zustand text := p->>'zustand';
  v_ids     bigint[];
  v_stand   text;
  v_ende    text[] := array['FT', 'AET', 'FT_PEN'];
  v_anzahl  int := 0;
  e         jsonb;
  v_titel   text;
  v_text    text;
  -- Tore (0157): je Seite ein Stapel gemeldeter Tore, dazu benutzte
  -- Ereignis-IDs und, je Seite, seit wann ein Tor ohne Ereignis wartet.
  v_tore    jsonb;
  v_seite   text;
  v_name    text;
  v_ist     int;
  v_stapel  jsonb;
  v_verw    jsonb;
  v_ev      jsonb;
  v_letzt   jsonb;
  v_init    boolean := false;
  -- 0162: Liga des Spiels (Name oder nur Minute) und Messung.
  v_liga    text;
  v_nur_minute boolean;
  v_stand_neu text;
begin
  if p->>'fixture_id' is null or v_zustand is null then return 0; end if;

  select coalesce(array_agg((x->>'id')::bigint), '{}')
    into v_ids
    from jsonb_array_elements(coalesce(p->'ereignisse', '[]'::jsonb)) x;

  select * into v_alt from push_live_stand
   where fixture_id = p->>'fixture_id' for update;

  if not found then
    insert into push_live_stand (fixture_id, zustand, gemeldet, tore)
    values (p->>'fixture_id', v_zustand, v_ids,
            public.push_live_tore_start(p))
    on conflict (fixture_id) do nothing;
    return 0;
  end if;

  v_stand := format('%s %s:%s %s', p->>'heim',
                    coalesce(p->>'tore_heim', '0'), coalesce(p->>'tore_gast', '0'),
                    p->>'gast');

  -- Anpfiff: aus `NS` (oder einem anderen Vorspiel-Zustand wie `DELAYED`)
  -- direkt in die erste Halbzeit.
  if v_zustand = 'INPLAY_1ST_HALF' and v_alt.zustand <> v_zustand
     and v_alt.zustand not in ('HT', 'INPLAY_2ND_HALF') then
    -- 0170: gleichzeitige Anstöße einer Liga werden gesammelt.
    v_anzahl := v_anzahl + public.push_anpfiff_sammeln(p);
  end if;

  -- **Tore folgen dem Spielstand, nicht der Ereignisliste** (0157,
  -- 31.10.2026, gemeldet an Bayern–Dortmund: „Tor Dortmund, nochmal Tor
  -- Dortmund, Kein Tor Dortmund — da stand es schon 1:0 für Bayern, wofür
  -- keine Nachricht kam"). Sportmonks hatte das Tor gelöscht und unter neuer
  -- ID wieder angelegt (zweite Meldung), und das Bayern-Tor stand schon im
  -- Stand, aber noch nicht in den Ereignissen (keine Meldung). Jetzt:
  -- * steigt der Stand einer Seite → „Tor"; Torschütze und Minute aus dem
  --   ältesten noch nicht benutzten Tor-Ereignis dieser Seite. Fehlt es,
  --   wird bis zu 45 s darauf gewartet, dann ohne Einzelheiten gemeldet.
  -- * sinkt er → „Kein Tor <Verein> (<Minute>.)" für das zuletzt gemeldete.
  -- * ein Tor, das nur mit neuer ID wiederkommt, ändert den Stand nicht.
  -- Die Seite kommt aus dem Stand — auch ein Eigentor landet beim richtigen
  -- Verein.
  select league_id into v_liga from fixtures where id = p->>'fixture_id';
  -- **3. Liga und Frauen-Bundesliga nur mit Minute** (0162, auf Ansage).
  v_nur_minute := coalesce(v_liga in ('liga3', 'frauen_bundesliga'), false);

  v_tore := v_alt.tore;
  if v_tore is null or not (v_tore ? 'heim') then
    -- Altbestand aus 0154 oder leer: still auf den aktuellen Stand setzen.
    v_tore := public.push_live_tore_start(p);
    v_init := true;
  end if;

  if not v_init then
    foreach v_seite in array array['heim', 'gast'] loop
      v_name := p->>v_seite;
      v_ist := coalesce((p->>('tore_' || v_seite))::int, 0);
      v_stapel := coalesce(v_tore->v_seite, '[]'::jsonb);
      v_verw := coalesce(v_tore->'verwendet', '[]'::jsonb);

      -- Neue Tore.
      while v_ist > jsonb_array_length(v_stapel) loop
        -- **Messung** (0162): Wann kam der Stand dieses Tors? Einmal je Tor.
        v_stand_neu := case v_seite
          when 'heim' then format('%s:%s', jsonb_array_length(v_stapel) + 1,
                                  coalesce((p->>'tore_gast')::int, 0))
          else format('%s:%s', coalesce((p->>'tore_heim')::int, 0),
                      jsonb_array_length(v_stapel) + 1) end;
        insert into live_tor_messung (fixture_id, liga, seite, nummer, stand, stand_gesehen)
        values (p->>'fixture_id', v_liga, v_seite, jsonb_array_length(v_stapel) + 1,
                v_stand_neu, now())
        on conflict (fixture_id, seite, nummer, stand) do nothing;
        -- **Neuestes** unbenutztes Tor-Ereignis dieser Seite: Ein Tor, das
        -- die Quelle unter neuer ID wieder anlegt, bleibt als älteres liegen
        -- und darf dem nächsten echten Tor nicht seinen Namen geben. Ein
        -- Eigentor (Zuordnung der Quelle unsicher) nur, wenn sonst keines
        -- passt.
        -- **Zuordnung über den Spielstand am Ereignis** (0161, 06.11.2026,
        -- gemeldet an Dresden–Fürth: 1:0 ohne Torschütze, das 2:0 mit dem
        -- Namen des 1:0, das 3:0 mit dem des 2:0). Die Quelle lieferte das
        -- Ereignis jeweils erst nach dem nächsten Stand; „neuestes
        -- unbenutztes" griff dann zum vorigen Tor. Jedes Tor-Ereignis trägt
        -- den Stand danach (`stand`, „2:0") — das k-te Tor einer Seite bekommt
        -- nur das Ereignis, dessen Zahl dieser Seite k ist. Gilt auch fürs
        -- Eigentor. Ohne Stand an den Ereignissen bleibt die alte Regel.
        select x into v_ev
          from jsonb_array_elements(coalesce(p->'ereignisse', '[]'::jsonb)) x
         where x->>'art' in ('tor', 'elfmeter', 'eigentor')
           and not v_verw ? (x->>'id')
           and coalesce(x->>'stand', '') ~ '^[0-9]+:[0-9]+$'
           and split_part(x->>'stand', ':',
                 case v_seite when 'heim' then 1 else 2 end)::int
               = jsonb_array_length(v_stapel) + 1
         limit 1;
        if v_ev is null and not exists (
          select 1 from jsonb_array_elements(coalesce(p->'ereignisse', '[]'::jsonb)) x
           where x->>'art' in ('tor', 'elfmeter', 'eigentor')
             and coalesce(x->>'stand', '') ~ '^[0-9]+:[0-9]+$') then
          select x into v_ev
            from jsonb_array_elements(coalesce(p->'ereignisse', '[]'::jsonb)) with ordinality t(x, n)
           where x->>'art' in ('tor', 'elfmeter', 'eigentor')
             and not v_verw ? (x->>'id')
           order by (x->>'art' <> 'eigentor' and x->>'team' = v_name) desc,
                    (x->>'art' = 'eigentor') desc,
                    n desc
           limit 1;
          if v_ev is not null and v_ev->>'art' <> 'eigentor'
             and v_ev->>'team' is distinct from v_name then
            v_ev := null;  -- gehört der anderen Seite
          end if;
        end if;

        -- **Torschütze da → sofort, sonst höchstens 60 s warten** (0167,
        -- 15.11.2026, auf Ansage; 0166 wartete pauschal und war ein
        -- Missverständnis). Gemessen 6.–15.11.: Torschütze kommt in der
        -- 2. Liga zu 9/10 nach 52 s, längstens 60 s; 1. Liga 42 s.
        if v_ev is null then
          if v_tore->('wartet_' || v_seite) is null then
            v_tore := v_tore || jsonb_build_object('wartet_' || v_seite, now());
            exit;
          elsif (v_tore->>('wartet_' || v_seite))::timestamptz > now() - interval '60 seconds' then
            exit;
          end if;
        end if;

        -- **Ball statt Wort** (0158, auf Ansage: „Tor statt den Emoji").
        -- Die Seite kommt aus dem Stand, deshalb steht auch beim Eigentor
        -- der Verein, dem es zählt.
        -- Minute vorn, nur der Nachname (0159, auf Ansage):
        -- „⚽ Dortmund (34. Bellingham)".
        v_titel := concat_ws(' ',
          format('⚽ %s', v_name),
          '(' || nullif(concat_ws(', ',
            nullif(concat_ws(' ',
              (v_ev->>'minute') || '.',
              case when v_ev->>'art' = 'eigentor' then 'Eigentor' end,
              case when not v_nur_minute
                   then public.push_nachname(v_ev->>'spieler') end), ''),
            case v_ev->>'art' when 'elfmeter' then 'Elfmeter' end), '') || ')');
        v_anzahl := v_anzahl + public.push_live_an_fans(p, 'live_tore',
          v_titel, v_stand,
          format('tor:%s:%s:%s', v_seite, jsonb_array_length(v_stapel) + 1,
                 coalesce(v_ev->>'id', extract(epoch from now())::bigint::text)));
        update live_tor_messung
           set gemeldet_at = now(), mit_name = (v_ev is not null)
         where fixture_id = p->>'fixture_id' and seite = v_seite
           and nummer = jsonb_array_length(v_stapel) + 1
           and gemeldet_at is null;
        v_stapel := v_stapel || jsonb_build_array(jsonb_build_object(
          'spieler', v_ev->>'spieler', 'minute', v_ev->>'minute',
          'art', v_ev->>'art', 'id', v_ev->>'id'));
        if v_ev is not null then
          v_verw := v_verw || jsonb_build_array(v_ev->>'id');
        end if;
        v_tore := v_tore - ('wartet_' || v_seite);
      end loop;

      -- Aberkannte Tore.
      while v_ist < jsonb_array_length(v_stapel) loop
        v_letzt := v_stapel->-1;
        v_titel := concat_ws(' ',
          format('❌ VAR %s', v_name),
          '(' || nullif((v_letzt->>'minute') || '.', '.') || ')');
        v_anzahl := v_anzahl + public.push_live_an_fans(p, 'live_tore',
          v_titel, v_stand,
          format('kein:%s:%s:%s', v_seite, jsonb_array_length(v_stapel),
                 coalesce(v_letzt->>'id', extract(epoch from now())::bigint::text)));
        v_stapel := v_stapel - (jsonb_array_length(v_stapel) - 1);
        -- Was von dieser Seite noch als Tor-Ereignis herumliegt, ist
        -- überholt (das aberkannte Tor, auch unter neuer ID).
        v_verw := v_verw || coalesce((
          select jsonb_agg(x->>'id')
            from jsonb_array_elements(coalesce(p->'ereignisse', '[]'::jsonb)) x
           where x->>'art' in ('tor', 'elfmeter')
             and x->>'team' = v_name
             and not v_verw ? (x->>'id')), '[]'::jsonb);
      end loop;

      if v_ist = jsonb_array_length(v_stapel) then
        v_tore := v_tore - ('wartet_' || v_seite);
      end if;
      v_tore := v_tore || jsonb_build_object(v_seite, v_stapel, 'verwendet', v_verw);
    end loop;
  end if;

  -- **Messung** (0162): Wann kam der Torschütze? Erstes Auftauchen eines
  -- Tor-Ereignisses mit passendem Stand.
  update live_tor_messung m
     set ereignis_gesehen = now()
   where m.fixture_id = p->>'fixture_id'
     and m.ereignis_gesehen is null
     and exists (
       select 1 from jsonb_array_elements(coalesce(p->'ereignisse', '[]'::jsonb)) x
        where x->>'art' in ('tor', 'elfmeter', 'eigentor')
          and x->>'stand' = m.stand);

  -- Karten bleiben am Ereignis.
  for e in select * from jsonb_array_elements(coalesce(p->'ereignisse', '[]'::jsonb))
  loop
    continue when (e->>'id')::bigint = any (v_alt.gemeldet);
    if e->>'art' in ('rot', 'gelbrot') then
      v_titel := case e->>'art' when 'gelbrot' then 'Gelb-Rot' else 'Rote Karte' end;
      v_text := format('%s%s · %s. · %s', coalesce(e->>'spieler', 'Ein Spieler'),
                       case when e->>'team' is not null
                            then format(' (%s)', e->>'team') else '' end,
                       coalesce(e->>'minute', '?'), v_stand);
      v_anzahl := v_anzahl + public.push_live_an_fans(p, 'live_rote_karten',
        v_titel, v_text, 'e' || (e->>'id'));
    end if;
  end loop;

  if v_zustand = 'HT' and v_alt.zustand <> 'HT' then
    v_anzahl := v_anzahl + public.push_live_an_fans(p, 'live_halbzeit',
      'Halbzeit', v_stand, 'halbzeit');
  end if;

  if v_zustand = any (v_ende) and not (v_alt.zustand = any (v_ende)) then
    v_anzahl := v_anzahl + public.push_live_an_fans(p, 'live_endstand',
      'Abpfiff',
      v_stand || case v_zustand when 'AET' then ' n. V.'
                                when 'FT_PEN' then ' i. E.' else '' end,
      'ende');
  end if;

  update push_live_stand
     set zustand = v_zustand,
         gemeldet = (select coalesce(array_agg(distinct x), '{}')
                       from unnest(v_alt.gemeldet || v_ids) x),
         tore = v_tore,
         torsumme = coalesce((p->>'tore_heim')::int, 0) + coalesce((p->>'tore_gast')::int, 0),
         aktualisiert_at = now()
   where fixture_id = p->>'fixture_id';

  -- 0170: Ist mit diesem Spiel der ganze Anstoß-Block angepfiffen, gehen
  -- die gesammelten Anpfiff-Meldungen sofort raus.
  if v_zustand = 'INPLAY_1ST_HALF' and v_alt.zustand <> v_zustand then
    v_anzahl := v_anzahl + public.push_anpfiff_freigeben(p->>'fixture_id');
  end if;

  -- **Sofort versenden** (0148).
  if v_anzahl > 0 then
    perform public.wache_anstossen('push-versand');
  end if;

  return v_anzahl;
end$function$;

revoke all on function public.push_live_abgleich(jsonb) from public, anon, authenticated;
grant execute on function public.push_live_abgleich(jsonb) to service_role;

-- 0178: Anpfiff-Mitteilung kurz (19.12.2026, auf Ansage: „Die Push-
-- Benachrichtigungen sollen kurz gefasst werden. Bundesliga Anpfiff
-- beinhaltet trotzdem noch alle Partien").
--
-- Dieselbe Form wie Trade, Wochenrückblick und Tipp-Erinnerung (0176):
-- oben die Liga, darunter die Nachricht.
--   ein Spiel:     „Bundesliga" / „Anpfiff · Hamburg – Frankfurt"
--   mehrere:       „Bundesliga" / „Anpfiff · 5 Spiele"   (statt aller Paarungen)
-- Sammeln, Warten und Freigeben (0170) bleiben unverändert.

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
         set titel = v_name,
             text = format('Anpfiff · %s Spiele', jsonb_array_length(v_spiele)),
             ziel = jsonb_build_object('spiele', v_spiele)
       where id = v_offen.id;
      v_anzahl := v_anzahl + 1;
    elsif exists (select 1 from push_auftraege where schluessel = v_key) then
      -- Der Block ist schon raus: Nachzügler einzeln, sofort.
      if public.push_anlegen(
        r.user_id, 'live_anpfiff', v_name, 'Anpfiff · ' || v_paar,
        jsonb_build_object('art', 'spiel', 'id', p->>'fixture_id'),
        format('live:%s:anpfiff:%s', p->>'fixture_id', r.user_id))
      then
        v_anzahl := v_anzahl + 1;
      end if;
    elsif public.push_anlegen(
      r.user_id, 'live_anpfiff', v_name, 'Anpfiff · ' || v_paar,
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

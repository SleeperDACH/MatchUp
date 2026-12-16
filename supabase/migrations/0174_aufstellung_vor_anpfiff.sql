-- **Gemeldete Aufstellung rechtzeitig vor Anpfiff** (12.12.2026, auf Ansage:
-- „30 Minuten vor Anpfiff checken, wie die Aufstellung ist" — im MatchUp
-- steht dann S11, das Bank-Zeichen oder X statt des Strichs).
--
-- Der Vereine melden ihre Elf rund eine Stunde vor Anpfiff. Der bestehende
-- Job `sync-predicted-lineups` läuft alle 30 Minuten — die Meldung käme im
-- schlechtesten Fall eine halbe Stunde zu spät, also genau dann, wenn sie
-- gebraucht wird. Ein zweiter Job ruft dieselbe Function alle 5 Minuten mit
-- `?anpfiff=1`: Sie fragt dann nur Spiele mit Anstoß in den nächsten 75
-- Minuten (bis 10 Minuten danach) und kehrt **ohne Sportmonks-Request** um,
-- wenn keins ansteht. Kosten: ~15 Requests je Anstoßzeit.
--
-- Das Kommando wird aus dem bestehenden Job abgeleitet (URL, Header,
-- Zeitlimit), nicht neu hingeschrieben — siehe 0125.

do $$
declare
  alt text;
  neu text;
begin
  select command into alt from cron.job where jobname = 'sync-predicted-lineups';
  if alt is null then
    raise exception 'Job sync-predicted-lineups fehlt';
  end if;
  neu := replace(
    alt,
    '/functions/v1/sync-predicted-lineups''',
    '/functions/v1/sync-predicted-lineups?anpfiff=1'''
  );
  if neu = alt then
    raise exception 'URL im Job nicht gefunden';
  end if;
  perform cron.unschedule('sync-aufstellung-anpfiff')
    where exists (select 1 from cron.job where jobname = 'sync-aufstellung-anpfiff');
  perform cron.schedule('sync-aufstellung-anpfiff', '*/5 * * * *', neu);
end
$$;

// Ausfaelle: spiegelt Verletzungen und Sperren nach public.player_absences.
//
// Quelle ist `include=sidelined` — im gebuchten Plan enthalten und bis dahin
// ungenutzt. Gemessen ueber die ganze Liga: 18 von 18 Vereinen liefern, 98
// offene Eintraege (94 Verletzungen, 4 Sperren), davon 79 Spieler in unserem
// Pool. Zuordnung ueber `sportmonks:<id>` = players.id.
//
// **Ein Request fuer die ganze Liga**: `/teams/seasons/<id>?include=sidelined`
// gibt alle 18 Vereine samt Ausfallliste zurueck. Die Saison-ID kommt aus der
// Liga selbst, damit hier keine Zahl steht, die zum Saisonwechsel still
// falsch wird.
//
// Aufruf (Cron oder manuell):
//   POST /functions/v1/sync-absences
//   POST … mit Body {"historie":"saison"}: liest zusätzlich alle Spiele der
//   letzten 180 Tage für die Ausfall-Historie nach (einmalig, ~5 Requests).
//
// Ohne JWT erreichbar (--no-verify-jwt), verlangt Header `x-sync-secret`.

import { createClient } from "npm:@supabase/supabase-js@2";

const BASE = "https://api.sportmonks.com/v3";
// Sportmonks-WAF blockt ohne Browser-User-Agent mit 403.
const UA =
  "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 " +
  "(KHTML, like Gecko) Chrome/120 Safari/537.36";
const KEY = Deno.env.get("SPORTMONKS_API_KEY");

// Bundesliga. Fantasy laeuft bewusst nur auf ihr (entschieden Juli 2026).
const LIGA_ID = 82;

async function smGet(pfad: string): Promise<any> {
  const sep = pfad.includes("?") ? "&" : "?";
  const res = await fetch(`${BASE}${pfad}${sep}api_token=${KEY}`, {
    headers: { "User-Agent": UA, Accept: "application/json" },
  });
  if (res.status === 429) throw new Error("Sportmonks-Ratelimit (HTTP 429)");
  if (!res.ok) throw new Error(`Sportmonks HTTP ${res.status} für ${pfad}`);
  return await res.json();
}

Deno.serve(async (req) => {
  const secret = Deno.env.get("SYNC_SECRET");
  if (!secret || req.headers.get("x-sync-secret") !== secret) {
    return new Response("Forbidden", { status: 403 });
  }
  if (!KEY) {
    return new Response("SPORTMONKS_API_KEY nicht gesetzt.", { status: 500 });
  }

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );

  let requests = 0;
  const body = await req.json().catch(() => ({}));
  const voll = body?.historie === "saison";

  // **Ausfall-Historie** (0173, 12.12.2026): Jeder Eintrag, den dieser Lauf
  // sieht — auch abgeschlossene —, landet in `player_absence_history`, die nur
  // ergänzt und nie geleert wird. `player_absences` bleibt die Liste des
  // Jetzt; die Historie beantwortet im Profil „was hatte er, und warum gilt er
  // wieder als fit?".
  type Historie = {
    id: number;
    player_id: string;
    kategorie: string;
    type_id: number | null;
    seit: string | null;
    bis: string | null;
    spiele_verpasst: number | null;
    abgeschlossen: boolean;
    zuletzt_gesehen: string;
  };
  const historie = new Map<number, Historie>();
  const typIds = new Set<number>();
  // deno-lint-ignore no-explicit-any
  const merke = (e: any, pid: number) => {
    if (e?.id == null || pid == null) return;
    const alt = historie.get(e.id);
    historie.set(e.id, {
      id: e.id,
      player_id: `sportmonks:${pid}`,
      kategorie: e.category === "suspended" ? "suspended" : "injury",
      type_id: e.type_id ?? alt?.type_id ?? null,
      seit: e.start_date ?? alt?.seit ?? null,
      bis: e.end_date ?? alt?.bis ?? null,
      spiele_verpasst: e.games_missed ?? alt?.spiele_verpasst ?? null,
      abgeschlossen: Boolean(e.completed) || (alt?.abgeschlossen ?? false),
      zuletzt_gesehen: new Date().toISOString(),
    });
    if (e.type_id != null) typIds.add(e.type_id);
  };

  // 1) Laufende Saison der Liga.
  const liga = await smGet(
    `/football/leagues/${LIGA_ID}?include=currentSeason`,
  );
  requests += 1;
  const saisonId = liga?.data?.currentseason?.id;
  if (!saisonId) {
    return Response.json({ error: "Keine laufende Saison gefunden" }, {
      status: 500,
    });
  }

  // 2) Alle Vereine der Saison samt Ausfallliste — ein Request.
  const teams = await smGet(
    `/football/teams/seasons/${saisonId}?include=sidelined`,
  );
  requests += 1;

  type Zeile = {
    id: number;
    player_id: string;
    kategorie: string;
    type_id: number | null;
    seit: string | null;
    bis: string | null;
    spiele_verpasst: number | null;
    updated_at: string;
  };

  const zeilen: Zeile[] = [];
  const jetzt = new Date().toISOString();

  for (const t of teams?.data ?? []) {
    for (const e of t.sidelined ?? []) {
      merke(e, e.player_id);
      // **Abgeschlossene Ausfaelle sind keine.** `completed` heisst, der
      // Spieler ist wieder da; solche Zeilen gehoeren nicht in eine Liste,
      // die „faellt aus" bedeutet.
      if (e.completed) continue;
      if (e.player_id == null) continue;
      zeilen.push({
        id: e.id,
        player_id: `sportmonks:${e.player_id}`,
        kategorie: e.category === "suspended" ? "suspended" : "injury",
        type_id: e.type_id ?? null,
        seit: e.start_date ?? null,
        bis: e.end_date ?? null,
        spiele_verpasst: e.games_missed ?? null,
        updated_at: jetzt,
      });
      if (e.type_id != null) typIds.add(e.type_id);
    }
  }

  // 2b) **Wer für ein Spiel fehlt, fehlt** (06.11.2026, gemeldet: „bei
  //     Nicolas, dem Torwart von Gladbach, fehlt die Verletzung"). Die
  //     Vereinsliste hatte ihn nicht mehr: Die Quelle setzte seinen Ausfall
  //     auf `completed`, obwohl er bis 09.11. lief und er im Kader fehlte.
  //     Die Ausfallliste **des Spiels** (`fixtures/…?include=sidelined`)
  //     führte ihn weiter. Deshalb zusätzlich die Spiele von vor drei Stunden
  //     bis in vier Tagen: Wer dort steht, gilt bis zum Spieltag als
  //     Ausfall — auch wenn die Vereinsliste ihn schon gesund meldet. Ein
  //     Request je 25 Spiele (meist einer).
  const schonGefunden = new Set(zeilen.map((z) => z.id));
  // Für die Ausfallliste zählen nur Spiele ab vor drei Stunden; die Historie
  // liest zusätzlich die letzten zehn Tage mit (bzw. 180 bei `historie`).
  const abJetzt = Date.now() - 3 * 3600_000;
  const vonZeit = new Date(
    Date.now() - (voll ? 180 : 10) * 86400_000,
  ).toISOString();
  const bisZeit = new Date(Date.now() + 4 * 86400_000).toISOString();
  const { data: spiele } = await supabase
    .from("fixtures")
    .select("id, kickoff")
    .eq("league_id", "bundesliga")
    .like("id", "sportmonks:%")
    .gte("kickoff", vonZeit)
    .lte("kickoff", bisZeit);
  const spielIds = (spiele ?? []).map((f: { id: string }) =>
    f.id.replace("sportmonks:", "")
  );
  const aktuelleSpiele = new Set(
    (spiele ?? [])
      .filter((f: { kickoff: string }) => Date.parse(f.kickoff) >= abJetzt)
      .map((f: { id: string }) => f.id.replace("sportmonks:", "")),
  );
  let ausSpielen = 0;
  for (let i = 0; i < spielIds.length; i += 25) {
    const teil = spielIds.slice(i, i + 25);
    try {
      const res = await smGet(
        `/football/fixtures/multi/${teil.join(",")}?include=sidelined.sideline`,
      );
      requests += 1;
      for (const f of res?.data ?? []) {
        const spieltag = String(f.starting_at ?? "").slice(0, 10) || null;
        for (const s of f.sidelined ?? []) {
          const sl = s.sideline ?? {};
          const pid = s.player_id ?? sl.player_id;
          merke(sl, pid);
          if (!aktuelleSpiele.has(String(f.id))) continue;
          if (pid == null || sl.id == null || schonGefunden.has(sl.id)) {
            continue;
          }
          // Endet der Ausfall laut Quelle vor dem Spiel (oder steht er auf
          // erledigt), gilt er trotzdem bis zum Spieltag.
          const bis = sl.end_date && spieltag && sl.end_date >= spieltag
            ? sl.end_date
            : spieltag;
          zeilen.push({
            id: sl.id,
            player_id: `sportmonks:${pid}`,
            kategorie: sl.category === "suspended" ? "suspended" : "injury",
            type_id: sl.type_id ?? null,
            seit: sl.start_date ?? null,
            bis,
            spiele_verpasst: sl.games_missed ?? null,
            updated_at: jetzt,
          });
          schonGefunden.add(sl.id);
          if (sl.type_id != null) typIds.add(sl.type_id);
          ausSpielen += 1;
        }
      }
    } catch (_) {
      // Die Vereinsliste allein ist der bisherige Stand — kein Abbruch.
    }
  }

  // 3) Nur Spieler, die unser Pool kennt — der Rest ist fuer Fantasy
  //    bedeutungslos und wuerde am Fremdschluessel scheitern.
  const { data: pool } = await supabase.from("players").select("id");
  const bekannt = new Set((pool ?? []).map((p: { id: string }) => p.id));
  const gefiltert = zeilen.filter((z) => bekannt.has(z.player_id));

  // 3b) Historie schreiben — nur ergänzen, deshalb auch bei einer
  //     verdächtigen Antwort unbedenklich.
  const historieZeilen = [...historie.values()].filter((h) =>
    bekannt.has(h.player_id)
  );
  let historieFehler: string | null = null;
  for (let i = 0; i < historieZeilen.length; i += 500) {
    const { error } = await supabase
      .from("player_absence_history")
      .upsert(historieZeilen.slice(i, i + 500), { onConflict: "id" });
    if (error) historieFehler = error.message;
  }

  // 4) Klartext zu neuen Typ-IDs holen. Es gibt keinen Sammelabruf, nur
  //    `/core/types/<id>` — deshalb die Tabelle, die das Ergebnis behaelt.
  const { data: bekannteTypen } = await supabase
    .from("sideline_types")
    .select("id");
  const schonDa = new Set((bekannteTypen ?? []).map((t: { id: number }) => t.id));
  const neueTypen: { id: number; name: string }[] = [];
  for (const id of typIds) {
    if (schonDa.has(id)) continue;
    try {
      const t = await smGet(`/core/types/${id}`);
      requests += 1;
      const name = t?.data?.name;
      if (typeof name === "string") neueTypen.push({ id, name });
    } catch (_) {
      // Ein fehlender Klartext ist kein Grund, den ganzen Lauf abzubrechen —
      // die Anzeige faellt dann auf die Kategorie zurueck.
    }
  }
  if (neueTypen.length > 0) {
    await supabase.from("sideline_types").upsert(neueTypen, {
      onConflict: "id",
    });
  }

  // Die App zeigt nur Deutsch (Migration 0132). Ein Typ ohne `name_de`
  // erscheint dort als „Verletzung"/„Sperre" -- hier wird er gemeldet, damit
  // die Uebersetzung nachgetragen wird.
  const { data: ohneDe } = await supabase
    .from("sideline_types")
    .select("id, name")
    .is("name_de", null)
    .in("id", [...typIds]);

  // 4b) **Eine verdaechtige Antwort loescht nichts** (27.10.2026). Vorher
  //     raeumte ein einziger Fehlschlag der Quelle (Drosselung, Ausfall,
  //     halbe Antwort) die ganze Tabelle leer: `gefiltert` war leer, und der
  //     Zweig unten loeschte jede Zeile — eine Stunde lang galt die ganze Liga
  //     als fit. Jetzt: Kommen weniger als 15 Vereine zurueck oder weniger als
  //     die Haelfte der bisherigen Ausfaelle, wird nur ergaenzt, nicht
  //     geloescht, und die Antwort ist ein Fehler (die Wache aus 0127 sieht
  //     jede Nicht-2xx-Antwort).
  const vereine = (teams?.data ?? []).length;
  const { count: bisher } = await supabase
    .from("player_absences")
    .select("id", { count: "exact", head: true });
  const verdaechtig = vereine < 15 ||
    ((bisher ?? 0) > 20 && gefiltert.length < (bisher ?? 0) / 2);
  if (verdaechtig) {
    if (gefiltert.length > 0) {
      await supabase.from("player_absences").upsert(gefiltert, {
        onConflict: "id",
      });
    }
    return Response.json({
      error: "Antwort der Quelle unvollstaendig — nichts geloescht",
      vereine,
      gefunden: zeilen.length,
      bisher,
      requests,
    }, { status: 502 });
  }

  // 5) Schreiben und Aufraeumen. **Erst upserten, dann loeschen**, damit
  //    zwischen beiden Schritten nie eine leere Liste steht.
  if (gefiltert.length > 0) {
    const { error } = await supabase
      .from("player_absences")
      .upsert(gefiltert, { onConflict: "id" });
    if (error) {
      return Response.json({ error: error.message }, { status: 500 });
    }
  }
  const behalten = gefiltert.map((z) => z.id);
  const del = behalten.length > 0
    ? await supabase.from("player_absences").delete().not(
      "id",
      "in",
      `(${behalten.join(",")})`,
    )
    : await supabase.from("player_absences").delete().gte("id", 0);
  if (del.error) {
    return Response.json({ error: del.error.message }, { status: 500 });
  }

  return Response.json({
    gefunden: zeilen.length,
    imPool: gefiltert.length,
    verletzt: gefiltert.filter((z) => z.kategorie === "injury").length,
    gesperrt: gefiltert.filter((z) => z.kategorie === "suspended").length,
    ausSpielen,
    historie: historieZeilen.length,
    historieFehler,
    neueTypen: neueTypen.length,
    ohneDeutsch: (ohneDe ?? []).map((t: { id: number; name: string }) =>
      `${t.id} ${t.name}`
    ),
    requests,
  });
});

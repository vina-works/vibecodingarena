import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import {
  buildRecapNarrative,
  formatFrenchMonth,
  monthDateRange,
  previousMonth,
  type RecapSourceData,
} from "./narration.ts";
import { renderRecapPdf, sanitizeWinAnsi } from "./pdf.ts";
import {
  CORS_HEADERS,
  createHandler,
  type Deps,
  MESSAGES,
  type MonthlyRecapRow,
  supabaseDeps,
} from "./handler.ts";

// Valeurs fictives de test, sans donnée personnelle réelle.
const recipientId = "11111111-2222-4333-8444-555555555555";
const recipientId2 = "22222222-3333-4444-8555-666666666666";
const callerId = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee";
const orgId = "99999999-8888-4777-8666-555555555555";
const serviceKey = "cle-service-test-recap";
const anonKey = "cle-publique-test-recap";
const cronSecret = "secret-cron-test-recap";
const fixedNow = new Date("2026-12-06T09:00:00.000Z");

// Image PNG valide 1x1 pixel rouge (générée statiquement sans réseau).
const VALID_PNG_1X1 = Uint8Array.from([
  137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0,
  0, 0, 1, 8, 2, 0, 0, 0, 144, 119, 83, 222, 0, 0, 0, 12, 73, 68, 65, 84, 8,
  215, 99, 248, 207, 192, 0, 0, 3, 1, 1, 0, 24, 221, 141, 176, 0, 0, 0, 0, 73,
  69, 78, 68, 174, 66, 96, 130,
]);

function richSourceData(over: Partial<RecapSourceData> = {}): RecapSourceData {
  return {
    careRecipientId: recipientId,
    careRecipientName: "Simone Martin",
    periodMonth: "2026-11",
    circleMemberNames: ["Camille", "Luc", "Claire"],
    activities: [
      {
        id: "act-1",
        title: "Atelier peinture d'automne",
        theme: "Creation",
        location: "Maison de quartier des Lilas",
        startsAt: "2026-11-08T14:00:00.000Z",
        attendance: "venu",
        attendanceNote: "Très joyeuse pendant toute la séance.",
        status: "acceptee",
        photos: ["activity-1/peinture.png"],
      },
      {
        id: "act-2",
        title: "Chorale intergénérationnelle",
        theme: "Musique",
        location: "Salle des fêtes",
        startsAt: "2026-11-18T15:30:00.000Z",
        attendance: "venu",
        attendanceNote: null,
        status: "acceptee",
        photos: [],
      },
      {
        id: "act-3",
        title: "Sortie annulée par la famille",
        theme: "Balade",
        location: "Parc municipal",
        startsAt: "2026-11-22T10:00:00.000Z",
        attendance: null,
        attendanceNote: null,
        status: "refusee",
        photos: ["ignored-photo.png"],
      },
    ],
    journalEntries: [
      {
        id: "jour-1",
        content: "Belle promenade dans le jardin après le goûter.",
        mood: "souriante",
        meal: "a bien déjeuné",
        entryDate: "2026-11-12",
      },
      {
        id: "jour-2",
        content: "A écouté ses disques préférés l'après-midi.",
        mood: "apaisée",
        meal: null,
        entryDate: "2026-11-24",
      },
    ],
    tasks: [
      {
        id: "task-1",
        title: "Renouveler les lunettes",
        type: "rdv",
        status: "fait",
        note: "Rendez-vous passé chez l'opticien du centre.",
        dueAt: "2026-11-10T10:00:00.000Z",
        amount: null,
      },
      {
        id: "task-2",
        title: "Courses de fruits de saison",
        type: "course",
        status: "fait",
        note: "",
        dueAt: "2026-11-15T11:00:00.000Z",
        amount: 24.5,
      },
      {
        id: "task-3",
        title: "Préparer les photos de famille",
        type: "accompagnement",
        status: "a_faire",
        note: "À apporter samedi.",
        dueAt: "2026-11-28T16:00:00.000Z",
        amount: null,
      },
    ],
    ...over,
  };
}

function emptySourceData(over: Partial<RecapSourceData> = {}): RecapSourceData {
  return {
    careRecipientId: recipientId,
    careRecipientName: "Simone Martin",
    periodMonth: "2026-11",
    circleMemberNames: [],
    activities: [],
    journalEntries: [],
    tasks: [],
    ...over,
  };
}

function defaultRow(careRecipientId = recipientId, periodMonth = "2026-11"): MonthlyRecapRow {
  return {
    id: "recap-row-1",
    care_recipient_id: careRecipientId,
    period_month: periodMonth,
    storage_path: `${careRecipientId}/${periodMonth}.pdf`,
    title: `Carnet du mois de novembre 2026 : Simone Martin`,
    summary_stats: {
      activities_count: 2,
      attended_count: 2,
      photos_count: 1,
      journal_entries_count: 2,
      tasks_done_count: 2,
      tasks_total_count: 3,
      circle_members_count: 3,
      top_themes: ["Creation", "Musique"],
    },
    generated_at: fixedNow.toISOString(),
  };
}

type HandlerSpy = {
  authorizedCalls: [string, string][];
  uploads: { path: string; bytes: Uint8Array }[];
  upserts: { careRecipientId: string; periodMonth: string; storagePath: string; title: string }[];
  fetchedPhotos: string[];
};

function makeDeps(over: Partial<Deps> = {}) {
  const spy: HandlerSpy = {
    authorizedCalls: [],
    uploads: [],
    upserts: [],
    fetchedPhotos: [],
  };
  const deps: Deps = {
    callerId: (session) => Promise.resolve(session === "jeton-valide" ? callerId : null),
    isAuthorizedForRecipient: (uid, crId) => {
      spy.authorizedCalls.push([uid, crId]);
      return Promise.resolve(uid === callerId && crId === recipientId);
    },
    listActiveCareRecipients: () => Promise.resolve([recipientId, recipientId2]),
    loadSourceData: (crId, periodMonth) =>
      Promise.resolve(
        crId === recipientId2
          ? emptySourceData({ careRecipientId: recipientId2, careRecipientName: "Paul Durand", periodMonth })
          : richSourceData({ careRecipientId: crId, periodMonth }),
      ),
    fetchPhoto: (path) => {
      spy.fetchedPhotos.push(path);
      return Promise.resolve(VALID_PNG_1X1);
    },
    uploadRecapPdf: (path, bytes) => {
      spy.uploads.push({ path, bytes });
      return Promise.resolve();
    },
    upsertRecapRecord: (record) => {
      spy.upserts.push({
        careRecipientId: record.careRecipientId,
        periodMonth: record.periodMonth,
        storagePath: record.storagePath,
        title: record.title,
      });
      return Promise.resolve(defaultRow(record.careRecipientId, record.periodMonth));
    },
    cronSecret,
    serviceKey,
    now: () => fixedNow,
    ...over,
  };
  return { deps, spy };
}

function post(body: unknown, token: string | null = "jeton-valide"): Request {
  const headers: Record<string, string> = { "content-type": "application/json" };
  if (token) headers.authorization = `Bearer ${token}`;
  return new Request("http://local/generate-monthly-recap", {
    method: "POST",
    headers,
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

async function captureLogs<T>(fn: () => Promise<T>): Promise<{ result: T; logs: string }> {
  const lines: string[] = [];
  const keys = ["error", "log", "warn", "info", "debug"] as const;
  const original = Object.fromEntries(keys.map((k) => [k, console[k]]));
  const record = (...args: unknown[]) => lines.push(args.map(String).join(" "));
  for (const k of keys) console[k] = record;
  try {
    return { result: await fn(), logs: lines.join("\n") };
  } finally {
    Object.assign(console, original);
  }
}

// --- 1. Narration déterministe (sans LLM) -----------------------------------

Deno.test("narration : previousMonth calcule le mois précédent et passe décembre sur l'année d'avant", () => {
  assertEquals(previousMonth(new Date("2026-12-06T09:00:00.000Z")), "2026-11");
  assertEquals(previousMonth(new Date("2026-01-01T06:00:00.000Z")), "2025-12");
});

Deno.test("narration : monthDateRange couvre le mois exact (y compris février et décembre)", () => {
  assertEquals(monthDateRange("2026-11"), {
    startIso: "2026-11-01T00:00:00.000Z",
    endIso: "2026-12-01T00:00:00.000Z",
    startDate: "2026-11-01",
    endDate: "2026-12-01",
  });
  assertEquals(monthDateRange("2024-02").endIso, "2024-03-01T00:00:00.000Z");
  assertEquals(monthDateRange("2026-12").endIso, "2027-01-01T00:00:00.000Z");
  assertEquals(formatFrenchMonth("2026-11"), "novembre 2026");
});

Deno.test("narration : un mois riche produit les compteurs, récits lisibles et exclut les activités refusées", () => {
  const narrative = buildRecapNarrative(richSourceData());

  assert(narrative.title.includes("novembre 2026"));
  assert(narrative.title.includes("Simone Martin"));
  assert(narrative.title.length <= 200);

  assertEquals(narrative.summaryStats.activities_count, 2);
  assertEquals(narrative.summaryStats.attended_count, 2);
  assertEquals(narrative.summaryStats.photos_count, 1);
  assertEquals(narrative.summaryStats.journal_entries_count, 2);
  assertEquals(narrative.summaryStats.tasks_done_count, 2);
  assertEquals(narrative.summaryStats.tasks_total_count, 3);
  assertEquals(narrative.summaryStats.circle_members_count, 3);
  assertEquals(narrative.summaryStats.top_themes, ["Creation", "Musique"]);

  assert(narrative.activitiesParagraph.includes("Atelier peinture d'automne"));
  assert(!narrative.activitiesParagraph.includes("Sortie annulée"));
  assert(narrative.journalParagraph.includes("souriante"));
  assert(narrative.tasksParagraph.includes("2 tâches ont été accomplies"));
  assertEquals(narrative.photoUrls, ["activity-1/peinture.png"]);

  const allText = [
    narrative.title,
    narrative.subtitle,
    narrative.introParagraph,
    narrative.activitiesParagraph,
    narrative.journalParagraph,
    narrative.tasksParagraph,
    narrative.closingParagraph,
  ].join("\n");
  assert(!allText.includes("undefined"));
  assert(!allText.includes("null"));
  assert(!allText.includes("—"));
  assert(!allText.includes("·"));
});

Deno.test("narration : un mois vide reste chaleureux, cohérent et sans accord cassé", () => {
  const narrative = buildRecapNarrative(emptySourceData());

  assertEquals(narrative.summaryStats.activities_count, 0);
  assertEquals(narrative.summaryStats.attended_count, 0);
  assertEquals(narrative.summaryStats.photos_count, 0);
  assertEquals(narrative.summaryStats.journal_entries_count, 0);
  assertEquals(narrative.summaryStats.tasks_done_count, 0);
  assertEquals(narrative.summaryStats.tasks_total_count, 0);
  assertEquals(narrative.photoUrls, []);

  assert(narrative.activitiesParagraph.length > 20);
  assert(narrative.journalParagraph.length > 20);
  assert(narrative.tasksParagraph.length > 20);
  const allText = [
    narrative.introParagraph,
    narrative.activitiesParagraph,
    narrative.journalParagraph,
    narrative.tasksParagraph,
    narrative.closingParagraph,
  ].join("\n");
  assert(!allText.includes("undefined"));
  assert(!allText.includes("NaN"));
  assert(!allText.includes("0 activités ont"));
});

Deno.test("narration : le titre reste borné à 200 caractères même avec un long nom", () => {
  const longName = "Jean-Baptiste ".repeat(20).trim();
  const narrative = buildRecapNarrative(richSourceData({ careRecipientName: longName }));
  assert(narrative.title.length <= 200, `titre trop long : ${narrative.title.length}`);
});

// --- 2. Génération PDF binaire ----------------------------------------------

Deno.test("pdf : sanitizeWinAnsi normalise oe et supprime les caractères non WinAnsi", () => {
  assertEquals(sanitizeWinAnsi("Cœur, Œuvre — été « joie » 😀"), "Coeur, OEuvre - été « joie » ");
});

Deno.test("pdf : renderRecapPdf génère un %PDF- valide pour un mois riche avec photo PNG", async () => {
  const narrative = buildRecapNarrative(richSourceData());
  const bytes = await renderRecapPdf(narrative, [
    { data: VALID_PNG_1X1, caption: "Atelier peinture d'automne" },
  ]);
  const header = new TextDecoder().decode(bytes.slice(0, 5));
  assertEquals(header, "%PDF-");
  assert(bytes.length > 1000);
});

Deno.test("pdf : renderRecapPdf génère un %PDF- valide pour un mois vide et ignore une image corrompue", async () => {
  const narrative = buildRecapNarrative(emptySourceData({
    careRecipientName: "Léa Cœur « Soleil » 😊",
  }));
  const bytes = await renderRecapPdf(narrative, [
    { data: new Uint8Array([1, 2, 3, 4]), caption: "Image cassée" },
  ]);
  const header = new TextDecoder().decode(bytes.slice(0, 5));
  assertEquals(header, "%PDF-");
  assert(bytes.length > 500);
});

// --- 3. Handler HTTP (modes unitaire et batch) ------------------------------

Deno.test("handler : OPTIONS renvoie 204 avec en-têtes CORS et GET renvoie 405", async () => {
  const { deps } = makeDeps();
  const handler = createHandler(deps);

  const preflight = await handler(new Request("http://local/x", { method: "OPTIONS" }));
  assertEquals(preflight.status, 204);
  assertEquals(
    preflight.headers.get("access-control-allow-origin"),
    CORS_HEADERS["access-control-allow-origin"],
  );

  const getRes = await handler(new Request("http://local/x", { method: "GET" }));
  assertEquals(getRes.status, 405);
});

Deno.test("handler : 401 sans jeton Bearer", async () => {
  const { deps, spy } = makeDeps();
  const res = await createHandler(deps)(post({ care_recipient_id: recipientId }, null));
  assertEquals(res.status, 401);
  assertEquals(spy.uploads.length, 0);
});

Deno.test("handler : 400 sur JSON invalide, period_month invalide ou care_recipient_id non UUID", async () => {
  const { deps } = makeDeps();
  const handler = createHandler(deps);

  assertEquals((await handler(post("pas du json"))).status, 400);
  assertEquals((await handler(post({ care_recipient_id: "pas-un-uuid" }))).status, 400);
  assertEquals(
    (await handler(post({ care_recipient_id: recipientId, period_month: "2026-13" }))).status,
    400,
  );
  assertEquals(
    (await handler(post({ care_recipient_id: recipientId, period_month: "2026-00" }))).status,
    400,
  );
});

Deno.test("handler single : 401 si session refusée par Auth", async () => {
  const { deps, spy } = makeDeps();
  const res = await createHandler(deps)(post({ care_recipient_id: recipientId }, "jeton-expire"));
  assertEquals(res.status, 401);
  assertEquals((await res.json()).message, MESSAGES.unauthenticated);
  assertEquals(spy.uploads.length, 0);
});

Deno.test("handler single : 403 si utilisateur authentifié hors cercle et hors EHPAD", async () => {
  const { deps, spy } = makeDeps({
    isAuthorizedForRecipient: () => Promise.resolve(false),
  });
  const res = await createHandler(deps)(
    post({ care_recipient_id: recipientId, period_month: "2026-11" }),
  );
  assertEquals(res.status, 403);
  assertEquals((await res.json()).message, MESSAGES.forbidden);
  assertEquals(spy.uploads.length, 0);
  assertEquals(spy.upserts.length, 0);
});

Deno.test("handler single : 200 génère un PDF valide, uploade dans monthly-recaps et upsert monthly_recaps", async () => {
  const { deps, spy } = makeDeps();
  const { result: res, logs } = await captureLogs(() =>
    createHandler(deps)(post({ care_recipient_id: recipientId, period_month: "2026-11" }))
  );

  assertEquals(res.status, 200);
  const body = await res.json();
  assertEquals(body.recap.storage_path, `${recipientId}/2026-11.pdf`);
  assertEquals(spy.authorizedCalls, [[callerId, recipientId]]);
  assertEquals(spy.uploads.length, 1);
  assertEquals(spy.uploads[0].path, `${recipientId}/2026-11.pdf`);
  assertEquals(new TextDecoder().decode(spy.uploads[0].bytes.slice(0, 5)), "%PDF-");
  assertEquals(spy.upserts.length, 1);
  assertEquals(spy.upserts[0].careRecipientId, recipientId);
  assertEquals(spy.upserts[0].periodMonth, "2026-11");

  // Aucune donnée personnelle ni clé secrète dans les journaux.
  for (const sensitive of ["Simone Martin", "Camille", serviceKey, cronSecret, "jeton-valide"]) {
    assert(!logs.includes(sensitive), `les journaux fuient « ${sensitive} »`);
  }
});

Deno.test("handler batch : 403 si secret cron ou service_role invalide", async () => {
  const { deps, spy } = makeDeps();
  const res = await createHandler(deps)(
    post({ mode: "batch", period_month: "2026-11" }, "mauvais-secret"),
  );
  assertEquals(res.status, 403);
  assertEquals((await res.json()).message, MESSAGES.batchForbidden);
  assertEquals(spy.uploads.length, 0);
  assertEquals(spy.upserts.length, 0);
});

Deno.test("handler batch : 200 avec secret cron génère tous les carnets du mois précédent par défaut", async () => {
  const { deps, spy } = makeDeps();
  const res = await createHandler(deps)(post({ mode: "batch" }, cronSecret));
  assertEquals(res.status, 200);
  const body = await res.json();
  assertEquals(body.period_month, "2026-11");
  assertEquals(body.generated_count, 2);
  assertEquals(body.failed_count, 0);
  assertEquals(spy.uploads.map((u) => u.path), [
    `${recipientId}/2026-11.pdf`,
    `${recipientId2}/2026-11.pdf`,
  ]);
  assertEquals(spy.upserts.length, 2);
});

Deno.test("handler batch : accepte la clé service_role en Bearer", async () => {
  const { deps, spy } = makeDeps();
  const res = await createHandler(deps)(post({ mode: "batch", period_month: "2026-10" }, serviceKey));
  assertEquals(res.status, 200);
  const body = await res.json();
  assertEquals(body.period_month, "2026-10");
  assertEquals(body.generated_count, 2);
  assertEquals(spy.uploads.length, 2);
});

// --- 4. Implémentation HTTP supabaseDeps (sans réseau réel) -----------------

type HttpCall = { url: URL; method: string; headers: Headers; body?: unknown };

function mockSupabase(
  route: (call: HttpCall) => Response,
  now: () => Date = () => fixedNow,
) {
  const calls: HttpCall[] = [];
  const doFetch: typeof fetch = (input, init) => {
    const call: HttpCall = {
      url: new URL(String(input)),
      method: init?.method ?? "GET",
      headers: new Headers(init?.headers),
      body: init?.body instanceof Uint8Array
        ? init.body
        : typeof init?.body === "string"
        ? JSON.parse(init.body)
        : undefined,
    };
    calls.push(call);
    return Promise.resolve(route(call));
  };
  return {
    deps: supabaseDeps({
      supabaseUrl: "http://kong:8000",
      anonKey,
      serviceKey,
      cronSecret,
      fetch: doFetch,
      now,
    }),
    calls,
  };
}

const jsonRes = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });

Deno.test("supabaseDeps : isAuthorizedForRecipient autorise créateur, compte aîné, membre accepté avec accès actif et staff EHPAD, et refuse invité en attente ou structure non EHPAD", async () => {
  // 1. Créateur / compte Aîné avec abonnement actif
  {
    const { deps } = mockSupabase((call) => {
      if (call.url.pathname === "/rest/v1/care_recipients") {
        return jsonRes(200, [{ id: recipientId, created_by: callerId, account_id: null, ehpad_id: null }]);
      }
      if (call.url.pathname === "/rest/v1/subscriptions") {
        return jsonRes(200, [{ status: "active", trial_ends_at: null }]);
      }
      return jsonRes(200, []);
    });
    assertEquals(await deps.isAuthorizedForRecipient(callerId, recipientId), true);
  }

  // 2. Personnel d'un EHPAD hébergeant le résident (hors cercle)
  {
    const { deps } = mockSupabase((call) => {
      if (call.url.pathname === "/rest/v1/care_recipients") {
        return jsonRes(200, [{ id: recipientId, created_by: "other", account_id: null, ehpad_id: orgId }]);
      }
      if (call.url.pathname === "/rest/v1/organization_staff") {
        return jsonRes(200, [{ organization_id: orgId }]);
      }
      if (call.url.pathname === "/rest/v1/organizations") {
        return jsonRes(200, [{ id: orgId }]);
      }
      return jsonRes(200, []);
    });
    assertEquals(await deps.isAuthorizedForRecipient(callerId, recipientId), true);
  }

  // 3. Personnel d'une structure non EHPAD (organizations?type=eq.ehpad vide) -> refusé
  {
    const { deps, calls } = mockSupabase((call) => {
      if (call.url.pathname === "/rest/v1/care_recipients") {
        return jsonRes(200, [{ id: recipientId, created_by: "other", account_id: null, ehpad_id: orgId }]);
      }
      if (call.url.pathname === "/rest/v1/organization_staff") {
        return jsonRes(200, [{ organization_id: orgId }]);
      }
      return jsonRes(200, []);
    });
    assertEquals(await deps.isAuthorizedForRecipient(callerId, recipientId), false);
    const orgCall = calls.find((c) => c.url.pathname === "/rest/v1/organizations");
    assertEquals(orgCall?.url.searchParams.get("type"), "eq.ehpad");
  }

  // 4. Membre en attente (joined_at null -> circle_members filtre joined_at=not.is.null => []) -> refusé
  {
    const { deps, calls } = mockSupabase((call) => {
      if (call.url.pathname === "/rest/v1/care_recipients") {
        return jsonRes(200, [{ id: recipientId, created_by: "other", account_id: null, ehpad_id: null }]);
      }
      if (call.url.pathname === "/rest/v1/circle_members") {
        return jsonRes(200, []);
      }
      return jsonRes(200, []);
    });
    assertEquals(await deps.isAuthorizedForRecipient(callerId, recipientId), false);
    const circleCall = calls.find((c) => c.url.pathname === "/rest/v1/circle_members");
    assertEquals(circleCall?.url.searchParams.get("joined_at"), "not.is.null");
  }
});

Deno.test("supabaseDeps : isAuthorizedForRecipient exige un accès actif pour le cercle et le compte aîné, sans contournement par l'EHPAD", async () => {
  const futureTrial = "2026-12-10T09:00:00.000Z";
  const expiredTrial = "2026-12-05T09:00:00.000Z";

  // 1. Créateur avec essai expiré et abonnement annulé -> refusé
  {
    const { deps } = mockSupabase((call) => {
      if (call.url.pathname === "/rest/v1/care_recipients") {
        return jsonRes(200, [{ id: recipientId, created_by: callerId, account_id: null, ehpad_id: null }]);
      }
      if (call.url.pathname === "/rest/v1/subscriptions") {
        return jsonRes(200, [{ status: "canceled", trial_ends_at: expiredTrial }]);
      }
      return jsonRes(200, []);
    });
    assertEquals(await deps.isAuthorizedForRecipient(callerId, recipientId), false);
  }

  // 2. Compte Aîné sans ligne d'abonnement -> refusé
  {
    const { deps } = mockSupabase((call) => {
      if (call.url.pathname === "/rest/v1/care_recipients") {
        return jsonRes(200, [{ id: recipientId, created_by: "other", account_id: callerId, ehpad_id: null }]);
      }
      return jsonRes(200, []);
    });
    assertEquals(await deps.isAuthorizedForRecipient(callerId, recipientId), false);
  }

  // 3. Membre accepté du cercle avec essai expiré -> refusé
  {
    const { deps } = mockSupabase((call) => {
      if (call.url.pathname === "/rest/v1/care_recipients") {
        return jsonRes(200, [{ id: recipientId, created_by: "other", account_id: null, ehpad_id: null }]);
      }
      if (call.url.pathname === "/rest/v1/circle_members") {
        return jsonRes(200, [{ id: "mem-1" }]);
      }
      if (call.url.pathname === "/rest/v1/subscriptions") {
        return jsonRes(200, [{ status: "past_due", trial_ends_at: expiredTrial }]);
      }
      return jsonRes(200, []);
    });
    assertEquals(await deps.isAuthorizedForRecipient(callerId, recipientId), false);
  }

  // 4. Membre du cercle (ou créateur) qui est aussi staff EHPAD, sans accès actif -> refusé (pas de contournement)
  for (const scenario of ["creator", "account", "circle_member"] as const) {
    const { deps } = mockSupabase((call) => {
      if (call.url.pathname === "/rest/v1/care_recipients") {
        return jsonRes(200, [{
          id: recipientId,
          created_by: scenario === "creator" ? callerId : "other",
          account_id: scenario === "account" ? callerId : null,
          ehpad_id: orgId,
        }]);
      }
      if (call.url.pathname === "/rest/v1/circle_members") {
        return jsonRes(200, scenario === "circle_member" ? [{ id: "mem-1" }] : []);
      }
      if (call.url.pathname === "/rest/v1/organization_staff") {
        return jsonRes(200, [{ organization_id: orgId }]);
      }
      if (call.url.pathname === "/rest/v1/organizations") {
        return jsonRes(200, [{ id: orgId }]);
      }
      if (call.url.pathname === "/rest/v1/subscriptions") {
        return jsonRes(200, [{ status: "canceled", trial_ends_at: expiredTrial }]);
      }
      return jsonRes(200, []);
    });
    assertEquals(await deps.isAuthorizedForRecipient(callerId, recipientId), false);
  }

  // 5. Membre accepté du cercle avec essai encore valide (même si status canceled) -> autorisé
  {
    const { deps } = mockSupabase((call) => {
      if (call.url.pathname === "/rest/v1/care_recipients") {
        return jsonRes(200, [{ id: recipientId, created_by: "other", account_id: null, ehpad_id: null }]);
      }
      if (call.url.pathname === "/rest/v1/circle_members") {
        return jsonRes(200, [{ id: "mem-1" }]);
      }
      if (call.url.pathname === "/rest/v1/subscriptions") {
        return jsonRes(200, [{ status: "canceled", trial_ends_at: futureTrial }]);
      }
      return jsonRes(200, []);
    });
    assertEquals(await deps.isAuthorizedForRecipient(callerId, recipientId), true);
  }

  // 6. Compte Aîné avec statut trialing -> autorisé
  {
    const { deps } = mockSupabase((call) => {
      if (call.url.pathname === "/rest/v1/care_recipients") {
        return jsonRes(200, [{ id: recipientId, created_by: "other", account_id: callerId, ehpad_id: null }]);
      }
      if (call.url.pathname === "/rest/v1/subscriptions") {
        return jsonRes(200, [{ status: "trialing", trial_ends_at: null }]);
      }
      return jsonRes(200, []);
    });
    assertEquals(await deps.isAuthorizedForRecipient(callerId, recipientId), true);
  }

  // 7. Personnel EHPAD hors cercle reste autorisé même avec abonnement expiré
  {
    const { deps } = mockSupabase((call) => {
      if (call.url.pathname === "/rest/v1/care_recipients") {
        return jsonRes(200, [{ id: recipientId, created_by: "other", account_id: null, ehpad_id: orgId }]);
      }
      if (call.url.pathname === "/rest/v1/circle_members") {
        return jsonRes(200, []);
      }
      if (call.url.pathname === "/rest/v1/organization_staff") {
        return jsonRes(200, [{ organization_id: orgId }]);
      }
      if (call.url.pathname === "/rest/v1/organizations") {
        return jsonRes(200, [{ id: orgId }]);
      }
      if (call.url.pathname === "/rest/v1/subscriptions") {
        return jsonRes(200, [{ status: "canceled", trial_ends_at: expiredTrial }]);
      }
      return jsonRes(200, []);
    });
    assertEquals(await deps.isAuthorizedForRecipient(callerId, recipientId), true);
  }

  // 8. Appel HTTP complet via createHandler renvoie 403 si essai expiré
  {
    const { deps } = mockSupabase((call) => {
      if (call.url.pathname === "/auth/v1/user") {
        return jsonRes(200, { id: callerId });
      }
      if (call.url.pathname === "/rest/v1/care_recipients") {
        return jsonRes(200, [{ id: recipientId, created_by: callerId, account_id: null, ehpad_id: null }]);
      }
      if (call.url.pathname === "/rest/v1/subscriptions") {
        return jsonRes(200, [{ status: "canceled", trial_ends_at: expiredTrial }]);
      }
      return jsonRes(200, []);
    });
    const res = await createHandler(deps)(
      post({ care_recipient_id: recipientId, period_month: "2026-11" }),
    );
    assertEquals(res.status, 403);
  }
});

Deno.test("supabaseDeps : uploadRecapPdf et upsertRecapRecord utilisent le bucket privé et on_conflict idempotent", async () => {
  const expected = defaultRow();
  const { deps, calls } = mockSupabase((call) => {
    if (call.url.pathname.startsWith("/storage/v1/object/monthly-recaps/")) {
      return jsonRes(200, { Key: `monthly-recaps/${recipientId}/2026-11.pdf` });
    }
    if (call.url.pathname === "/rest/v1/monthly_recaps") {
      return jsonRes(201, [expected]);
    }
    return jsonRes(200, []);
  });

  await deps.uploadRecapPdf(`${recipientId}/2026-11.pdf`, new Uint8Array([37, 80, 68, 70, 45]));
  const row = await deps.upsertRecapRecord({
    careRecipientId: recipientId,
    periodMonth: "2026-11",
    storagePath: `${recipientId}/2026-11.pdf`,
    title: expected.title,
    summaryStats: expected.summary_stats,
    generatedAt: fixedNow.toISOString(),
  });

  assertEquals(row.id, expected.id);
  const uploadCall = calls.find((c) => c.url.pathname.includes("/storage/v1/object/monthly-recaps/"));
  assertEquals(uploadCall?.method, "POST");
  assertEquals(uploadCall?.headers.get("x-upsert"), "true");
  assertEquals(uploadCall?.headers.get("content-type"), "application/pdf");

  const upsertCall = calls.find((c) => c.url.pathname === "/rest/v1/monthly_recaps");
  assertEquals(upsertCall?.method, "POST");
  assertEquals(upsertCall?.url.searchParams.get("on_conflict"), "care_recipient_id,period_month");
  assert(upsertCall?.headers.get("prefer")?.includes("resolution=merge-duplicates"));
});

Deno.test("supabaseDeps : loadSourceData filtre le mois demandé, exclut les activités annulées et lit les membres acceptés", async () => {
  const { deps, calls } = mockSupabase((call) => {
    if (call.url.pathname === "/rest/v1/care_recipients") {
      return jsonRes(200, [{ id: recipientId, full_name: "Simone Martin" }]);
    }
    if (call.url.pathname === "/rest/v1/circle_members") {
      return jsonRes(200, [{ profile: { display_name: "Camille", full_name: null } }]);
    }
    if (call.url.pathname === "/rest/v1/registrations") {
      const select = call.url.searchParams.get("select") ?? "";
      if (select.includes("is_cancelled")) {
        return jsonRes(400, {
          code: "42703",
          message: "column activities.is_cancelled does not exist",
        });
      }
      if (!select.includes("cancelled_at")) {
        return jsonRes(400, {
          code: "42703",
          message: "select registrations sans cancelled_at",
        });
      }
      return jsonRes(200, [
        {
          id: "reg-in",
          status: "acceptee",
          attendance: "venu",
          attendance_note: "Très contente",
          activity: {
            id: "act-in",
            title: "Chorale",
            theme: "Musique",
            location: "Salle",
            starts_at: "2026-11-12T14:00:00.000Z",
            photos: ["act/1.png"],
            cancelled_at: null,
          },
        },
        {
          id: "reg-cancelled",
          status: "acceptee",
          attendance: null,
          attendance_note: null,
          activity: {
            id: "act-cancel",
            title: "Annulée",
            theme: "Jeux",
            location: "Salle",
            starts_at: "2026-11-15T14:00:00.000Z",
            photos: [],
            cancelled_at: "2026-11-14T10:00:00.000Z",
          },
        },
        {
          id: "reg-other-month",
          status: "acceptee",
          attendance: null,
          attendance_note: null,
          activity: {
            id: "act-dec",
            title: "Décembre",
            theme: "Jeux",
            location: "Salle",
            starts_at: "2026-12-01T00:00:00.000Z",
            photos: [],
            cancelled_at: null,
          },
        },
      ]);
    }
    if (call.url.pathname === "/rest/v1/journal_entries") {
      return jsonRes(200, [
        { id: "j-1", content: "Bonne journée", mood: "joyeuse", meal: null, entry_date: "2026-11-10" },
      ]);
    }
    if (call.url.pathname === "/rest/v1/tasks") {
      return jsonRes(200, [
        {
          id: "t-in",
          title: "Courses",
          type: "course",
          status: "fait",
          note: "OK",
          due_at: "2026-11-20T10:00:00.000Z",
          amount: null,
          created_at: "2026-11-01T10:00:00.000Z",
        },
        {
          id: "t-out",
          title: "Hors mois",
          type: "rdv",
          status: "a_faire",
          note: "",
          due_at: "2026-10-25T10:00:00.000Z",
          amount: null,
          created_at: "2026-10-20T10:00:00.000Z",
        },
      ]);
    }
    return jsonRes(200, []);
  });

  const data = await deps.loadSourceData(recipientId, "2026-11");
  assert(data !== null);
  assertEquals(data.circleMemberNames, ["Camille"]);
  assertEquals(data.activities.map((a) => a.id), ["act-in"]);
  assert(!data.activities.some((a) => a.id === "act-cancel"));
  assertEquals(data.journalEntries.map((j) => j.id), ["j-1"]);
  assertEquals(data.tasks.map((t) => t.id), ["t-in"]);

  const membersCall = calls.find((c) => c.url.pathname === "/rest/v1/circle_members");
  assertEquals(membersCall?.url.searchParams.get("joined_at"), "not.is.null");

  const registrationsCall = calls.find((c) => c.url.pathname === "/rest/v1/registrations");
  const regSelect = registrationsCall?.url.searchParams.get("select") ?? "";
  assert(regSelect.includes("cancelled_at"));
  assert(!regSelect.includes("is_cancelled"));
});

Deno.test("supabaseDeps : fetchPhoto n'accepte que activity-photos/<uuid>/<fichier> ou l'URL storage du projet et bloque traversée et SSRF", async () => {
  const activityUuid = "8a0c6f0e-3b7d-4c1a-9f2e-1d2c3b4a5f60";
  const seenCalls: { url: string; headers: Headers }[] = [];
  const deps = supabaseDeps({
    supabaseUrl: "http://kong:8000",
    anonKey,
    serviceKey,
    fetch: (input, init) => {
      seenCalls.push({ url: String(input), headers: new Headers(init?.headers) });
      return Promise.resolve(new Response(VALID_PNG_1X1, { status: 200 }));
    },
  });

  // Chemins malveillants, encodés, transversaux ou SSRF : aucune requête sortante.
  const rejectedInputs = [
    "",
    "../secret.png",
    `${activityUuid}\\..\\secret.png`,
    `%2e%2e/profile-photos/${activityUuid}/photo.jpg`,
    `activity-photos/${activityUuid}/../secret.png`,
    `/${activityUuid}/photo.png`,
    "activity-photos/org-1/photo.png",
    `${activityUuid}/sous-dossier/photo.png`,
    `${activityUuid}/photo.png?token=1`,
    "https://10.0.0.12:8443/interne.png",
    "https://cdn.example.org/img.png",
    "http://insecure.local/img.png",
    `http://kong:8000/storage/v1/object/profile-photos/${activityUuid}/photo.jpg`,
    `http://user@kong:8000/storage/v1/object/public/activity-photos/${activityUuid}/photo.png`,
    "data:image/png;base64,AAAA",
  ];
  for (const bad of rejectedInputs) {
    assertEquals(await deps.fetchPhoto(bad), null, `devrait refuser : ${bad}`);
  }
  assertEquals(seenCalls.length, 0);

  const expectedUrl = `http://kong:8000/storage/v1/object/activity-photos/${activityUuid}/photo.png`;

  // 1. Chemin relatif <activity_id>/<filename>
  const relBytes = await deps.fetchPhoto(`${activityUuid}/photo.png`);
  assertEquals(relBytes?.length, VALID_PNG_1X1.length);
  assertEquals(seenCalls[0].url, expectedUrl);
  assertEquals(seenCalls[0].headers.get("apikey"), serviceKey);
  assertEquals(seenCalls[0].headers.get("authorization"), `Bearer ${serviceKey}`);

  // 2. Chemin préfixé activity-photos/<activity_id>/<filename>
  const prefixedBytes = await deps.fetchPhoto(`activity-photos/${activityUuid}/photo.png`);
  assertEquals(prefixedBytes?.length, VALID_PNG_1X1.length);
  assertEquals(seenCalls[1].url, expectedUrl);

  // 3. URL publique du même hôte (stockée par getPublicUrl dans activities.photos)
  const publicUrlBytes = await deps.fetchPhoto(
    `http://kong:8000/storage/v1/object/public/activity-photos/${activityUuid}/photo.png`,
  );
  assertEquals(publicUrlBytes?.length, VALID_PNG_1X1.length);
  assertEquals(seenCalls[2].url, expectedUrl);
  assertEquals(seenCalls[2].headers.get("authorization"), `Bearer ${serviceKey}`);

  // 4. URL object privée du même hôte
  const objectUrlBytes = await deps.fetchPhoto(expectedUrl);
  assertEquals(objectUrlBytes?.length, VALID_PNG_1X1.length);
  assertEquals(seenCalls[3].url, expectedUrl);
});

Deno.test("supabaseDeps : fetchPhoto relit une URL publique enregistrée par l'app, même si son hôte n'est pas celui de la fonction", async () => {
  const activityUuid = "8a0c6f0e-3b7d-4c1a-9f2e-1d2c3b4a5f60";
  const seenUrls: string[] = [];
  // La fonction voit Kong (SUPABASE_URL interne) ; getPublicUrl() a enregistré l'adresse publique de l'app.
  const deps = supabaseDeps({
    supabaseUrl: "http://kong:8000",
    anonKey,
    serviceKey,
    fetch: (input) => {
      seenUrls.push(String(input));
      return Promise.resolve(new Response(VALID_PNG_1X1, { status: 200 }));
    },
  });
  const expectedUrl = `http://kong:8000/storage/v1/object/activity-photos/${activityUuid}/1733480000000_photo.png`;

  for (
    const stored of [
      `https://partenaire.tenkko.fr/storage/v1/object/public/activity-photos/${activityUuid}/1733480000000_photo.png`,
      `http://127.0.0.1:54421/storage/v1/object/public/activity-photos/${activityUuid}/1733480000000_photo.png`,
      // Un hôte inattendu n'est jamais contacté : l'URL finale est reconstruite sur la base du projet.
      `https://autre.example.org/storage/v1/object/public/activity-photos/${activityUuid}/1733480000000_photo.png`,
    ]
  ) {
    seenUrls.length = 0;
    const bytes = await deps.fetchPhoto(stored);
    assertEquals(bytes?.length, VALID_PNG_1X1.length, stored);
    assertEquals(seenUrls, [expectedUrl], stored);
  }

  // Le chemin reste contrôlé : un autre bucket ou un autre chemin d'un hôte public est refusé.
  seenUrls.length = 0;
  for (
    const bad of [
      `https://partenaire.tenkko.fr/storage/v1/object/public/profile-photos/${activityUuid}/photo.png`,
      `https://partenaire.tenkko.fr/rest/v1/care_recipients?select=*`,
      `https://partenaire.tenkko.fr/storage/v1/object/public/activity-photos/${activityUuid}/sous/photo.png`,
    ]
  ) {
    assertEquals(await deps.fetchPhoto(bad), null, bad);
  }
  assertEquals(seenUrls.length, 0);
});

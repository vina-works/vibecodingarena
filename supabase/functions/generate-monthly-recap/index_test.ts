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

function mockSupabase(route: (call: HttpCall) => Response) {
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
    }),
    calls,
  };
}

const jsonRes = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });

Deno.test("supabaseDeps : isAuthorizedForRecipient autorise créateur, compte aîné, membre accepté et staff EHPAD, et refuse invité en attente ou structure non EHPAD", async () => {
  // 1. Créateur / compte Aîné
  {
    const { deps } = mockSupabase((call) => {
      if (call.url.pathname === "/rest/v1/care_recipients") {
        return jsonRes(200, [{ id: recipientId, created_by: callerId, account_id: null, ehpad_id: null }]);
      }
      return jsonRes(200, []);
    });
    assertEquals(await deps.isAuthorizedForRecipient(callerId, recipientId), true);
  }

  // 2. Personnel d'un EHPAD hébergeant le résident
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
          message: "column activities.cancelled_at does not exist",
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

Deno.test("supabaseDeps : fetchPhoto lit activity-photos ou https et bloque traversée / schémas non https", async () => {
  const seenUrls: string[] = [];
  const deps = supabaseDeps({
    supabaseUrl: "http://kong:8000",
    anonKey,
    serviceKey,
    fetch: (input) => {
      seenUrls.push(String(input));
      return Promise.resolve(new Response(VALID_PNG_1X1, { status: 200 }));
    },
  });

  assertEquals(await deps.fetchPhoto("../secret.png"), null);
  assertEquals(await deps.fetchPhoto("http://insecure.local/img.png"), null);
  assertEquals(await deps.fetchPhoto("data:image/png;base64,AAAA"), null);
  assertEquals(seenUrls.length, 0);

  const storageBytes = await deps.fetchPhoto("activity-photos/org-1/photo.png");
  assertEquals(storageBytes?.length, VALID_PNG_1X1.length);
  assertEquals(seenUrls[0], "http://kong:8000/storage/v1/object/activity-photos/org-1/photo.png");

  const httpsBytes = await deps.fetchPhoto("https://cdn.example.org/img.png");
  assertEquals(httpsBytes?.length, VALID_PNG_1X1.length);
  assertEquals(seenUrls[1], "https://cdn.example.org/img.png");
});

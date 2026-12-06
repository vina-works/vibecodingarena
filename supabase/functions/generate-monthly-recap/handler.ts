// Edge Function `generate-monthly-recap` (#225, PDF-02).
// Génère le PDF souvenir mensuel (Carnet du mois) de façon déterministe sans
// LLM, l'enregistre dans le bucket privé `monthly-recaps` et met à jour
// `public.monthly_recaps` avec la clé service.
//
// Deux modes d'appel :
// - `single` (par défaut) : appel authentifié d'un membre du cercle accepté, du
//   compte Aîné lié ou du personnel EHPAD hébergeant le résident ;
// - `batch` : appel planifié (`pg_cron`) authentifié par `MONTHLY_RECAP_CRON_SECRET`
//   ou `SUPABASE_SERVICE_ROLE_KEY`.

import {
  buildRecapNarrative,
  monthDateRange,
  previousMonth,
  type RecapActivity,
  type RecapJournalEntry,
  type RecapSourceData,
  type RecapTask,
  type SummaryStats,
} from "./narration.ts";
import { type EmbeddedPhoto, renderRecapPdf } from "./pdf.ts";

export const CORS_HEADERS: Record<string, string> = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
};

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const PERIOD_MONTH_RE = /^[0-9]{4}-(0[1-9]|1[0-2])$/;
const MAX_EMBEDDED_PHOTOS = 4;
const MAX_PHOTO_BYTES = 2 * 1024 * 1024;

export const MESSAGES = {
  method: "Cette adresse n'accepte que les demandes POST.",
  unauthenticated: "Connecte-toi pour générer le Carnet du mois.",
  malformed: "La demande est mal formée.",
  careRecipient: "Choisis une personne aidée valide.",
  periodMonth: "Le mois demandé doit être au format AAAA-MM.",
  forbidden: "Tu n'as pas accès au Carnet du mois de cette personne.",
  batchForbidden: "Autorisation invalide pour la génération planifiée.",
  notFound: "Cette personne aidée est introuvable.",
  unavailable: "Impossible de vérifier ton accès pour le moment. Réessaie dans un instant.",
  failed: "La génération du Carnet du mois a échoué. Réessaie dans un instant.",
} as const;

export type MonthlyRecapRow = {
  id: string;
  care_recipient_id: string;
  period_month: string;
  storage_path: string;
  title: string;
  summary_stats: SummaryStats;
  generated_at: string;
};

export type BatchResultItem = {
  careRecipientId: string;
  status: "generated" | "failed";
  storagePath?: string;
};

export type Deps = {
  callerId: (session: string) => Promise<string | null>;
  isAuthorizedForRecipient: (callerId: string, careRecipientId: string) => Promise<boolean>;
  listActiveCareRecipients: () => Promise<string[]>;
  loadSourceData: (careRecipientId: string, periodMonth: string) => Promise<RecapSourceData | null>;
  fetchPhoto: (urlOrPath: string) => Promise<Uint8Array | null>;
  uploadRecapPdf: (storagePath: string, bytes: Uint8Array) => Promise<void>;
  upsertRecapRecord: (record: {
    careRecipientId: string;
    periodMonth: string;
    storagePath: string;
    title: string;
    summaryStats: SummaryStats;
    generatedAt: string;
  }) => Promise<MonthlyRecapRow>;
  cronSecret?: string;
  serviceKey: string;
  now?: () => Date;
};

class HttpError extends Error {
  constructor(readonly status: number, message: string) {
    super(message);
  }
}

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS_HEADERS,
      "content-type": "application/json; charset=utf-8",
    },
  });
}

function bearerToken(req: Request): string | null {
  const match = /^Bearer\s+(\S+)$/i.exec(req.headers.get("authorization") ?? "");
  return match ? match[1] : null;
}

function constantTimeEquals(a: string, b: string): boolean {
  const encA = new TextEncoder().encode(a);
  const encB = new TextEncoder().encode(b);
  if (encA.length !== encB.length) return false;
  let diff = 0;
  for (let i = 0; i < encA.length; i++) {
    diff |= encA[i] ^ encB[i];
  }
  return diff === 0;
}

function isBatchTokenValid(token: string, deps: Deps): boolean {
  const candidates = [deps.serviceKey, deps.cronSecret].filter(
    (s): s is string => typeof s === "string" && s.length > 0,
  );
  return candidates.some((expected) => constantTimeEquals(token, expected));
}

async function generateOneRecap(
  deps: Deps,
  careRecipientId: string,
  periodMonth: string,
  generatedAt: string,
): Promise<MonthlyRecapRow | null> {
  const source = await deps.loadSourceData(careRecipientId, periodMonth);
  if (!source) return null;

  const narrative = buildRecapNarrative(source);
  const photos: EmbeddedPhoto[] = [];
  for (const photoPath of narrative.photoUrls.slice(0, MAX_EMBEDDED_PHOTOS)) {
    const bytes = await deps.fetchPhoto(photoPath);
    if (bytes && bytes.length > 0) {
      photos.push({ data: bytes });
    }
  }

  const pdfBytes = await renderRecapPdf(narrative, photos);
  const storagePath = `${careRecipientId}/${periodMonth}.pdf`;
  await deps.uploadRecapPdf(storagePath, pdfBytes);

  return await deps.upsertRecapRecord({
    careRecipientId,
    periodMonth,
    storagePath,
    title: narrative.title,
    summaryStats: narrative.summaryStats,
    generatedAt,
  });
}

export function createHandler(deps: Deps) {
  const now = deps.now ?? (() => new Date());

  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    try {
      if (req.method !== "POST") throw new HttpError(405, MESSAGES.method);

      const token = bearerToken(req);
      if (!token) throw new HttpError(401, MESSAGES.unauthenticated);

      let body: unknown;
      try {
        body = await req.json();
      } catch {
        throw new HttpError(400, MESSAGES.malformed);
      }
      if (typeof body !== "object" || body === null || Array.isArray(body)) {
        throw new HttpError(400, MESSAGES.malformed);
      }

      const payload = body as Record<string, unknown>;
      const mode = payload.mode === undefined ? "single" : payload.mode;
      if (mode !== "single" && mode !== "batch") {
        throw new HttpError(400, MESSAGES.malformed);
      }

      const rawMonth = payload.period_month;
      let periodMonth: string;
      if (rawMonth === undefined || rawMonth === null || rawMonth === "") {
        periodMonth = previousMonth(now());
      } else if (typeof rawMonth === "string" && PERIOD_MONTH_RE.test(rawMonth)) {
        periodMonth = rawMonth;
      } else {
        throw new HttpError(400, MESSAGES.periodMonth);
      }

      const generatedAt = now().toISOString();

      if (mode === "batch") {
        if (!isBatchTokenValid(token, deps)) {
          throw new HttpError(403, MESSAGES.batchForbidden);
        }

        const recipientIds = await deps.listActiveCareRecipients();
        const results: BatchResultItem[] = [];
        let generatedCount = 0;
        let failedCount = 0;

        for (const id of recipientIds) {
          try {
            const row = await generateOneRecap(deps, id, periodMonth, generatedAt);
            if (row) {
              generatedCount++;
              results.push({
                careRecipientId: id,
                status: "generated",
                storagePath: row.storage_path,
              });
            } else {
              failedCount++;
              results.push({ careRecipientId: id, status: "failed" });
            }
          } catch {
            // Jamais de nom ou de contenu dans les journaux : uniquement l'UUID technique.
            console.error(`generate-monthly-recap : échec batch pour ${id}`);
            failedCount++;
            results.push({ careRecipientId: id, status: "failed" });
          }
        }

        return json(200, {
          period_month: periodMonth,
          generated_count: generatedCount,
          failed_count: failedCount,
          results,
        });
      }

      // Mode unitaire authentifié
      const careRecipientId = payload.care_recipient_id;
      if (typeof careRecipientId !== "string" || !UUID_RE.test(careRecipientId)) {
        throw new HttpError(400, MESSAGES.careRecipient);
      }

      let uid: string | null;
      try {
        uid = await deps.callerId(token);
      } catch {
        console.error("generate-monthly-recap : l'Auth ne répond pas");
        throw new HttpError(502, MESSAGES.unavailable);
      }
      if (!uid) throw new HttpError(401, MESSAGES.unauthenticated);

      let authorized: boolean;
      try {
        authorized = await deps.isAuthorizedForRecipient(uid, careRecipientId);
      } catch {
        console.error("generate-monthly-recap : vérification d'accès impossible");
        throw new HttpError(502, MESSAGES.unavailable);
      }
      if (!authorized) throw new HttpError(403, MESSAGES.forbidden);

      let row: MonthlyRecapRow | null;
      try {
        row = await generateOneRecap(deps, careRecipientId, periodMonth, generatedAt);
      } catch {
        console.error(`generate-monthly-recap : génération en échec pour ${careRecipientId}`);
        throw new HttpError(500, MESSAGES.failed);
      }
      if (!row) throw new HttpError(404, MESSAGES.notFound);

      return json(200, { recap: row });
    } catch (err) {
      if (err instanceof HttpError) return json(err.status, { message: err.message });
      console.error("generate-monthly-recap : erreur inattendue");
      return json(500, { message: MESSAGES.failed });
    }
  };
}

export type SupabaseConfig = {
  supabaseUrl: string;
  anonKey: string;
  serviceKey: string;
  cronSecret?: string;
  fetch?: typeof fetch;
  now?: () => Date;
};

type SubscriptionRow = {
  status?: string | null;
  trial_ends_at?: string | null;
};

function hasControlChar(value: string): boolean {
  for (let i = 0; i < value.length; i++) {
    const code = value.charCodeAt(i);
    if (code <= 0x1f || code === 0x7f) return true;
  }
  return false;
}

function resolveActivityPhotoUrl(base: string, urlOrPath: string): string | null {
  const clean = urlOrPath.trim();
  if (
    !clean ||
    clean.includes("%") ||
    clean.includes("..") ||
    clean.includes("\\") ||
    clean.includes("?") ||
    clean.includes("#") ||
    hasControlChar(clean)
  ) {
    return null;
  }

  let baseUrl: URL;
  try {
    baseUrl = new URL(base);
  } catch {
    return null;
  }
  if (baseUrl.protocol !== "https:" && baseUrl.protocol !== "http:") {
    return null;
  }

  const basePath = baseUrl.pathname.replace(/\/+$/, "");
  const publicPrefix = `${basePath}/storage/v1/object/public/activity-photos/`;
  const objectPrefix = `${basePath}/storage/v1/object/activity-photos/`;

  let relativePath: string;
  if (/^[a-z][a-z0-9+.-]*:/i.test(clean)) {
    let parsed: URL;
    try {
      parsed = new URL(clean);
    } catch {
      return null;
    }
    if (parsed.protocol !== "https:" && parsed.protocol !== "http:") {
      return null;
    }
    if (parsed.username !== "" || parsed.password !== "") {
      return null;
    }
    // L'origine saisie n'est pas contrôlée : getPublicUrl() enregistre l'adresse
    // publique de l'app, alors que la fonction voit Kong (SUPABASE_URL interne).
    // L'URL finale est reconstruite sur `base` : l'hôte enregistré n'est jamais
    // contacté, seul le chemin compte.
    const prefix = [
      publicPrefix,
      objectPrefix,
      "/storage/v1/object/public/activity-photos/",
      "/storage/v1/object/activity-photos/",
    ].find((candidate) => parsed.pathname.startsWith(candidate));
    if (!prefix) return null;
    relativePath = parsed.pathname.slice(prefix.length);
  } else {
    if (clean.startsWith("/")) {
      return null;
    }
    relativePath = clean.startsWith("activity-photos/")
      ? clean.slice("activity-photos/".length)
      : clean;
  }

  const parts = relativePath.split("/");
  if (parts.length !== 2) return null;
  const [activityId, filename] = parts;
  if (!UUID_RE.test(activityId)) return null;
  if (!filename || filename === "." || filename === "..") return null;

  const finalUrl = new URL(`${objectPrefix}${activityId}/${filename}`, baseUrl.origin);
  if (
    finalUrl.origin !== baseUrl.origin ||
    !finalUrl.pathname.startsWith(objectPrefix)
  ) {
    return null;
  }
  return finalUrl.toString();
}

type RecipientRow = {
  id: string;
  full_name?: string | null;
  created_by?: string | null;
  account_id?: string | null;
  ehpad_id?: string | null;
};

type CircleMemberRow = {
  id?: string;
  profile?: { display_name?: string | null; full_name?: string | null } | null;
};

type RegistrationRow = {
  id: string;
  status: "proposee" | "acceptee" | "refusee";
  attendance: "venu" | "pas_venu" | null;
  attendance_note: string | null;
  activity: {
    id: string;
    title: string;
    theme: string;
    location: string;
    starts_at: string;
    photos?: string[] | null;
    cancelled_at?: string | null;
  } | null;
};

type JournalRow = {
  id: string;
  content: string;
  mood: string | null;
  meal: string | null;
  entry_date: string;
};

type TaskRow = {
  id: string;
  title: string;
  type: "rdv" | "course" | "depense" | "accompagnement";
  status: "a_faire" | "en_attente" | "pris_en_charge" | "fait";
  note: string | null;
  due_at: string | null;
  amount: number | null;
  created_at: string;
};

export function supabaseDeps(config: SupabaseConfig): Deps {
  const doFetch = config.fetch ?? fetch;
  const now = config.now ?? (() => new Date());
  const base = config.supabaseUrl.replace(/\/+$/, "");
  const serviceHeaders = {
    apikey: config.serviceKey,
    authorization: `Bearer ${config.serviceKey}`,
  };

  async function restGet<T>(pathAndQuery: string): Promise<T[]> {
    const res = await doFetch(`${base}/rest/v1/${pathAndQuery}`, { headers: serviceHeaders });
    if (!res.ok) throw new Error(`rest ${res.status}`);
    return await res.json() as T[];
  }

  async function hasActiveAccess(careRecipientId: string): Promise<boolean> {
    const rows = await restGet<SubscriptionRow>(
      `subscriptions?${new URLSearchParams({
        care_recipient_id: `eq.${careRecipientId}`,
        select: "status,trial_ends_at",
      })}`,
    );
    const sub = rows[0];
    if (!sub) return false;
    const trialMs = sub.trial_ends_at ? Date.parse(sub.trial_ends_at) : Number.NaN;
    const trialActive = !Number.isNaN(trialMs) && trialMs > now().getTime();
    return trialActive || sub.status === "active" || sub.status === "trialing";
  }

  return {
    cronSecret: config.cronSecret,
    serviceKey: config.serviceKey,
    now: config.now,

    async callerId(session) {
      const res = await doFetch(`${base}/auth/v1/user`, {
        headers: { apikey: config.anonKey, authorization: `Bearer ${session}` },
      });
      if (res.status === 401 || res.status === 403) return null;
      if (!res.ok) throw new Error(`auth/v1/user : ${res.status}`);
      const user = await res.json() as { id?: unknown };
      return typeof user.id === "string" ? user.id : null;
    },

    async isAuthorizedForRecipient(uid, careRecipientId) {
      const recipients = await restGet<RecipientRow>(
        `care_recipients?${new URLSearchParams({
          id: `eq.${careRecipientId}`,
          select: "id,created_by,account_id,ehpad_id",
        })}`,
      );
      const recipient = recipients[0];
      if (!recipient) return false;

      // Le cercle (créateur, membre accepté) et le compte Aîné lié exigent un
      // accès actif (aligné sur monthly_recaps_require_active_access), avant
      // la porte EHPAD pour qu'un membre du cercle ne la contourne pas.
      if (recipient.created_by === uid || recipient.account_id === uid) {
        return await hasActiveAccess(careRecipientId);
      }

      const members = await restGet<CircleMemberRow>(
        `circle_members?${new URLSearchParams({
          care_recipient_id: `eq.${careRecipientId}`,
          profile_id: `eq.${uid}`,
          joined_at: "not.is.null",
          select: "id",
        })}`,
      );
      if (members.length > 0) {
        return await hasActiveAccess(careRecipientId);
      }

      // Personnel d'un EHPAD qui héberge la personne aidée (hors cercle).
      if (recipient.ehpad_id) {
        const staffRows = await restGet<{ organization_id: string }>(
          `organization_staff?${new URLSearchParams({
            profile_id: `eq.${uid}`,
            organization_id: `eq.${recipient.ehpad_id}`,
            select: "organization_id",
          })}`,
        );
        if (staffRows.length > 0) {
          const ehpadRows = await restGet<{ id: string }>(
            `organizations?${new URLSearchParams({
              id: `eq.${recipient.ehpad_id}`,
              type: "eq.ehpad",
              select: "id",
            })}`,
          );
          if (ehpadRows.length > 0) return true;
        }
      }

      return false;
    },

    async listActiveCareRecipients() {
      const rows = await restGet<{ id: string }>("care_recipients?select=id");
      return rows.map((r) => r.id);
    },

    async loadSourceData(careRecipientId, periodMonth) {
      const recipients = await restGet<RecipientRow>(
        `care_recipients?${new URLSearchParams({
          id: `eq.${careRecipientId}`,
          select: "id,full_name",
        })}`,
      );
      const recipient = recipients[0];
      if (!recipient) return null;

      const { startIso, endIso, startDate, endDate } = monthDateRange(periodMonth);

      const [memberRows, registrationRows, journalRows, taskRows] = await Promise.all([
        restGet<CircleMemberRow>(
          `circle_members?${new URLSearchParams({
            care_recipient_id: `eq.${careRecipientId}`,
            joined_at: "not.is.null",
            select: "profile:profiles(display_name,full_name)",
          })}`,
        ),
        restGet<RegistrationRow>(
          `registrations?${new URLSearchParams({
            care_recipient_id: `eq.${careRecipientId}`,
            select: "id,status,attendance,attendance_note," +
              "activity:activities(id,title,theme,location,starts_at,photos,cancelled_at)",
          })}`,
        ),
        restGet<JournalRow>(
          `journal_entries?${new URLSearchParams({
            care_recipient_id: `eq.${careRecipientId}`,
            and: `(entry_date.gte.${startDate},entry_date.lt.${endDate})`,
            order: "entry_date.asc",
            select: "id,content,mood,meal,entry_date",
          })}`,
        ),
        restGet<TaskRow>(
          `tasks?${new URLSearchParams({
            care_recipient_id: `eq.${careRecipientId}`,
            select: "id,title,type,status,note,due_at,amount,created_at",
          })}`,
        ),
      ]);

      const startMs = Date.parse(startIso);
      const endMs = Date.parse(endIso);

      const activities: RecapActivity[] = [];
      for (const reg of registrationRows) {
        const act = reg.activity;
        if (!act || act.cancelled_at) continue;
        const startsMs = Date.parse(act.starts_at);
        if (Number.isNaN(startsMs) || startsMs < startMs || startsMs >= endMs) continue;
        activities.push({
          id: act.id,
          title: act.title,
          theme: act.theme,
          location: act.location,
          startsAt: act.starts_at,
          attendance: reg.attendance,
          attendanceNote: reg.attendance_note,
          status: reg.status,
          photos: Array.isArray(act.photos) ? act.photos : [],
        });
      }

      const journalEntries: RecapJournalEntry[] = journalRows.map((row) => ({
        id: row.id,
        content: row.content,
        mood: row.mood,
        meal: row.meal,
        entryDate: row.entry_date,
      }));

      const tasks: RecapTask[] = [];
      for (const task of taskRows) {
        const refMs = Date.parse(task.due_at ?? task.created_at);
        if (Number.isNaN(refMs) || refMs < startMs || refMs >= endMs) continue;
        tasks.push({
          id: task.id,
          title: task.title,
          type: task.type,
          status: task.status,
          note: task.note ?? "",
          dueAt: task.due_at,
          amount: task.amount,
        });
      }

      const circleMemberNames = memberRows
        .map((m) => m.profile?.display_name ?? m.profile?.full_name ?? "")
        .filter(Boolean);

      return {
        careRecipientId,
        careRecipientName: recipient.full_name ?? "ton proche",
        periodMonth,
        circleMemberNames,
        activities,
        journalEntries,
        tasks,
      };
    },

    async fetchPhoto(urlOrPath) {
      try {
        const targetUrl = resolveActivityPhotoUrl(base, urlOrPath);
        if (!targetUrl) return null;
        const res = await doFetch(targetUrl, {
          headers: serviceHeaders,
          redirect: "error",
        });
        if (!res.ok) return null;
        const bytes = new Uint8Array(await res.arrayBuffer());
        if (bytes.length === 0 || bytes.length > MAX_PHOTO_BYTES) return null;
        return bytes;
      } catch {
        return null;
      }
    },

    async uploadRecapPdf(storagePath, bytes) {
      const cleanPath = storagePath.replace(/^\/+/, "");
      const res = await doFetch(`${base}/storage/v1/object/monthly-recaps/${cleanPath}`, {
        method: "POST",
        headers: {
          ...serviceHeaders,
          "content-type": "application/pdf",
          "x-upsert": "true",
        },
        body: bytes as BodyInit,
      });
      if (!res.ok) throw new Error(`storage monthly-recaps : ${res.status}`);
    },

    async upsertRecapRecord(record) {
      const query = new URLSearchParams({
        on_conflict: "care_recipient_id,period_month",
      });
      const res = await doFetch(`${base}/rest/v1/monthly_recaps?${query}`, {
        method: "POST",
        headers: {
          ...serviceHeaders,
          "content-type": "application/json",
          prefer: "resolution=merge-duplicates,return=representation",
        },
        body: JSON.stringify({
          care_recipient_id: record.careRecipientId,
          period_month: record.periodMonth,
          storage_path: record.storagePath,
          title: record.title,
          summary_stats: record.summaryStats,
          generated_at: record.generatedAt,
        }),
      });
      if (!res.ok) throw new Error(`monthly_recaps upsert : ${res.status}`);
      const rows = await res.json() as MonthlyRecapRow[];
      if (!rows[0]) throw new Error("monthly_recaps upsert vide");
      return rows[0];
    },
  };
}

// Logique de `stripe-webhook` (#258) : la seule voie qui écrit l'état de
// l'abonnement dans `subscriptions`, avec la clé secrète. Stripe appelle cette
// adresse sans jeton Supabase : l'authentification, c'est la signature de
// l'événement, vérifiée sur le corps brut avant toute lecture.
//
// Idempotence sans identifiant d'événement stocké : l'événement ne sert qu'à
// savoir QUEL abonnement a bougé. On relit son état chez Stripe et on écrit des
// valeurs absolues. Un événement rejoué, ou reçu dans le désordre, relit le même
// état et écrit les mêmes valeurs. On ne dépend pas non plus de la forme du
// corps de l'événement, qui change d'une version de l'API Stripe à l'autre.
// Les journaux ne contiennent jamais de clé, de corps ni d'identifiant Stripe.

export type SubscriptionState = {
  id: string;
  customerId: string;
  status: string;
  /** Métadonnée posée par `create-checkout-session`, null si absente. */
  careRecipientId: string | null;
  /** Secondes depuis 1970, null si Stripe n'en donne pas. */
  currentPeriodEnd: number | null;
};

/** Ce que le webhook lit de la ligne de `subscriptions`. */
export type Row = {
  careRecipientId: string;
  customerId: string | null;
  subscriptionId: string | null;
  status: string | null;
};

export type Values = {
  customerId: string;
  subscriptionId: string;
  status: string;
  currentPeriodEnd: string | null;
};

export type Deps = {
  /** `STRIPE_WEBHOOK_SECRET`, vide si absent. */
  webhookSecret: string;
  /** null quand `STRIPE_SECRET_KEY` manque. */
  stripe: { retrieveSubscription: (id: string) => Promise<SubscriptionState> } | null;
  findRow: (by: { careRecipientId: string } | { customerId: string }) => Promise<Row | null>;
  /**
   * Écrit les valeurs seulement si la ligne porte encore `previousSubscriptionId`
   * (compare-and-swap). Rend false si la ligne a changé entre-temps.
   */
  saveSubscription: (
    careRecipientId: string,
    previousSubscriptionId: string | null,
    values: Values,
    now: Date,
  ) => Promise<boolean>;
  now?: () => Date;
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const TOLERANCE_SECONDS = 300;
export const MAX_BODY_BYTES = 64 * 1024;
// Les valeurs que la contrainte de `subscriptions.status` accepte.
const KNOWN_STATUSES = new Set([
  "incomplete",
  "incomplete_expired",
  "trialing",
  "active",
  "past_due",
  "canceled",
  "unpaid",
  "paused",
]);
// Un abonnement encore en vie chez Stripe : un autre ne le remplace pas.
const LIVE_STATUSES = new Set(["active", "trialing", "past_due", "unpaid", "paused"]);

export const MESSAGES = {
  method: "Cette adresse n'accepte que les demandes POST.",
  badSignature: "La signature de l'événement n'est pas valable.",
  malformed: "L'événement est mal formé.",
  payloadTooLarge: "La demande est trop volumineuse.",
  notConfigured: "Le webhook Stripe n'est pas encore configuré.",
  failed: "L'événement n'a pas pu être traité. Stripe réessaiera.",
} as const;

/** Erreur de l'API Stripe : seulement le statut HTTP, jamais le corps de la réponse. */
export class StripeHttpError extends Error {
  constructor(readonly status: number) {
    super(`stripe subscriptions : ${status}`);
  }
}

class HttpError extends Error {
  constructor(readonly status: number, message: string) {
    super(message);
  }
}

export function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
    },
  });
}

async function readBodyWithLimit(req: Request, maxBytes: number): Promise<string> {
  const contentLength = req.headers.get("content-length");
  if (contentLength !== null) {
    const declared = Number(contentLength);
    if (Number.isFinite(declared) && declared > maxBytes) {
      throw new HttpError(413, MESSAGES.payloadTooLarge);
    }
  }
  if (!req.body) return "";
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxBytes) {
        await reader.cancel();
        throw new HttpError(413, MESSAGES.payloadTooLarge);
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  const merged = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    merged.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return new TextDecoder().decode(merged);
}

function hexToBytes(text: string): Uint8Array<ArrayBuffer> | null {
  if (!/^(?:[0-9a-f]{2})+$/i.test(text)) return null;
  return new Uint8Array(text.match(/../g)!.map((h) => parseInt(h, 16)));
}

/**
 * Vérifie l'en-tête `Stripe-Signature` (`t=<secondes>,v1=<hex>,...`) : HMAC
 * SHA-256 de `<t>.<corps brut>`, comparé en temps constant (`subtle.verify`),
 * horodatage à cinq minutes près. Plusieurs `v1` coexistent pendant la rotation
 * d'un secret : un seul valide suffit.
 */
export async function verifySignature(
  rawBody: string,
  header: string | null,
  secret: string,
  now: Date,
): Promise<boolean> {
  if (!header || !secret) return false;
  const parts = header.split(",").map((p) => p.trim().split("=") as [string, string]);
  const timestamp = parts.find(([k]) => k === "t")?.[1] ?? "";
  if (!/^\d{1,12}$/.test(timestamp)) return false;
  if (Math.abs(now.getTime() / 1000 - Number(timestamp)) > TOLERANCE_SECONDS) return false;
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["verify"],
  );
  const payload = new TextEncoder().encode(`${timestamp}.${rawBody}`);
  for (const [name, value] of parts) {
    if (name !== "v1") continue;
    const signature = hexToBytes(value ?? "");
    if (signature && await crypto.subtle.verify("HMAC", key, signature, payload)) return true;
  }
  return false;
}

type StripeEvent = { type?: unknown; data?: { object?: Record<string, unknown> } };

/** Identifiant (chaîne) ou objet développé `{ id }`. */
function idOf(value: unknown): string | null {
  if (typeof value === "string" && value) return value;
  const id = (value as { id?: unknown } | null)?.id;
  return typeof id === "string" && id ? id : null;
}

/** Quel abonnement l'événement concerne, et la personne aidée qu'il indique éventuellement. */
function target(event: StripeEvent): { subscriptionId: string | null; hint: string | null } {
  const object = event.data?.object ?? {};
  switch (event.type) {
    case "checkout.session.completed": {
      const hint = typeof object.client_reference_id === "string" ? object.client_reference_id : null;
      return { subscriptionId: object.mode === "subscription" ? idOf(object.subscription) : null, hint };
    }
    case "customer.subscription.updated":
    case "customer.subscription.deleted":
      return { subscriptionId: idOf(object), hint: null };
    case "invoice.payment_failed": {
      // L'ancienne forme porte `subscription`, les versions récentes `parent.subscription_details`.
      const parent = object.parent as { subscription_details?: { subscription?: unknown } } | undefined;
      return {
        subscriptionId: idOf(object.subscription) ?? idOf(parent?.subscription_details?.subscription),
        hint: null,
      };
    }
    default:
      return { subscriptionId: null, hint: null };
  }
}

export function createHandler(deps: Deps) {
  const now = deps.now ?? (() => new Date());
  return async (req: Request): Promise<Response> => {
    try {
      if (req.method !== "POST") throw new HttpError(405, MESSAGES.method);
      const stripe = deps.stripe;
      if (!deps.webhookSecret || !stripe) {
        console.error("stripe-webhook : Stripe non configuré");
        throw new HttpError(503, MESSAGES.notConfigured);
      }

      // Corps brut : la signature porte sur les octets reçus, pas sur du JSON reformaté.
      const raw = await readBodyWithLimit(req, MAX_BODY_BYTES);
      if (!await verifySignature(raw, req.headers.get("stripe-signature"), deps.webhookSecret, now())) {
        console.error("stripe-webhook : signature refusée");
        throw new HttpError(400, MESSAGES.badSignature);
      }
      let event: StripeEvent;
      try {
        event = JSON.parse(raw);
      } catch {
        throw new HttpError(400, MESSAGES.malformed);
      }

      const { subscriptionId, hint } = target(event);
      // Autre type d'événement, ou facture sans abonnement : rien à faire, Stripe est acquitté.
      if (!subscriptionId) return json(200, { received: true });

      try {
        await apply(deps, stripe, subscriptionId, hint, now());
      } catch (e) {
        if (e instanceof HttpError) throw e;
        if (e instanceof StripeHttpError && e.status === 404) {
          // Un abonnement que Stripe ne connaît pas : un réessai n'y changerait rien.
          console.error("stripe-webhook : abonnement inconnu de Stripe, ignoré (404)");
          return json(200, { received: true });
        }
        // Le statut seulement : l'erreur brute d'un `fetch` cite l'adresse, donc l'identifiant.
        const detail = e instanceof StripeHttpError ? ` (${e.message})` : "";
        console.error(`stripe-webhook : traitement impossible${detail}`);
        throw new HttpError(500, MESSAGES.failed);
      }
      return json(200, { received: true });
    } catch (e) {
      if (e instanceof HttpError) return json(e.status, { error: e.message });
      console.error("stripe-webhook : erreur inattendue");
      return json(500, { error: MESSAGES.failed });
    }
  };
}

async function apply(
  deps: Deps,
  stripe: NonNullable<Deps["stripe"]>,
  subscriptionId: string,
  hint: string | null,
  now: Date,
): Promise<void> {
  const state = await stripe.retrieveSubscription(subscriptionId);
  if (!KNOWN_STATUSES.has(state.status)) {
    // Un statut hors de la contrainte de la table ferait échouer l'écriture à chaque réessai.
    console.error("stripe-webhook : statut d'abonnement inconnu, ignoré");
    return;
  }

  // Ordre : la métadonnée posée par notre Checkout, l'indice de la session, puis le client Stripe.
  let row: Row | null = null;
  for (const id of [state.careRecipientId, hint]) {
    if (id && UUID.test(id)) row = await deps.findRow({ careRecipientId: id });
    if (row) break;
  }
  row ??= await deps.findRow({ customerId: state.customerId });
  if (!row) {
    // Rien ne permet de rattacher cet abonnement : un réessai n'y changerait rien.
    console.error("stripe-webhook : personne aidée introuvable pour l'abonnement");
    return;
  }

  // Un second abonnement ne prend pas la place d'un abonnement encore en vie : il
  // l'orphelinerait alors qu'il facture toujours. Mais la base peut retarder (le
  // `deleted` de l'ancien n'est pas encore passé) : on demande à Stripe si
  // l'ancien est vraiment en vie avant d'ignorer le nouveau.
  if (
    row.subscriptionId && row.subscriptionId !== state.id && row.status &&
    LIVE_STATUSES.has(row.status) && await isLiveAtStripe(stripe, row.subscriptionId)
  ) {
    console.error("stripe-webhook : un autre abonnement est déjà actif, événement ignoré");
    return;
  }

  const values: Values = {
    customerId: state.customerId,
    subscriptionId: state.id,
    status: state.status,
    currentPeriodEnd: state.currentPeriodEnd === null
      ? null
      : new Date(state.currentPeriodEnd * 1000).toISOString(),
  };
  if (await deps.saveSubscription(row.careRecipientId, row.subscriptionId, values, now)) return;

  // La ligne a changé entre la lecture et l'écriture. Si c'est le même abonnement (un
  // autre événement l'a écrit juste avant), on réécrit par-dessus : mêmes valeurs
  // absolues. Sinon Stripe réessaiera et le webhook relira.
  const current = await deps.findRow({ careRecipientId: row.careRecipientId });
  if (
    current?.subscriptionId === state.id &&
    await deps.saveSubscription(row.careRecipientId, state.id, values, now)
  ) return;
  throw new Error("subscriptions : la ligne a changé");
}

/** Vrai si Stripe tient l'abonnement pour vivant ; un abonnement qu'il ne connaît plus ne l'est pas. */
async function isLiveAtStripe(
  stripe: NonNullable<Deps["stripe"]>,
  subscriptionId: string,
): Promise<boolean> {
  try {
    return LIVE_STATUSES.has((await stripe.retrieveSubscription(subscriptionId)).status);
  } catch (e) {
    if (e instanceof StripeHttpError && e.status === 404) return false;
    throw e;
  }
}

const STRIPE_API = "https://api.stripe.com/v1";

/** Relit un abonnement par l'API Stripe, sans SDK. */
export function stripeSubscriptions(secretKey: string, doFetch: typeof fetch = fetch) {
  return {
    async retrieveSubscription(id: string): Promise<SubscriptionState> {
      const res = await doFetch(`${STRIPE_API}/subscriptions/${encodeURIComponent(id)}`, {
        headers: { authorization: `Bearer ${secretKey}` },
        redirect: "error",
        signal: AbortSignal.timeout(15_000),
      });
      // Jamais le corps de la réponse : Stripe y cite parfois des données du client.
      if (!res.ok) throw new StripeHttpError(res.status);
      const data = await res.json() as {
        id?: unknown;
        customer?: unknown;
        status?: unknown;
        metadata?: { care_recipient_id?: unknown } | null;
        current_period_end?: unknown;
        items?: { data?: { current_period_end?: unknown }[] };
      };
      const customerId = idOf(data.customer);
      if (typeof data.id !== "string" || !customerId || typeof data.status !== "string") {
        throw new Error("stripe subscriptions : réponse incomplète");
      }
      // Récemment, la période est portée par les lignes de l'abonnement, plus par l'abonnement.
      const end = data.current_period_end ?? data.items?.data?.[0]?.current_period_end;
      const careRecipientId = data.metadata?.care_recipient_id;
      return {
        id: data.id,
        customerId,
        status: data.status,
        careRecipientId: typeof careRecipientId === "string" ? careRecipientId : null,
        currentPeriodEnd: typeof end === "number" ? end : null,
      };
    },
  };
}

export type Config = { supabaseUrl: string; serviceKey: string; fetch?: typeof fetch };

type DbRow = {
  care_recipient_id: string;
  stripe_customer_id: string | null;
  stripe_subscription_id: string | null;
  status: string | null;
};

function stripTrailingSlashes(value: string): string {
  let end = value.length;
  while (end > 0 && value[end - 1] === "/") end--;
  return value.slice(0, end);
}

/** Lecture et écriture de `subscriptions` par PostgREST, avec la clé secrète. */
export function supabaseDeps(config: Config): Pick<Deps, "findRow" | "saveSubscription"> {
  const doFetch = config.fetch ?? fetch;
  const base = stripTrailingSlashes(config.supabaseUrl);
  const service = { apikey: config.serviceKey, authorization: `Bearer ${config.serviceKey}` };

  return {
    async findRow(by) {
      const query = new URLSearchParams({
        select: "care_recipient_id,stripe_customer_id,stripe_subscription_id,status",
      });
      if ("careRecipientId" in by) query.set("care_recipient_id", `eq.${by.careRecipientId}`);
      else query.set("stripe_customer_id", `eq.${by.customerId}`);
      const res = await doFetch(`${base}/rest/v1/subscriptions?${query}`, {
        headers: service,
        redirect: "error",
      });
      if (!res.ok) throw new Error(`subscriptions : ${res.status}`);
      const row = (await res.json() as DbRow[])?.[0];
      return row
        ? {
          careRecipientId: row.care_recipient_id,
          customerId: row.stripe_customer_id,
          subscriptionId: row.stripe_subscription_id,
          status: row.status,
        }
        : null;
    },

    async saveSubscription(careRecipientId, previousSubscriptionId, values, now) {
      const query = new URLSearchParams({
        care_recipient_id: `eq.${careRecipientId}`,
        stripe_subscription_id: previousSubscriptionId === null
          ? "is.null"
          : `eq.${previousSubscriptionId}`,
      });
      const res = await doFetch(`${base}/rest/v1/subscriptions?${query}`, {
        method: "PATCH",
        headers: { ...service, "content-type": "application/json", prefer: "return=representation" },
        redirect: "error",
        body: JSON.stringify({
          stripe_customer_id: values.customerId,
          stripe_subscription_id: values.subscriptionId,
          status: values.status,
          current_period_end: values.currentPeriodEnd,
          updated_at: now.toISOString(),
        }),
      });
      if (!res.ok) throw new Error(`subscriptions : ${res.status}`);
      const rows = await res.json();
      return Array.isArray(rows) && rows.length > 0;
    },
  };
}

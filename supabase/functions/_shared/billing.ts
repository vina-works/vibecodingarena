// Logique commune à `create-checkout-session` et `create-billing-portal`
// (#258) : l'aidant principal d'une personne aidée ouvre le paiement sur
// Stripe Checkout, ou le portail client Stripe, dans le navigateur. Jamais
// d'achat dans l'app. Le client Stripe parle à l'API de Stripe par `fetch`,
// sans SDK : rien à télécharger au démarrage de l'edge runtime, et un faux
// `fetch` suffit aux tests. Les journaux ne contiennent jamais de clé, de
// réponse de Stripe ni d'identifiant : seulement des statuts.
//
// Contrat : `POST { care_recipient_id }` avec le jeton de l'appelant, réponse
// `200 { url }`, ou `{ error }` (une phrase en français) avec 400, 401, 403,
// 404, 405, 409, 413, 500, 502 ou 503.

export type Subscription = { customerId: string | null; status: string | null };

export type CheckoutParams = {
  customerId: string;
  priceId: string;
  careRecipientId: string;
  successUrl: string;
  cancelUrl: string;
};

export type PortalParams = { customerId: string; returnUrl: string };

export type StripeApi = {
  /** Crée le client Stripe d'une personne aidée et rend son identifiant. */
  createCustomer: (careRecipientId: string) => Promise<string>;
  /**
   * Dit si Stripe connaît déjà un abonnement en vie pour ce client. Le webhook
   * n'a peut-être pas encore écrit son statut en base : Stripe est la référence.
   */
  hasLiveSubscription: (customerId: string) => Promise<boolean>;
  /** Ouvre une session d'abonnement et rend l'adresse de la page de paiement. */
  createCheckoutSession: (params: CheckoutParams) => Promise<string>;
  /** Ouvre une session du portail client et rend son adresse. */
  createPortalSession: (params: PortalParams) => Promise<string>;
};

export type Deps = {
  /** Identifiant du compte qui porte ce jeton, ou null s'il est refusé. */
  callerId: (token: string) => Promise<string | null>;
  /**
   * Dit si l'appelant est aidant principal accepté de la personne aidée. Lu
   * avec SON jeton : c'est la RLS qui répond.
   */
  isPrincipal: (token: string, callerId: string, careRecipientId: string) => Promise<boolean>;
  /** Ligne de `subscriptions` de la personne aidée (clé secrète), ou null. */
  findSubscription: (careRecipientId: string) => Promise<Subscription | null>;
  /**
   * Remplit `stripe_customer_id` seulement s'il est encore vide, et rend le
   * client Stripe qui reste enregistré : le nôtre, ou celui qu'une demande
   * simultanée a posé avant nous.
   */
  saveCustomerId: (careRecipientId: string, customerId: string) => Promise<string>;
  /** null quand `STRIPE_SECRET_KEY` manque. */
  stripe: StripeApi | null;
  /** `STRIPE_PRICE_ID` : le prix vient d'ici, jamais de l'appelant. Vide si absent. */
  priceId: string;
  siteUrl: string;
};

export const DEFAULT_SITE_URL = "https://vca.tenkko.fr";
export const MAX_BODY_BYTES = 8 * 1024;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
// Un abonnement encore en vie chez Stripe : on le gère par le portail, on n'en
// ouvre pas un second. `incomplete` (paiement abandonné), `canceled` et
// `incomplete_expired` laissent rouvrir un Checkout.
const LIVE_STATUSES = new Set(["active", "trialing", "past_due", "unpaid", "paused"]);

export const MESSAGES = {
  method: "Cette adresse n'accepte que les demandes POST.",
  unauthenticated: "Connecte-toi pour gérer l'abonnement.",
  malformed: "Choisis la personne aidée avant de gérer son abonnement.",
  payloadTooLarge: "La demande est trop volumineuse.",
  forbidden: "Seul l'aidant principal peut gérer l'abonnement de cette personne.",
  noSubscription: "Aucun abonnement à gérer pour cette personne.",
  alreadySubscribed: "Un abonnement est déjà en cours pour cette personne. Gère-le depuis le portail.",
  unavailable: "Impossible de vérifier l'abonnement. Réessaie dans un instant.",
  notConfigured: "Le paiement n'est pas encore disponible. Réessaie plus tard.",
  stripeFailed: "Le paiement n'a pas pu s'ouvrir. Réessaie dans un instant.",
} as const;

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

function bearerToken(req: Request): string | null {
  const match = /^Bearer\s+(\S+)$/i.exec(req.headers.get("authorization") ?? "");
  return match ? match[1] : null;
}

/**
 * Le chemin et le statut d'une erreur de `stripeApi` (« stripe /customers : 401 »),
 * pour distinguer dans les journaux une clé refusée (401) d'un portail non
 * configuré (400). Tout autre message est tu : il pourrait citer une donnée.
 */
function failureDetail(e: unknown): string {
  const message = e instanceof Error ? e.message : "";
  return /^stripe \/[a-z_/]+ : \d{3}$/.test(message) ? ` (${message})` : "";
}

function stripTrailingSlashes(value: string): string {
  let end = value.length;
  while (end > 0 && value[end - 1] === "/") end--;
  return value.slice(0, end);
}

export function createBillingHandler(kind: "checkout" | "portal", deps: Deps) {
  const name = kind === "checkout" ? "create-checkout-session" : "create-billing-portal";
  const site = stripTrailingSlashes(deps.siteUrl);
  return async (req: Request): Promise<Response> => {
    try {
      if (req.method !== "POST") throw new HttpError(405, MESSAGES.method);

      const token = bearerToken(req);
      if (!token) throw new HttpError(401, MESSAGES.unauthenticated);
      let callerId: string | null;
      try {
        callerId = await deps.callerId(token);
      } catch {
        console.error(`${name} : l'Auth ne répond pas`);
        throw new HttpError(502, MESSAGES.unavailable);
      }
      if (!callerId) throw new HttpError(401, MESSAGES.unauthenticated);

      const raw = await readBodyWithLimit(req, MAX_BODY_BYTES);
      let body: unknown;
      try {
        body = JSON.parse(raw);
      } catch {
        throw new HttpError(400, MESSAGES.malformed);
      }
      const careRecipientId = (body as { care_recipient_id?: unknown } | null)?.care_recipient_id;
      if (typeof careRecipientId !== "string" || !UUID.test(careRecipientId)) {
        throw new HttpError(400, MESSAGES.malformed);
      }

      let subscription: Subscription | null;
      try {
        if (!await deps.isPrincipal(token, callerId, careRecipientId)) {
          throw new HttpError(403, MESSAGES.forbidden);
        }
        subscription = await deps.findSubscription(careRecipientId);
      } catch (e) {
        if (e instanceof HttpError) throw e;
        console.error(`${name} : lecture en base impossible`);
        throw new HttpError(502, MESSAGES.unavailable);
      }

      // Après le contrôle d'accès : un tiers reçoit 403 que le paiement soit configuré ou non.
      const stripe = deps.stripe;
      if (!stripe || (kind === "checkout" && !deps.priceId)) {
        console.error(`${name} : Stripe non configuré`);
        throw new HttpError(503, MESSAGES.notConfigured);
      }
      if (!subscription) throw new HttpError(404, MESSAGES.noSubscription);

      if (kind === "portal") {
        if (!subscription.customerId) throw new HttpError(404, MESSAGES.noSubscription);
        const customerId = subscription.customerId;
        try {
          const url = await stripe.createPortalSession({ customerId, returnUrl: `${site}/abonnement` });
          return json(200, { url });
        } catch (e) {
          console.error(`${name} : Stripe a refusé la demande${failureDetail(e)}`);
          throw new HttpError(502, MESSAGES.stripeFailed);
        }
      }

      if (subscription.status && LIVE_STATUSES.has(subscription.status)) {
        throw new HttpError(409, MESSAGES.alreadySubscribed);
      }
      let customerId = subscription.customerId;
      try {
        if (customerId) {
          // Le statut en base peut retarder sur Stripe (webhook pas encore reçu) :
          // sans cette question, un second clic ouvrirait un second paiement.
          if (await stripe.hasLiveSubscription(customerId)) {
            throw new HttpError(409, MESSAGES.alreadySubscribed);
          }
        } else {
          // Deux demandes simultanées créent chacune un client Stripe ; un seul est
          // enregistré, l'autre reste sans abonnement, sans conséquence.
          customerId = await deps.saveCustomerId(careRecipientId, await stripe.createCustomer(careRecipientId));
        }
        const url = await stripe.createCheckoutSession({
          customerId,
          priceId: deps.priceId,
          careRecipientId,
          successUrl: `${site}/abonnement?retour=ok`,
          cancelUrl: `${site}/abonnement?retour=annule`,
        });
        return json(200, { url });
      } catch (e) {
        if (e instanceof HttpError) throw e;
        console.error(`${name} : le paiement n'a pas pu s'ouvrir${failureDetail(e)}`);
        throw new HttpError(502, MESSAGES.stripeFailed);
      }
    } catch (e) {
      if (e instanceof HttpError) return json(e.status, { error: e.message });
      console.error(`${name} : erreur inattendue`);
      return json(500, { error: MESSAGES.unavailable });
    }
  };
}

const STRIPE_API = "https://api.stripe.com/v1";

/** Client de l'API Stripe : des formulaires POST, sans SDK. */
export function stripeApi(secretKey: string, doFetch: typeof fetch = fetch): StripeApi {
  async function call(
    path: string,
    init: { method: string; body?: URLSearchParams; query?: URLSearchParams },
  ): Promise<Record<string, unknown>> {
    const headers: Record<string, string> = { authorization: `Bearer ${secretKey}` };
    if (init.body) headers["content-type"] = "application/x-www-form-urlencoded";
    const res = await doFetch(`${STRIPE_API}${path}${init.query ? `?${init.query}` : ""}`, {
      method: init.method,
      headers,
      body: init.body,
      redirect: "error",
      signal: AbortSignal.timeout(15_000),
    });
    // Jamais le corps de la réponse : Stripe y cite parfois des données du client.
    if (!res.ok) throw new Error(`stripe ${path} : ${res.status}`);
    return await res.json() as Record<string, unknown>;
  }
  const post = (path: string, fields: Record<string, string>) =>
    call(path, { method: "POST", body: new URLSearchParams(fields) });
  const field = (data: Record<string, unknown>, key: string, path: string): string => {
    const value = data[key];
    if (typeof value !== "string" || !value) throw new Error(`stripe ${path} : ${key} absent`);
    return value;
  };

  return {
    async createCustomer(careRecipientId) {
      const data = await post("/customers", { "metadata[care_recipient_id]": careRecipientId });
      return field(data, "id", "/customers");
    },
    async hasLiveSubscription(customerId) {
      // `status=all` : par défaut Stripe ne rend pas les abonnements annulés. On ne
      // garde que ceux qui facturent encore.
      const data = await call("/subscriptions", {
        method: "GET",
        query: new URLSearchParams({ customer: customerId, status: "all", limit: "10" }),
      });
      const list = Array.isArray(data.data) ? data.data as { status?: unknown }[] : [];
      return list.some((s) => typeof s.status === "string" && LIVE_STATUSES.has(s.status));
    },
    async createCheckoutSession(p) {
      const data = await post("/checkout/sessions", {
        mode: "subscription",
        customer: p.customerId,
        "line_items[0][price]": p.priceId,
        "line_items[0][quantity]": "1",
        client_reference_id: p.careRecipientId,
        "metadata[care_recipient_id]": p.careRecipientId,
        "subscription_data[metadata][care_recipient_id]": p.careRecipientId,
        success_url: p.successUrl,
        cancel_url: p.cancelUrl,
      });
      return field(data, "url", "/checkout/sessions");
    },
    async createPortalSession(p) {
      const data = await post("/billing_portal/sessions", {
        customer: p.customerId,
        return_url: p.returnUrl,
      });
      return field(data, "url", "/billing_portal/sessions");
    },
  };
}

export type Config = {
  supabaseUrl: string;
  anonKey: string;
  serviceKey: string;
  fetch?: typeof fetch;
};

/** Implémentation par l'API de l'Auth et de PostgREST, appelées en HTTP. */
export function supabaseDeps(
  config: Config,
): Pick<Deps, "callerId" | "isPrincipal" | "findSubscription" | "saveCustomerId"> {
  const doFetch = config.fetch ?? fetch;
  const base = stripTrailingSlashes(config.supabaseUrl);
  const service = { apikey: config.serviceKey, authorization: `Bearer ${config.serviceKey}` };

  async function findSubscription(careRecipientId: string): Promise<Subscription | null> {
    const query = new URLSearchParams({
      select: "stripe_customer_id,status",
      care_recipient_id: `eq.${careRecipientId}`,
    });
    const res = await doFetch(`${base}/rest/v1/subscriptions?${query}`, {
      headers: service,
      redirect: "error",
    });
    if (!res.ok) throw new Error(`subscriptions : ${res.status}`);
    const row = (await res.json() as { stripe_customer_id?: string | null; status?: string | null }[])?.[0];
    return row ? { customerId: row.stripe_customer_id ?? null, status: row.status ?? null } : null;
  }


  return {
    async callerId(token) {
      const res = await doFetch(`${base}/auth/v1/user`, {
        headers: { apikey: config.anonKey, authorization: `Bearer ${token}` },
        redirect: "error",
      });
      if (res.status === 401 || res.status === 403) return null;
      if (!res.ok) throw new Error(`auth/v1/user : ${res.status}`);
      const user = await res.json() as { id?: unknown };
      return typeof user.id === "string" ? user.id : null;
    },

    async isPrincipal(token, callerId, careRecipientId) {
      const query = new URLSearchParams({
        select: "id",
        care_recipient_id: `eq.${careRecipientId}`,
        profile_id: `eq.${callerId}`,
        role: "eq.principal",
        joined_at: "not.is.null",
      });
      const res = await doFetch(`${base}/rest/v1/circle_members?${query}`, {
        headers: { apikey: config.anonKey, authorization: `Bearer ${token}` },
        redirect: "error",
      });
      if (res.status === 401 || res.status === 403) return false;
      if (!res.ok) throw new Error(`circle_members : ${res.status}`);
      const rows = await res.json();
      return Array.isArray(rows) && rows.length > 0;
    },

    findSubscription,

    async saveCustomerId(careRecipientId, customerId) {
      const query = new URLSearchParams({
        care_recipient_id: `eq.${careRecipientId}`,
        // Un client déjà enregistré n'est jamais écrasé.
        stripe_customer_id: "is.null",
      });
      const res = await doFetch(`${base}/rest/v1/subscriptions?${query}`, {
        method: "PATCH",
        headers: { ...service, "content-type": "application/json", prefer: "return=representation" },
        redirect: "error",
        body: JSON.stringify({ stripe_customer_id: customerId }),
      });
      if (!res.ok) throw new Error(`subscriptions : ${res.status}`);
      const rows = await res.json();
      if (Array.isArray(rows) && rows.length > 0) return customerId;
      // Rien écrit : une autre demande a posé son client avant nous, on prend le sien.
      const stored = (await findSubscription(careRecipientId))?.customerId;
      if (!stored) throw new Error("subscriptions : client Stripe introuvable");
      return stored;
    },
  };
}

/**
 * Câblage commun des deux `index.ts` : lit l'environnement, branche Stripe et la
 * base. `env` et `doFetch` se remplacent dans les tests.
 */
export function handlerFromEnv(
  kind: "checkout" | "portal",
  env: (key: string) => string | undefined = (key) => Deno.env.get(key),
  doFetch: typeof fetch = fetch,
) {
  const name = kind === "checkout" ? "create-checkout-session" : "create-billing-portal";
  const serviceKey = env("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!serviceKey) {
    // Seule l'absence est signalée, jamais la valeur.
    console.error(`${name} : SUPABASE_SERVICE_ROLE_KEY absente`);
    return () => json(500, { error: MESSAGES.unavailable });
  }
  const secretKey = env("STRIPE_SECRET_KEY") ?? "";
  return createBillingHandler(kind, {
    ...supabaseDeps({
      supabaseUrl: env("SUPABASE_URL") ?? "",
      anonKey: env("SUPABASE_ANON_KEY") ?? "",
      serviceKey,
      fetch: doFetch,
    }),
    stripe: secretKey ? stripeApi(secretKey, doFetch) : null,
    priceId: env("STRIPE_PRICE_ID") ?? "",
    siteUrl: env("SITE_URL") || DEFAULT_SITE_URL,
  });
}

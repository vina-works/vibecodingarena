// Edge Function `invite-circle-member` : un membre du cercle invite un proche
// par e-mail (#13). L'invitation se crée avec le jeton de l'appelant, par la
// fonction SQL create_circle_invitation : c'est la base qui dit s'il a le droit.
// L'e-mail part ensuite par l'Auth, avec la clé secrète, qui ne vit qu'ici.
// Les journaux ne contiennent jamais l'e-mail, le jeton ni la clé.

export const MAX_EMAIL_LENGTH = 254;

export type CreateInvitationResult =
  | { ok: true; token: string }
  | { ok: false; reason: "unauthenticated" | "forbidden" | "invalid_email" | "already_member" };

export type Deps = {
  /** Crée l'invitation avec le jeton de l'appelant ; rend le jeton d'invitation en clair. */
  createInvitation: (
    userToken: string,
    careRecipientId: string,
    email: string,
  ) => Promise<CreateInvitationResult>;
  /** Envoie l'e-mail qui porte le lien. Rend false si l'Auth n'a rien envoyé. */
  sendEmail: (email: string, redirectTo: string) => Promise<boolean>;
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
// Même règle que create_circle_invitation : on refuse ici ce que la base refuserait.
const EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;

export const MESSAGES = {
  method: "Cette adresse n'accepte que les demandes POST.",
  unauthenticated: "Connecte-toi pour inviter un proche.",
  malformed: "La demande est mal formée.",
  careRecipient: "Choisis la personne aidée avant d'inviter un proche.",
  email: "Saisis une adresse e-mail valide.",
  forbidden: "Seul un membre du cercle peut inviter un proche.",
  alreadyMember: "Cette personne fait déjà partie du cercle.",
  failed: "L'invitation n'a pas pu être envoyée. Réessaie dans un instant.",
} as const;

class HttpError extends Error {
  constructor(readonly status: number, message: string) {
    super(message);
  }
}

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });
}

export function bearerToken(req: Request): string | null {
  const match = /^Bearer\s+(\S+)$/i.exec(req.headers.get("authorization") ?? "");
  return match ? match[1] : null;
}

export function parseInput(body: unknown): { careRecipientId: string; email: string } {
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    throw new HttpError(400, MESSAGES.malformed);
  }
  const { care_recipient_id: id, email } = body as Record<string, unknown>;
  if (typeof id !== "string" || !UUID.test(id)) throw new HttpError(400, MESSAGES.careRecipient);
  if (typeof email !== "string") throw new HttpError(400, MESSAGES.email);
  const clean = email.trim().toLowerCase();
  if (clean.length > MAX_EMAIL_LENGTH || !EMAIL.test(clean)) throw new HttpError(400, MESSAGES.email);
  return { careRecipientId: id, email: clean };
}

/** Le lien de l'e-mail : l'app, avec le jeton d'invitation en paramètre. */
export function invitationLink(siteUrl: string, token: string): string {
  const url = new URL(siteUrl);
  url.searchParams.set("invitation", token);
  return url.toString();
}

export function createHandler(deps: Deps, siteUrl: string) {
  return async (req: Request): Promise<Response> => {
    try {
      if (req.method !== "POST") throw new HttpError(405, MESSAGES.method);
      const userToken = bearerToken(req);
      if (!userToken) throw new HttpError(401, MESSAGES.unauthenticated);

      let body: unknown;
      try {
        body = await req.json();
      } catch {
        throw new HttpError(400, MESSAGES.malformed);
      }
      const { careRecipientId, email } = parseInput(body);

      let created: CreateInvitationResult;
      try {
        created = await deps.createInvitation(userToken, careRecipientId, email);
      } catch {
        console.error("invite-circle-member : création de l'invitation impossible");
        throw new HttpError(502, MESSAGES.failed);
      }
      if (!created.ok) {
        if (created.reason === "unauthenticated") throw new HttpError(401, MESSAGES.unauthenticated);
        if (created.reason === "forbidden") throw new HttpError(403, MESSAGES.forbidden);
        if (created.reason === "invalid_email") throw new HttpError(400, MESSAGES.email);
        throw new HttpError(409, MESSAGES.alreadyMember);
      }

      let sent: boolean;
      try {
        sent = await deps.sendEmail(email, invitationLink(siteUrl, created.token));
      } catch {
        sent = false;
      }
      // L'invitation reste en base : la renvoyer la remplace.
      if (!sent) throw new HttpError(502, MESSAGES.failed);

      return json(201, { sent: true });
    } catch (e) {
      if (e instanceof HttpError) return json(e.status, { message: e.message });
      console.error("invite-circle-member : erreur inattendue");
      return json(500, { message: MESSAGES.failed });
    }
  };
}

export type Config = {
  supabaseUrl: string;
  anonKey: string;
  serviceKey: string;
  fetch?: typeof fetch;
};

/** Code d'erreur de PostgREST ou de l'Auth, sans jamais lire le reste du corps. */
async function errorCode(res: Response): Promise<string> {
  try {
    const body = await res.json() as Record<string, unknown>;
    if (typeof body.code === "string") return body.code;
    if (typeof body.error_code === "string") return body.error_code;
    const msg = typeof body.msg === "string" ? body.msg : String(body.message ?? "");
    if (/already (been )?registered/i.test(msg)) return "email_exists";
  } catch {
    // Corps illisible : le statut suffit.
  }
  return "inconnu";
}

/** Implémentation par PostgREST et l'API de l'Auth, appelées en HTTP. */
export function supabaseDeps(config: Config): Deps {
  const doFetch = config.fetch ?? fetch;
  const base = config.supabaseUrl.replace(/\/+$/, "");
  const service = {
    apikey: config.serviceKey,
    authorization: `Bearer ${config.serviceKey}`,
    "content-type": "application/json",
  };

  return {
    async createInvitation(userToken, careRecipientId, email) {
      const res = await doFetch(`${base}/rest/v1/rpc/create_circle_invitation`, {
        method: "POST",
        headers: {
          apikey: config.anonKey,
          authorization: `Bearer ${userToken}`,
          "content-type": "application/json",
        },
        body: JSON.stringify({ target_care_recipient: careRecipientId, invitee_email: email }),
      });
      if (res.ok) {
        const rows = await res.json() as { token?: unknown }[];
        const token = rows?.[0]?.token;
        if (typeof token === "string" && token) return { ok: true, token };
        throw new Error("create_circle_invitation : pas de jeton");
      }
      const code = await errorCode(res);
      if (res.status === 401 || code === "PGRST301" || code === "PGRST303") {
        return { ok: false, reason: "unauthenticated" };
      }
      if (code === "42501") return { ok: false, reason: "forbidden" };
      if (code === "22023") return { ok: false, reason: "invalid_email" };
      if (code === "23505") return { ok: false, reason: "already_member" };
      throw new Error(`create_circle_invitation : ${res.status} (${code})`);
    },

    async sendEmail(email, redirectTo) {
      // Sans compte : l'e-mail d'invitation de l'Auth, qui crée le compte.
      const invite = await doFetch(
        `${base}/auth/v1/invite?redirect_to=${encodeURIComponent(redirectTo)}`,
        { method: "POST", headers: service, body: JSON.stringify({ email }) },
      );
      if (invite.ok) return true;
      const code = await errorCode(invite);
      if (code !== "email_exists" && code !== "user_already_exists") {
        console.error(`invite-circle-member : l'Auth a répondu ${invite.status} (${code})`);
        return false;
      }
      // Compte existant : l'Auth refuse l'invitation, on envoie un lien de connexion
      // qui ramène au même lien d'invitation.
      const otp = await doFetch(
        `${base}/auth/v1/otp?redirect_to=${encodeURIComponent(redirectTo)}`,
        { method: "POST", headers: service, body: JSON.stringify({ email, create_user: false }) },
      );
      if (otp.ok) return true;
      console.error(`invite-circle-member : l'Auth a répondu ${otp.status} (${await errorCode(otp)})`);
      return false;
    },
  };
}

if (import.meta.main) {
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const siteUrl = Deno.env.get("SITE_URL") ?? "";
  const config: Config = {
    supabaseUrl: Deno.env.get("SUPABASE_URL") ?? "",
    anonKey: Deno.env.get("SUPABASE_ANON_KEY") ?? "",
    serviceKey,
  };
  if (!serviceKey || !URL.canParse(siteUrl)) {
    // Seule l'absence est signalée, jamais la valeur.
    console.error("invite-circle-member : SUPABASE_SERVICE_ROLE_KEY ou SITE_URL absente");
    Deno.serve(() => json(500, { message: MESSAGES.failed }));
  } else {
    Deno.serve(createHandler(supabaseDeps(config), siteUrl));
  }
}

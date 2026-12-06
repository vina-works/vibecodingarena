// Edge Function `create-elder-account` : l'aidant principal crée le compte Aîné
// de la personne aidée (AIN-01). Créer un utilisateur pour quelqu'un d'autre
// passe par l'API d'administration de l'Auth, donc par la clé secrète, qui ne
// vit qu'ici, côté serveur. Les journaux ne contiennent jamais l'e-mail, le mot
// de passe ni la clé.

// Même valeur que `minimum_password_length` (supabase/config.jsonc) et que
// `minPasswordLength` de `vca_auth`.
export const MIN_PASSWORD_LENGTH = 8;
// L'Auth hache le mot de passe avec bcrypt, qui ne lit que 72 octets.
export const MAX_PASSWORD_BYTES = 72;
export const MAX_EMAIL_LENGTH = 254;
export const MAX_BODY_BYTES = 8192;

export type CreateUserResult =
  | { ok: true; id: string }
  | { ok: false; reason: "email_taken" | "invalid_email" | "weak_password" | "failed" };

/** Ce que la reprise d'un compte orphelin a besoin de savoir de l'Auth. */
export type AuthUser = {
  id: string;
  /** Valeur de `app_metadata.elder_for`, null si le compte n'a pas été créé ici. */
  elderFor: string | null;
  /** Vrai si quelqu'un s'est déjà connecté avec ce compte. */
  signedIn: boolean;
};

export type Deps = {
  /** Identifiant du compte qui porte ce jeton, ou null si le jeton est refusé. */
  callerId: (token: string) => Promise<string | null>;
  /**
   * Dit si l'appelant est aidant principal accepté (`joined_at` rempli) de la
   * personne aidée. Lu avec SON jeton : c'est la RLS qui répond.
   */
  isPrincipal: (token: string, callerId: string, careRecipientId: string) => Promise<boolean>;
  /** Compte déjà lié à la personne aidée (null s'il n'y en a pas). Clé secrète. */
  linkedAccount: (careRecipientId: string) => Promise<string | null>;
  /**
   * Crée l'utilisateur et le marque `elder_for: careRecipientId` dans
   * `app_metadata`, que seule la clé secrète écrit : c'est ce qui permet de
   * reconnaître plus tard un compte laissé orphelin par cette fonction.
   */
  createUser: (
    email: string,
    password: string,
    careRecipientId: string,
  ) => Promise<CreateUserResult>;
  /** Utilisateur de l'Auth portant cette adresse, ou null. */
  findUserByEmail: (email: string) => Promise<AuthUser | null>;
  /**
   * Dit si le compte sert déjà à quelqu'un : lié à une personne aidée, membre
   * d'un cercle, du personnel d'une structure, ou profil d'un autre rôle que
   * `user`.
   */
  hasTraces: (userId: string) => Promise<boolean>;
  /** Remplace le mot de passe d'un compte, ou dit que l'Auth le juge trop faible. */
  setPassword: (userId: string, password: string) => Promise<"ok" | "weak_password">;
  /**
   * Remplit `account_id` seulement s'il est encore vide. Rend le nombre de
   * lignes touchées : 0 veut dire qu'un autre compte a été lié entre-temps.
   */
  linkAccount: (careRecipientId: string, accountId: string) => Promise<number>;
  deleteUser: (id: string) => Promise<void>;
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
// Aussi stricte que l'Auth : ASCII seulement, aucun point en trop ni label de
// domaine vide. Sinon une faute de frappe passerait ici puis serait refusée par
// l'Auth, et l'aidant recevrait une panne au lieu d'une erreur de saisie.
const ATOM = "[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+";
const LABEL = "[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?";
const EMAIL = new RegExp(`^${ATOM}(?:\\.${ATOM})*@${LABEL}(?:\\.${LABEL})+$`);

export const MESSAGES = {
  method: "Cette adresse n'accepte que les demandes POST.",
  unauthenticated: "Connecte-toi pour créer le compte Aîné.",
  malformed: "La demande est mal formée.",
  careRecipient: "Choisis la personne aidée avant de créer son compte.",
  email: "Saisis une adresse e-mail valide.",
  passwordShort: `Choisis un mot de passe d'au moins ${MIN_PASSWORD_LENGTH} caractères.`,
  passwordLong: "Ce mot de passe est trop long. Choisis-en un plus court.",
  passwordWeak: "Ce mot de passe est trop faible. Choisis-en un autre.",
  forbidden: "Seul l'aidant principal du cercle peut créer le compte Aîné.",
  alreadyLinked: "Cette personne aidée a déjà un compte Aîné.",
  emailTaken: "Cette adresse e-mail est déjà utilisée par un autre compte.",
  unavailable: "Impossible de vérifier ton accès. Réessaie dans un instant.",
  failed: "Le compte Aîné n'a pas pu être créé. Réessaie dans un instant.",
} as const;

class HttpError extends Error {
  constructor(readonly status: number, message: string) {
    super(message);
  }
}

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
    },
  });
}

async function readJsonBody(req: Request): Promise<unknown> {
  const contentLength = req.headers.get("content-length");
  if (contentLength !== null) {
    const declared = Number(contentLength);
    if (Number.isFinite(declared) && declared > MAX_BODY_BYTES) {
      throw new HttpError(400, MESSAGES.malformed);
    }
  }
  if (!req.body) {
    throw new HttpError(400, MESSAGES.malformed);
  }
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > MAX_BODY_BYTES) {
      await reader.cancel();
      throw new HttpError(400, MESSAGES.malformed);
    }
    chunks.push(value);
  }
  const bytes = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  try {
    return JSON.parse(new TextDecoder().decode(bytes));
  } catch {
    throw new HttpError(400, MESSAGES.malformed);
  }
}

export function bearerToken(req: Request): string | null {
  const match = /^Bearer\s+(\S+)$/i.exec(req.headers.get("authorization") ?? "");
  return match ? match[1] : null;
}

export function parseInput(
  body: unknown,
): { careRecipientId: string; email: string; password: string } {
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    throw new HttpError(400, MESSAGES.malformed);
  }
  const { care_recipient_id: id, email, password } = body as Record<string, unknown>;
  if (typeof id !== "string" || !UUID.test(id)) {
    throw new HttpError(400, MESSAGES.careRecipient);
  }
  if (typeof email !== "string") throw new HttpError(400, MESSAGES.email);
  const cleanEmail = email.trim();
  if (cleanEmail.length > MAX_EMAIL_LENGTH || !EMAIL.test(cleanEmail)) {
    throw new HttpError(400, MESSAGES.email);
  }
  // Le mot de passe n'est jamais retouché : ce que l'aidant saisit est ce que
  // l'Aîné tapera.
  if (typeof password !== "string" || password.length < MIN_PASSWORD_LENGTH) {
    throw new HttpError(400, MESSAGES.passwordShort);
  }
  if (new TextEncoder().encode(password).length > MAX_PASSWORD_BYTES) {
    throw new HttpError(400, MESSAGES.passwordLong);
  }
  return { careRecipientId: id, email: cleanEmail, password };
}

/** Supprime l'utilisateur créé, pour ne pas laisser un compte orphelin. */
async function rollback(deps: Deps, id: string): Promise<void> {
  try {
    await deps.deleteUser(id);
  } catch {
    // L'identifiant n'est pas une donnée personnelle : il permet le nettoyage à la main.
    console.error(`create-elder-account : suppression impossible de l'utilisateur ${id}`);
  }
}

/**
 * Reprend le compte qu'un essai précédent a créé sans pouvoir le lier (réponse
 * de l'Auth perdue, fin du worker), pour qu'un nouvel essai aboutisse. Rend
 * son identifiant, ou répond 409 « adresse déjà utilisée » si l'adresse
 * appartient à quelqu'un. Un compte n'est repris que si TOUT est vrai :
 * créé par cette fonction pour cette personne aidée (marque dans
 * `app_metadata`, que seule la clé secrète écrit), jamais connecté, sans
 * aucune trace. Sans la marque, un aidant pourrait s'emparer du compte tout
 * neuf d'un inconnu en saisissant son adresse.
 */
async function recoverOrphan(
  deps: Deps,
  email: string,
  password: string,
  careRecipientId: string,
): Promise<string> {
  let user: AuthUser | null;
  let traces = true;
  try {
    user = await deps.findUserByEmail(email);
    if (user && user.elderFor === careRecipientId && !user.signedIn) {
      traces = await deps.hasTraces(user.id);
    }
  } catch {
    console.error("create-elder-account : recherche du compte existant impossible");
    throw new HttpError(502, MESSAGES.failed);
  }
  if (!user || user.elderFor !== careRecipientId || user.signedIn || traces) {
    throw new HttpError(409, MESSAGES.emailTaken);
  }

  // Le premier essai a posé un mot de passe que l'aidant a peut-être changé
  // depuis : c'est celui de cette demande que l'Aîné tapera. Aucun humain ne
  // s'est jamais connecté à ce compte, il n'y a donc personne à déloger.
  let outcome: "ok" | "weak_password";
  try {
    outcome = await deps.setPassword(user.id, password);
  } catch {
    console.error("create-elder-account : remplacement du mot de passe impossible");
    throw new HttpError(502, MESSAGES.failed);
  }
  if (outcome === "weak_password") throw new HttpError(400, MESSAGES.passwordWeak);
  return user.id;
}

export function createHandler(deps: Deps) {
  return async (req: Request): Promise<Response> => {
    try {
      if (req.method !== "POST") throw new HttpError(405, MESSAGES.method);

      const token = bearerToken(req);
      if (!token) throw new HttpError(401, MESSAGES.unauthenticated);

      let callerId: string | null;
      try {
        callerId = await deps.callerId(token);
      } catch {
        throw new HttpError(502, MESSAGES.unavailable);
      }
      if (!callerId) throw new HttpError(401, MESSAGES.unauthenticated);

      const body = await readJsonBody(req);
      const { careRecipientId, email, password } = parseInput(body);

      let principal: boolean;
      try {
        principal = await deps.isPrincipal(token, callerId, careRecipientId);
      } catch {
        throw new HttpError(502, MESSAGES.unavailable);
      }
      if (!principal) throw new HttpError(403, MESSAGES.forbidden);

      // Lu AVANT de créer l'utilisateur : une personne aidée déjà liée ne
      // produit aucun compte, même pas un compte aussitôt supprimé.
      let existing: string | null;
      try {
        existing = await deps.linkedAccount(careRecipientId);
      } catch {
        console.error("create-elder-account : lecture de account_id impossible");
        throw new HttpError(500, MESSAGES.failed);
      }
      if (existing) throw new HttpError(409, MESSAGES.alreadyLinked);

      let created: CreateUserResult;
      try {
        created = await deps.createUser(email, password, careRecipientId);
      } catch {
        console.error("create-elder-account : l'Auth ne répond pas");
        throw new HttpError(502, MESSAGES.failed);
      }
      // Un compte repris n'est jamais supprimé : après un échec de la liaison, on
      // ne sait pas s'il a été lié ailleurs entre-temps. Le prochain essai le reprend.
      let accountId: string;
      let recovered = false;
      if (created.ok) {
        accountId = created.id;
      } else if (created.reason === "email_taken") {
        accountId = await recoverOrphan(deps, email, password, careRecipientId);
        recovered = true;
      } else if (created.reason === "invalid_email") {
        throw new HttpError(400, MESSAGES.email);
      } else if (created.reason === "weak_password") {
        throw new HttpError(400, MESSAGES.passwordWeak);
      } else {
        throw new HttpError(500, MESSAGES.failed);
      }

      let linked: number;
      try {
        linked = await deps.linkAccount(careRecipientId, accountId);
      } catch {
        console.error("create-elder-account : liaison de account_id impossible");
        if (!recovered) await rollback(deps, accountId);
        throw new HttpError(500, MESSAGES.failed);
      }
      if (linked === 0) {
        // Un autre compte a été lié entre la lecture et la liaison.
        if (!recovered) await rollback(deps, accountId);
        throw new HttpError(409, MESSAGES.alreadyLinked);
      }

      return json(201, { account_id: accountId });
    } catch (e) {
      if (e instanceof HttpError) return json(e.status, { message: e.message });
      console.error("create-elder-account : erreur inattendue");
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

/** Code d'erreur de l'Auth, sans jamais lire ni rendre le reste du corps. */
async function authErrorCode(res: Response): Promise<string> {
  try {
    const body = await res.json() as Record<string, unknown>;
    if (typeof body.error_code === "string") return body.error_code;
    // Anciennes versions de l'Auth : pas de error_code, seulement un message.
    const msg = typeof body.msg === "string" ? body.msg : String(body.message ?? "");
    if (/already (been )?registered/i.test(msg)) return "email_exists";
    if (/^password (should|cannot|is)/i.test(msg)) return "weak_password";
  } catch {
    // Corps illisible : le statut suffit.
  }
  return "inconnu";
}

function stripTrailingSlashes(value: string): string {
  let end = value.length;
  while (end > 0 && value[end - 1] === "/") end--;
  return value.slice(0, end);
}

/** Implémentation par l'API de l'Auth et de PostgREST, appelées en HTTP. */
export function supabaseDeps(config: Config): Deps {
  const doFetch = config.fetch ?? fetch;
  const base = stripTrailingSlashes(config.supabaseUrl);
  const service = {
    apikey: config.serviceKey,
    authorization: `Bearer ${config.serviceKey}`,
  };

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

    async linkedAccount(careRecipientId) {
      const query = new URLSearchParams({
        select: "account_id",
        id: `eq.${careRecipientId}`,
      });
      const res = await doFetch(`${base}/rest/v1/care_recipients?${query}`, {
        headers: service,
        redirect: "error",
      });
      if (!res.ok) throw new Error(`care_recipients : ${res.status}`);
      const rows = await res.json() as { account_id?: unknown }[];
      const id = rows?.[0]?.account_id;
      return typeof id === "string" ? id : null;
    },

    async createUser(email, password, careRecipientId) {
      const res = await doFetch(`${base}/auth/v1/admin/users`, {
        method: "POST",
        headers: { ...service, "content-type": "application/json" },
        redirect: "error",
        // E-mail confirmé d'office : aucun SMTP n'est nécessaire.
        body: JSON.stringify({
          email,
          password,
          email_confirm: true,
          app_metadata: { elder_for: careRecipientId },
        }),
      });
      if (res.ok) {
        const user = await res.json() as { id?: unknown };
        if (typeof user.id === "string") return { ok: true, id: user.id };
        console.error("create-elder-account : l'Auth n'a pas rendu d'identifiant");
        return { ok: false, reason: "failed" };
      }
      const code = await authErrorCode(res);
      // Seuls le statut et le code sont journalisés : le corps peut citer l'e-mail.
      console.error(`create-elder-account : l'Auth a répondu ${res.status} (${code})`);
      if (code === "email_exists" || code === "user_already_exists") {
        return { ok: false, reason: "email_taken" };
      }
      if (code === "weak_password") return { ok: false, reason: "weak_password" };
      // L'Auth refuse l'adresse (format qu'elle juge invalide).
      if (code === "validation_failed" || code === "email_address_invalid") {
        return { ok: false, reason: "invalid_email" };
      }
      return { ok: false, reason: "failed" };
    },

    async findUserByEmail(email) {
      // L'Auth range les adresses en minuscules et son `filter` distingue les
      // majuscules. Il cherche une sous-chaîne : on garde l'adresse exacte seulement.
      // Les messages d'erreur ne citent jamais l'adresse.
      const wanted = email.toLowerCase();
      const query = new URLSearchParams({ filter: wanted, per_page: "50" });
      const res = await doFetch(`${base}/auth/v1/admin/users?${query}`, {
        headers: service,
        redirect: "error",
      });
      if (!res.ok) throw new Error(`admin/users : ${res.status}`);
      const body = await res.json() as { users?: Record<string, unknown>[] };
      const user = (body.users ?? []).find((u) =>
        typeof u.email === "string" && u.email.toLowerCase() === wanted &&
        typeof u.id === "string"
      );
      if (!user) return null;
      const marker = (user.app_metadata as Record<string, unknown> | undefined)?.elder_for;
      return {
        id: user.id as string,
        elderFor: typeof marker === "string" ? marker : null,
        signedIn: Boolean(user.last_sign_in_at),
      };
    },

    async hasTraces(userId) {
      const rows = async (table: string, params: Record<string, string>) => {
        const query = new URLSearchParams({ ...params, limit: "1" });
        const res = await doFetch(`${base}/rest/v1/${table}?${query}`, {
          headers: service,
          redirect: "error",
        });
        if (!res.ok) throw new Error(`${table} : ${res.status}`);
        const body = await res.json();
        return Array.isArray(body) ? body : [];
      };
      const [linked, member, staff, profile] = await Promise.all([
        rows("care_recipients", { select: "id", account_id: `eq.${userId}` }),
        rows("circle_members", { select: "id", profile_id: `eq.${userId}` }),
        rows("organization_staff", { select: "profile_id", profile_id: `eq.${userId}` }),
        rows("profiles", { select: "role", id: `eq.${userId}` }),
      ]);
      // Un profil absent ou d'un autre rôle que `user` n'est pas un compte neuf.
      return linked.length > 0 || member.length > 0 || staff.length > 0 ||
        profile[0]?.role !== "user";
    },

    async setPassword(userId, password) {
      const res = await doFetch(`${base}/auth/v1/admin/users/${encodeURIComponent(userId)}`, {
        method: "PUT",
        headers: { ...service, "content-type": "application/json" },
        body: JSON.stringify({ password }),
        redirect: "error",
      });
      if (res.ok) return "ok";
      const code = await authErrorCode(res);
      console.error(`create-elder-account : l'Auth a répondu ${res.status} (${code})`);
      if (code === "weak_password") return "weak_password";
      throw new Error(`admin/users : ${res.status}`);
    },

    async linkAccount(careRecipientId, accountId) {
      const query = new URLSearchParams({
        // Seul l'id revient : la fonction n'a pas à recevoir la fiche entière.
        select: "id",
        id: `eq.${careRecipientId}`,
        account_id: "is.null",
      });
      const res = await doFetch(`${base}/rest/v1/care_recipients?${query}`, {
        method: "PATCH",
        headers: {
          ...service,
          "content-type": "application/json",
          prefer: "return=representation",
        },
        body: JSON.stringify({ account_id: accountId }),
        redirect: "error",
      });
      if (!res.ok) throw new Error(`care_recipients : ${res.status}`);
      const rows = await res.json();
      return Array.isArray(rows) ? rows.length : 0;
    },

    async deleteUser(id) {
      const res = await doFetch(`${base}/auth/v1/admin/users/${encodeURIComponent(id)}`, {
        method: "DELETE",
        headers: service,
        redirect: "error",
      });
      if (!res.ok) throw new Error(`admin/users : ${res.status}`);
    },
  };
}

if (import.meta.main) {
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const config: Config = {
    supabaseUrl: Deno.env.get("SUPABASE_URL") ?? "",
    anonKey: Deno.env.get("SUPABASE_ANON_KEY") ?? "",
    serviceKey,
  };
  if (!serviceKey) {
    // Seule l'absence est signalée, jamais la valeur.
    console.error("create-elder-account : SUPABASE_SERVICE_ROLE_KEY absente");
    Deno.serve(() => json(500, { message: MESSAGES.failed }));
  } else {
    Deno.serve(createHandler(supabaseDeps(config)));
  }
}

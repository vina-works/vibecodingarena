// Edge Function `send-circle-invitation` : envoie l'e-mail d'une invitation au
// cercle (FAM-03, #13). L'app reçoit le jeton en clair de
// `create_circle_invitation`, puis le passe ici : la base n'en garde que
// l'empreinte, et seul le serveur parle au SMTP. Les journaux ne contiennent
// jamais l'adresse, le jeton, les noms ni aucune clé : seulement des statuts.
//
// Toute la logique vit ici ; `index.ts` ne fait que brancher nodemailer, qui
// lit l'environnement dès son import et ferait échouer `deno test` sans droits.

export type Invitation = {
  id: string;
  email: string;
  invitedBy: string;
  expiresAt: string;
  acceptedAt: string | null;
  revokedAt: string | null;
  emailSentAt: string | null;
  careRecipientName: string | null;
  inviterName: string | null;
};

export type Mail = { to: string; subject: string; text: string };

export type Deps = {
  /** Identifiant du compte qui porte ce jeton de session, ou null s'il est refusé. */
  callerId: (session: string) => Promise<string | null>;
  /** Invitation dont `token_hash` vaut cette empreinte (hex), lue avec la clé secrète. */
  findInvitation: (tokenHashHex: string) => Promise<Invitation | null>;
  /**
   * Remplit `email_claimed_at` seulement si l'invitation est encore en attente,
   * pas encore envoyée, et sans réservation active (périmée au-delà de
   * 2 minutes). Rend la valeur posée, ou null si rien n'a été touché.
   */
  claimEmail: (id: string, now: Date) => Promise<string | null>;
  /** Confirme l'envoi en remplissant `email_sent_at`, si la réservation correspond. */
  confirmEmail: (id: string, claimedAt: string) => Promise<void>;
  /** Remet `email_claimed_at` à null, seulement s'il vaut encore notre réservation. */
  releaseEmail: (id: string, claimedAt: string) => Promise<void>;
  /** null quand le SMTP n'est pas configuré. */
  sendMail: ((mail: Mail) => Promise<void>) | null;
  siteUrl: string;
  now?: () => Date;
};

export const DEFAULT_SITE_URL = "https://vca.tenkko.fr";
export const MAX_BODY_BYTES = 4096;
// Format rendu par create_circle_invitation : 32 octets en base64url, 43 caractères.
const TOKEN = /^[A-Za-z0-9_-]{43}$/;

export const MESSAGES = {
  method: "Cette adresse n'accepte que les demandes POST.",
  unauthenticated: "Connecte-toi pour envoyer une invitation.",
  malformed: "Le lien d'invitation est mal formé.",
  forbidden: "Tu ne peux envoyer que les invitations que tu as créées.",
  notPending: "Cette invitation n'est plus valable : crée-en une nouvelle.",
  alreadySent: "L'e-mail de cette invitation est déjà envoyé.",
  smtpMissing: "L'envoi d'e-mails n'est pas encore disponible. Partage le lien autrement.",
  unavailable: "Impossible de vérifier l'invitation. Réessaie dans un instant.",
  sendFailed: "L'e-mail n'a pas pu partir. Réessaie dans un instant.",
  sent: "L'invitation est partie.",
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

/**
 * Valide `SITE_URL` : n'accepte que `https:`, ou `http://localhost` /
 * `http://127.0.0.1` en local. Tout autre schéma (`javascript:`, `data:`,
 * `http:` distant, etc.) ou URL invalide se replie sur `DEFAULT_SITE_URL`.
 */
export function resolveSiteUrl(raw: string | undefined): string {
  const trimmed = raw?.trim();
  if (!trimmed) return DEFAULT_SITE_URL;
  let url: URL;
  try {
    url = new URL(trimmed);
  } catch {
    return DEFAULT_SITE_URL;
  }
  if (url.username || url.password) return DEFAULT_SITE_URL;
  if (url.protocol === "https:") return url.toString();
  if (
    url.protocol === "http:" &&
    (url.hostname === "localhost" || url.hostname === "127.0.0.1")
  ) {
    return url.toString();
  }
  return DEFAULT_SITE_URL;
}

async function readJsonBody(req: Request): Promise<unknown> {
  const contentLength = req.headers.get("content-length");
  if (contentLength !== null) {
    const declared = Number(contentLength);
    if (!Number.isFinite(declared) || declared < 0 || declared > MAX_BODY_BYTES) {
      throw new HttpError(400, MESSAGES.malformed);
    }
  }
  if (!req.body) throw new HttpError(400, MESSAGES.malformed);
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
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
  } finally {
    reader.releaseLock();
  }
  const bytes = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  try {
    return JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes));
  } catch {
    throw new HttpError(400, MESSAGES.malformed);
  }
}

function bearerToken(req: Request): string | null {
  const match = /^Bearer\s+(\S+)$/i.exec(req.headers.get("authorization") ?? "");
  return match ? match[1] : null;
}

/** Même empreinte que `sha256(convert_to(token, 'UTF8'))` côté base, en hex. */
export async function sha256Hex(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

/** Date lisible à Paris : « 13 décembre 2026 à 11 h 30 ». */
function frenchDate(iso: string): string {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat("fr-FR", {
      timeZone: "Europe/Paris",
      day: "numeric",
      month: "long",
      year: "numeric",
      hour: "2-digit",
      minute: "2-digit",
      hourCycle: "h23",
    }).formatToParts(new Date(iso)).map((p) => [p.type, p.value]),
  );
  const day = parts.day === "1" ? "1er" : parts.day;
  return `${day} ${parts.month} ${parts.year} à ${Number(parts.hour)} h ${parts.minute}`;
}

/**
 * Un nom saisi par un utilisateur, ou null s'il manque ou ressemble à un lien
 * (#197) : il part depuis l'adresse du domaine, vers n'importe qui. Le nom est
 * alors remplacé en entier par le texte neutre, plutôt que réécrit : aucun
 * morceau de l'adresse ne paraît dans l'e-mail.
 */
function clean(name: string | null): string | null {
  const value = (name ?? "")
    // Pleine chasse ramenée à l'ASCII : le point et l'arobase pleine chasse
    // ne passent pas à côté du test de lien.
    .normalize("NFKC")
    // Caractères invisibles (espace sans largeur, inversion de sens) : retirés
    // avant le test, sinon un point précédé d'une espace sans largeur lui échappe.
    .replace(/\p{Cf}+/gu, "")
    // deno-lint-ignore no-control-regex
    .replace(/[\u0000-\u001f\u007f]+/g, " ")
    .trim();
  return value && !looksLikeLink(value) ? value : null;
}

/**
 * Vrai si une messagerie pourrait faire un lien d'une partie du texte : une
 * arobase (adresse e-mail), `://` (URL), ou un point suivi d'une lettre ou d'un
 * chiffre et précédé de tout sauf une espace ou une ponctuation (domaine,
 * `www.`, adresse IP ; un symbole ou un accent seul suffit à un détecteur de
 * liens). « M. Martin » et « J. Dupont » passent : leur point est suivi d'une espace.
 */
function looksLikeLink(text: string): boolean {
  return text.includes("@") || text.includes("://") ||
    /(?<=[^\s\p{P}])[.\u3002](?=[\p{L}\p{N}])/u.test(text);
}

function stripTrailingSlashes(value: string): string {
  let end = value.length;
  while (end > 0 && value[end - 1] === "/") end--;
  return value.slice(0, end);
}

export function buildMail(invitation: Invitation, token: string, siteUrl: string): Mail {
  const inviter = clean(invitation.inviterName) ?? "Quelqu'un de ta famille";
  const recipient = clean(invitation.careRecipientName) ?? "ton proche";
  const safeSiteUrl = stripTrailingSlashes(resolveSiteUrl(siteUrl));
  const link = `${safeSiteUrl}/invitation?token=${encodeURIComponent(token)}`;
  return {
    to: invitation.email,
    // Aucun nom : le sujet est la première chose lue, et le seul texte visible
    // dans la liste des messages.
    subject: "Invitation à rejoindre un cercle familial",
    text: [
      "Bonjour,",
      "",
      `${inviter} t'invite à rejoindre le cercle familial de ${recipient}.`,
      "",
      "Pour rejoindre le cercle, ouvre ce lien :",
      link,
      "",
      `Ce lien est valable jusqu'au ${frenchDate(invitation.expiresAt)}, heure de Paris.`,
      "Il ne sert qu'une fois : ne le transmets à personne.",
      "",
      "Tu ne connais pas cette personne ? Ignore ce message, rien ne se passera sans toi.",
    ].join("\n"),
  };
}

export function createHandler(deps: Deps) {
  const now = deps.now ?? (() => new Date());
  return async (req: Request): Promise<Response> => {
    try {
      if (req.method !== "POST") throw new HttpError(405, MESSAGES.method);

      const session = bearerToken(req);
      if (!session) throw new HttpError(401, MESSAGES.unauthenticated);
      let callerId: string | null;
      try {
        callerId = await deps.callerId(session);
      } catch {
        console.error("send-circle-invitation : l'Auth ne répond pas");
        throw new HttpError(502, MESSAGES.unavailable);
      }
      if (!callerId) throw new HttpError(401, MESSAGES.unauthenticated);

      const body = await readJsonBody(req);
      const token = (body as { token?: unknown } | null)?.token;
      if (typeof token !== "string" || !TOKEN.test(token)) {
        throw new HttpError(400, MESSAGES.malformed);
      }

      // Vérifié avant toute lecture : un 503 ne laisse jamais de réservation orpheline.
      const sendMail = deps.sendMail;
      if (!sendMail) {
        console.error("send-circle-invitation : SMTP non configuré");
        throw new HttpError(503, MESSAGES.smtpMissing);
      }

      let invitation: Invitation | null;
      try {
        invitation = await deps.findInvitation(await sha256Hex(token));
      } catch {
        console.error("send-circle-invitation : lecture de l'invitation impossible");
        throw new HttpError(502, MESSAGES.unavailable);
      }
      // Jeton inconnu et invitation d'un autre : même réponse, avant tout statut.
      if (!invitation || invitation.invitedBy !== callerId) {
        throw new HttpError(403, MESSAGES.forbidden);
      }
      const at = now();
      if (
        invitation.acceptedAt || invitation.revokedAt ||
        new Date(invitation.expiresAt).getTime() <= at.getTime()
      ) {
        throw new HttpError(409, MESSAGES.notPending);
      }
      if (invitation.emailSentAt) throw new HttpError(409, MESSAGES.alreadySent);

      let claimedAt: string | null;
      try {
        claimedAt = await deps.claimEmail(invitation.id, at);
      } catch {
        console.error("send-circle-invitation : réservation de l'envoi impossible");
        throw new HttpError(502, MESSAGES.unavailable);
      }
      // Un autre envoi est passé entre la lecture et la réservation, ou
      // l'invitation a changé d'état entre-temps.
      if (!claimedAt) throw new HttpError(409, MESSAGES.alreadySent);

      try {
        await sendMail(buildMail(invitation, token, deps.siteUrl));
      } catch {
        // Jamais le message d'erreur : un serveur SMTP y cite souvent l'adresse.
        console.error("send-circle-invitation : envoi SMTP en échec");
        try {
          await deps.releaseEmail(invitation.id, claimedAt);
        } catch {
          // L'identifiant n'est pas une donnée personnelle : il permet le nettoyage à la main.
          console.error(`send-circle-invitation : remise à null impossible pour ${invitation.id}`);
        }
        throw new HttpError(502, MESSAGES.sendFailed);
      }

      try {
        await deps.confirmEmail(invitation.id, claimedAt);
      } catch {
        // L'e-mail est parti : l'échec de marquage est journalisé, mais le client
        // reçoit 202 pour ne pas croire que l'envoi a échoué.
        console.error(`send-circle-invitation : confirmation de l'envoi impossible pour ${invitation.id}`);
      }

      return json(202, { message: MESSAGES.sent });
    } catch (e) {
      if (e instanceof HttpError) return json(e.status, { message: e.message });
      console.error("send-circle-invitation : erreur inattendue");
      return json(500, { message: MESSAGES.sendFailed });
    }
  };
}

export type SmtpConfig = {
  host: string;
  port: number;
  user: string;
  pass: string;
  sender: string;
  senderName?: string;
};

/** Configuration SMTP lue dans l'environnement, ou null s'il manque une variable. */
export function smtpConfig(env: (key: string) => string | undefined): SmtpConfig | null {
  const [host, portText, user, pass] = ["SMTP_HOST", "SMTP_PORT", "SMTP_USER", "SMTP_PASS"]
    .map((k) => env(k)?.trim() ?? "");
  const sender = env("SMTP_SENDER")?.trim() || env("SMTP_ADMIN_EMAIL")?.trim() || "";
  const port = Number(portText);
  // Valeurs factices du .env.example de Supabase, recopiées par setup.sh : sans
  // ce garde, l'envoi viserait un serveur absent et répondrait 502 au lieu de 503.
  const placeholder = host === "supabase-mail" || user === "fake_mail_user" ||
    pass === "fake_mail_password";
  if (
    placeholder || !host || !user || !pass || !sender || !Number.isInteger(port) || port < 1 ||
    port > 65535
  ) {
    return null;
  }
  return { host, port, user, pass, sender, senderName: env("SMTP_SENDER_NAME")?.trim() || undefined };
}

export type TransportOptions = {
  host: string;
  port: number;
  secure: boolean;
  requireTLS: boolean;
  auth: { user: string; pass: string };
  connectionTimeout: number;
  greetingTimeout: number;
  socketTimeout: number;
  logger: false;
  debug: false;
};

export type Transport = {
  sendMail: (message: {
    from: string | { name: string; address: string };
    to: string;
    subject: string;
    text: string;
  }) => Promise<unknown>;
};

/** Envoi par nodemailer, sans journal ni débogage : ils citeraient l'adresse. */
export function smtpSender(
  config: SmtpConfig,
  createTransport: (options: TransportOptions) => Transport,
): (mail: Mail) => Promise<void> {
  const transport = createTransport({
    host: config.host,
    port: config.port,
    // 465 : TLS dès la connexion ; sinon STARTTLS, exigé.
    secure: config.port === 465,
    requireTLS: config.port !== 465,
    auth: { user: config.user, pass: config.pass },
    connectionTimeout: 10_000,
    greetingTimeout: 10_000,
    socketTimeout: 15_000,
    logger: false,
    debug: false,
  });
  return async (mail) => {
    await transport.sendMail({
      from: config.senderName ? { name: config.senderName, address: config.sender } : config.sender,
      to: mail.to,
      subject: mail.subject,
      text: mail.text,
    });
  };
}

export type Config = {
  supabaseUrl: string;
  anonKey: string;
  serviceKey: string;
  fetch?: typeof fetch;
};

type Row = {
  id: string;
  email: string;
  invited_by: string;
  expires_at: string;
  accepted_at: string | null;
  revoked_at: string | null;
  email_sent_at: string | null;
  care_recipient: { full_name?: string | null } | null;
  inviter: { display_name?: string | null } | null;
};

/** Implémentation par l'API de l'Auth et de PostgREST, appelées en HTTP. */
export function supabaseDeps(config: Config): Omit<Deps, "sendMail" | "siteUrl"> {
  const doFetch = config.fetch ?? fetch;
  const base = stripTrailingSlashes(config.supabaseUrl);
  const service = { apikey: config.serviceKey, authorization: `Bearer ${config.serviceKey}` };
  const patch = (query: URLSearchParams, body: unknown, prefer: string) =>
    doFetch(`${base}/rest/v1/circle_invitations?${query}`, {
      method: "PATCH",
      headers: { ...service, "content-type": "application/json", prefer },
      body: JSON.stringify(body),
    });

  return {
    async callerId(session) {
      const res = await doFetch(`${base}/auth/v1/user`, {
        headers: { apikey: config.anonKey, authorization: `Bearer ${session}` },
      });
      if (res.status === 401 || res.status === 403) return null;
      if (!res.ok) throw new Error(`auth/v1/user : ${res.status}`);
      const user = await res.json() as { id?: unknown };
      return typeof user.id === "string" ? user.id : null;
    },

    async findInvitation(tokenHashHex) {
      const query = new URLSearchParams({
        // Jamais token_hash : il ne sort pas de la base.
        select: "id,email,invited_by,expires_at,accepted_at,revoked_at,email_sent_at," +
          "care_recipient:care_recipients(full_name)," +
          "inviter:profiles!circle_invitations_invited_by_fkey(display_name)",
        // Littéral bytea en hex, comparé à sha256(convert_to(token, 'UTF8')).
        token_hash: `eq.\\x${tokenHashHex}`,
      });
      const res = await doFetch(`${base}/rest/v1/circle_invitations?${query}`, { headers: service });
      if (!res.ok) throw new Error(`circle_invitations : ${res.status}`);
      const row = (await res.json() as Row[])?.[0];
      if (!row) return null;
      return {
        id: row.id,
        email: row.email,
        invitedBy: row.invited_by,
        expiresAt: row.expires_at,
        acceptedAt: row.accepted_at,
        revokedAt: row.revoked_at,
        emailSentAt: row.email_sent_at,
        careRecipientName: row.care_recipient?.full_name ?? null,
        inviterName: row.inviter?.display_name ?? null,
      };
    },

    async claimEmail(id, now) {
      const iso = now.toISOString();
      const twoMinutesAgo = new Date(now.getTime() - 2 * 60 * 1000).toISOString();
      const query = new URLSearchParams({
        select: "email_claimed_at",
        id: `eq.${id}`,
        email_sent_at: "is.null",
        // L'état est revérifié ici : une révocation entre la lecture et
        // l'envoi ne laisse partir aucun e-mail.
        accepted_at: "is.null",
        revoked_at: "is.null",
        expires_at: `gt.${iso}`,
        or: `(email_claimed_at.is.null,email_claimed_at.lt.${twoMinutesAgo})`,
      });
      const res = await patch(query, { email_claimed_at: iso }, "return=representation");
      if (!res.ok) throw new Error(`circle_invitations : ${res.status}`);
      const rows = await res.json() as { email_claimed_at?: unknown }[];
      const value = rows?.[0]?.email_claimed_at;
      return typeof value === "string" ? value : null;
    },

    async confirmEmail(id, claimedAt) {
      const query = new URLSearchParams({ id: `eq.${id}`, email_claimed_at: `eq.${claimedAt}` });
      const res = await patch(query, { email_sent_at: claimedAt }, "return=minimal");
      if (!res.ok) throw new Error(`circle_invitations : ${res.status}`);
    },

    async releaseEmail(id, claimedAt) {
      const query = new URLSearchParams({ id: `eq.${id}`, email_claimed_at: `eq.${claimedAt}` });
      const res = await patch(query, { email_claimed_at: null }, "return=minimal");
      if (!res.ok) throw new Error(`circle_invitations : ${res.status}`);
    },
  };
}

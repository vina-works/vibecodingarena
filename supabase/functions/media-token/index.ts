// Edge Function `media-token` : émet un jeton court terme (HS256, 90 s)
// pour appeler la passerelle STT / OCR après vérification de la session Supabase.
// Le secret `MEDIA_TOKEN_SECRET` et les jetons ne sont jamais loggés.

export const TOKEN_TTL_SECONDS = 90;
export const MEDIA_TOKEN_AUDIENCE = "stt-ocr-api";
export const ALLOWED_SCOPES = ["ocr", "stt"] as const;
export type MediaScope = (typeof ALLOWED_SCOPES)[number];

const MIN_SECRET_LENGTH = 32;
export const MAX_BODY_BYTES = 4096;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export class ExpiredSessionError extends Error {}

class HttpError extends Error {
  constructor(readonly status: number, message: string) {
    super(message);
  }
}

export type Deps = {
  secret: string | undefined;
  now: () => Date;
  verifyUser: (token: string) => Promise<string>;
};

const CORS_HEADERS: Record<string, string> = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers":
    "authorization, x-client-info, apikey, content-type, x-supabase-api-version",
  "access-control-allow-methods": "POST, OPTIONS",
};

function json(status: number, body: unknown, extraHeaders?: Record<string, string>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      ...CORS_HEADERS,
      "cache-control": "no-store",
      ...extraHeaders,
    },
  });
}

export function bearerToken(req: Request): string | null {
  const match = /^Bearer\s+(\S+)$/i.exec(req.headers.get("authorization") ?? "");
  return match ? match[1] : null;
}

function parseScope(body: unknown): MediaScope {
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    throw new HttpError(400, "La demande est mal formée.");
  }
  const { scope } = body as Record<string, unknown>;
  if (typeof scope !== "string" || !(ALLOWED_SCOPES as readonly string[]).includes(scope)) {
    throw new HttpError(400, "Le service demandé est inconnu.");
  }
  return scope as MediaScope;
}

function toArrayBufferBytes(bytes: Uint8Array): Uint8Array<ArrayBuffer> {
  const out = new Uint8Array(new ArrayBuffer(bytes.length));
  out.set(bytes);
  return out;
}

function base64UrlEncode(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  const encoded = btoa(binary).replaceAll("+", "-").replaceAll("/", "_");
  let end = encoded.length;
  while (end > 0 && encoded[end - 1] === "=") end--;
  return encoded.slice(0, end);
}

function validateSecret(secret: string | undefined): Uint8Array<ArrayBuffer> {
  if (!secret || secret.length < MIN_SECRET_LENGTH) {
    throw new Error("MEDIA_TOKEN_SECRET absente ou trop courte");
  }
  for (let i = 0; i < secret.length; i++) {
    if (secret.charCodeAt(i) > 127) {
      throw new Error("MEDIA_TOKEN_SECRET non ASCII");
    }
  }
  return toArrayBufferBytes(new TextEncoder().encode(secret));
}

export async function signMediaToken(
  claims: { sub: string; scope: MediaScope; nowSeconds: number; jti?: string },
  secret: string,
): Promise<string> {
  const secretBytes = validateSecret(secret);
  const encoder = new TextEncoder();
  const header = base64UrlEncode(encoder.encode(JSON.stringify({ alg: "HS256", typ: "JWT" })));
  const payload = base64UrlEncode(
    encoder.encode(
      JSON.stringify({
        sub: claims.sub,
        scope: claims.scope,
        aud: MEDIA_TOKEN_AUDIENCE,
        iat: claims.nowSeconds,
        exp: claims.nowSeconds + TOKEN_TTL_SECONDS,
        jti: claims.jti ?? crypto.randomUUID(),
      }),
    ),
  );
  const signingInput = `${header}.${payload}`;
  const key = await crypto.subtle.importKey(
    "raw",
    secretBytes,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "HMAC",
    key,
    toArrayBufferBytes(encoder.encode(signingInput)),
  );
  return `${signingInput}.${base64UrlEncode(new Uint8Array(signature))}`;
}

async function readLimitedJson(req: Request, maxBytes: number): Promise<unknown> {
  const contentLength = req.headers.get("content-length");
  if (contentLength !== null) {
    const parsed = Number(contentLength);
    if (Number.isFinite(parsed) && parsed > maxBytes) {
      throw new HttpError(400, "La demande est trop volumineuse.");
    }
  }
  if (!req.body) {
    throw new HttpError(400, "La demande est mal formée.");
  }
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
        throw new HttpError(400, "La demande est trop volumineuse.");
      }
      chunks.push(value);
    }
  } catch (e) {
    if (e instanceof HttpError) throw e;
    throw new HttpError(400, "La demande est mal formée.");
  }
  const buffer = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    buffer.set(chunk, offset);
    offset += chunk.byteLength;
  }
  try {
    return JSON.parse(new TextDecoder().decode(buffer));
  } catch {
    throw new HttpError(400, "La demande est mal formée.");
  }
}

export function verifyUserViaAuth(
  supabaseUrl: string,
  anonKey: string,
  doFetch: typeof fetch = fetch,
): Deps["verifyUser"] {
  return async (token) => {
    const res = await doFetch(`${supabaseUrl}/auth/v1/user`, {
      method: "GET",
      redirect: "error",
      headers: {
        apikey: anonKey,
        authorization: `Bearer ${token}`,
      },
    });
    if (res.status === 401 || res.status === 403) throw new ExpiredSessionError();
    if (!res.ok) throw new Error(`auth/v1/user : ${res.status}`);
    const data = (await res.json()) as { id?: unknown };
    if (typeof data?.id !== "string" || !UUID.test(data.id)) {
      throw new Error("identifiant utilisateur absent");
    }
    return data.id;
  };
}

export function createHandler(deps: Deps): (req: Request) => Promise<Response> {
  return async (req) => {
    if (req.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }
    try {
      if (req.method !== "POST") {
        throw new HttpError(405, "Cette adresse n'accepte que POST.");
      }
      const token = bearerToken(req);
      if (!token) {
        throw new HttpError(401, "Reconnecte-toi pour utiliser ce service.");
      }

      const body = await readLimitedJson(req, MAX_BODY_BYTES);
      const scope = parseScope(body);

      let userId: string;
      try {
        userId = await deps.verifyUser(token);
      } catch (e) {
        if (e instanceof ExpiredSessionError) {
          throw new HttpError(401, "Ta session a expiré, reconnecte-toi.");
        }
        throw new HttpError(502, "Impossible de vérifier ton accès. Réessaie dans un instant.");
      }

      let signed: string;
      try {
        validateSecret(deps.secret);
        signed = await signMediaToken(
          {
            sub: userId,
            scope,
            nowSeconds: Math.floor(deps.now().getTime() / 1000),
          },
          deps.secret!,
        );
      } catch {
        console.error("media-token : MEDIA_TOKEN_SECRET absente ou trop courte");
        throw new HttpError(500, "Le service est temporairement indisponible.");
      }

      return json(
        200,
        { token: signed, expires_in: TOKEN_TTL_SECONDS },
      );
    } catch (e) {
      if (e instanceof HttpError) return json(e.status, { error: e.message });
      console.error("media-token : erreur inattendue");
      return json(500, { error: "Le service est temporairement indisponible." });
    }
  };
}

if (import.meta.main) {
  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  Deno.serve(
    createHandler({
      secret: Deno.env.get("MEDIA_TOKEN_SECRET"),
      now: () => new Date(),
      verifyUser: verifyUserViaAuth(supabaseUrl, anonKey),
    }),
  );
}

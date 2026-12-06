import { assert, assertEquals, assertNotEquals } from "jsr:@std/assert@1.0.13";
import {
  ALLOWED_SCOPES,
  createHandler,
  type Deps,
  ExpiredSessionError,
  MAX_BODY_BYTES,
  MEDIA_TOKEN_AUDIENCE,
  signMediaToken,
  TOKEN_TTL_SECONDS,
  verifyUserViaAuth,
} from "./index.ts";

const VALID_SECRET = "s".repeat(40);
const USER_ID = "8a0c6f0e-3b7d-4c1a-9f2e-1d2c3b4a5f60";

function decodeBase64UrlJson(segment: string): Record<string, unknown> {
  const normalized = segment.replace(/-/g, "+").replace(/_/g, "/");
  const padded = normalized.padEnd(normalized.length + ((4 - (normalized.length % 4)) % 4), "=");
  const bytes = Uint8Array.from(atob(padded), (c) => c.charCodeAt(0));
  return JSON.parse(new TextDecoder().decode(bytes));
}

function decodeBase64UrlBytes(segment: string): Uint8Array<ArrayBuffer> {
  const normalized = segment.replace(/-/g, "+").replace(/_/g, "/");
  const padded = normalized.padEnd(normalized.length + ((4 - (normalized.length % 4)) % 4), "=");
  const bin = atob(padded);
  const out = new Uint8Array(new ArrayBuffer(bin.length));
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

async function verifyHs256Signature(jwt: string, secret: string): Promise<boolean> {
  const parts = jwt.split(".");
  assertEquals(parts.length, 3);
  const encoder = new TextEncoder();
  const secretRaw = encoder.encode(secret);
  const secretBuf = new Uint8Array(new ArrayBuffer(secretRaw.length));
  secretBuf.set(secretRaw);
  const key = await crypto.subtle.importKey(
    "raw",
    secretBuf,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["verify"],
  );
  const inputRaw = encoder.encode(`${parts[0]}.${parts[1]}`);
  const signingInput = new Uint8Array(new ArrayBuffer(inputRaw.length));
  signingInput.set(inputRaw);
  const signature = decodeBase64UrlBytes(parts[2]);
  return crypto.subtle.verify("HMAC", key, signature, signingInput);
}

function deps(over: Partial<Deps> = {}) {
  const authCalls: string[] = [];
  const d: Deps = {
    secret: VALID_SECRET,
    now: () => new Date("2026-12-06T08:00:00Z"),
    verifyUser: (token: string) => {
      authCalls.push(token);
      return Promise.resolve(USER_ID);
    },
    ...over,
  };
  return { d, authCalls };
}

function post(body: unknown, token: string | null = "jeton-session"): Request {
  const headers: Record<string, string> = { "content-type": "application/json" };
  if (token) headers.authorization = `Bearer ${token}`;
  return new Request("http://local/media-token", {
    method: "POST",
    headers,
    body: JSON.stringify(body),
  });
}

async function errorOf(res: Response): Promise<string> {
  const body = await res.json();
  assert(typeof body.error === "string" && body.error.length > 0);
  return body.error;
}

Deno.test("refuse une autre méthode que POST (405)", async () => {
  const { d } = deps();
  const res = await createHandler(d)(new Request("http://local/media-token"));
  assertEquals(res.status, 405);
  await errorOf(res);
});

Deno.test("répond 204 avec en-têtes CORS sur OPTIONS et les pose sur POST", async () => {
  const { d, authCalls } = deps();
  const preflight = await createHandler(d)(
    new Request("http://local/media-token", { method: "OPTIONS" }),
  );
  assertEquals(preflight.status, 204);
  assertEquals(preflight.headers.get("access-control-allow-origin"), "*");
  assert(
    (preflight.headers.get("access-control-allow-headers") ?? "").includes("authorization"),
  );
  assert(
    (preflight.headers.get("access-control-allow-methods") ?? "").includes("POST"),
  );
  assertEquals(authCalls.length, 0);

  const res = await createHandler(d)(post({ scope: "ocr" }));
  assertEquals(res.status, 200);
  assertEquals(res.headers.get("access-control-allow-origin"), "*");
});

Deno.test("refuse sans jeton Bearer (401) sans interroger Auth", async () => {
  const { d, authCalls } = deps();
  const res = await createHandler(d)(post({ scope: "ocr" }, null));
  assertEquals(res.status, 401);
  await errorOf(res);
  assertEquals(authCalls.length, 0);
});

Deno.test("refuse un en-tête Authorization sans Bearer (401)", async () => {
  const { d } = deps();
  const req = new Request("http://local/media-token", {
    method: "POST",
    headers: { authorization: "Basic abc" },
    body: JSON.stringify({ scope: "ocr" }),
  });
  assertEquals((await createHandler(d)(req)).status, 401);
});

const invalidBodies: [string, unknown][] = [
  ["JSON illisible", "pas-du-json"],
  ["objet null", null],
  ["scope absent", {}],
  ["scope vide", { scope: "" }],
  ["scope inconnu", { scope: "admin" }],
  ["scope numérique", { scope: 42 }],
];

for (const [label, body] of invalidBodies) {
  Deno.test(`refuse une demande invalide (400) : ${label}`, async () => {
    const { d, authCalls } = deps();
    const req = typeof body === "string"
      ? new Request("http://local/media-token", {
        method: "POST",
        headers: { authorization: "Bearer jeton-session" },
        body,
      })
      : post(body);
    const res = await createHandler(d)(req);
    assertEquals(res.status, 400);
    await errorOf(res);
    assertEquals(authCalls.length, 0);
  });
}

Deno.test("refuse un corps de requête dépassant MAX_BODY_BYTES (400)", async () => {
  const { d, authCalls } = deps();
  const oversized = JSON.stringify({ scope: "ocr", padding: "x".repeat(MAX_BODY_BYTES) });
  assert(new TextEncoder().encode(oversized).byteLength > MAX_BODY_BYTES);

  const req = new Request("http://local/media-token", {
    method: "POST",
    headers: {
      "content-type": "application/json",
      authorization: "Bearer jeton-session",
    },
    body: oversized,
  });
  const res = await createHandler(d)(req);
  assertEquals(res.status, 400);
  assertEquals(res.headers.get("cache-control"), "no-store");
  await errorOf(res);
  assertEquals(authCalls.length, 0);
});

Deno.test("retourne cache-control no-store sur toutes les réponses d'erreur", async () => {
  const { d } = deps({
    verifyUser: () => Promise.reject(new ExpiredSessionError()),
  });

  const res405 = await createHandler(d)(new Request("http://local/media-token"));
  assertEquals(res405.status, 405);
  assertEquals(res405.headers.get("cache-control"), "no-store");

  const res401 = await createHandler(d)(post({ scope: "ocr" }, null));
  assertEquals(res401.status, 401);
  assertEquals(res401.headers.get("cache-control"), "no-store");

  const res400 = await createHandler(d)(post({ scope: "inconnu" }));
  assertEquals(res400.status, 400);
  assertEquals(res400.headers.get("cache-control"), "no-store");

  const resExpired = await createHandler(d)(post({ scope: "ocr" }));
  assertEquals(resExpired.status, 401);
  assertEquals(resExpired.headers.get("cache-control"), "no-store");

  const { d: d500 } = deps({ secret: "" });
  const res500 = await createHandler(d500)(post({ scope: "ocr" }));
  assertEquals(res500.status, 500);
  assertEquals(res500.headers.get("cache-control"), "no-store");
});

Deno.test("retourne 401 si la session Supabase est expirée ou invalide", async () => {
  const { d } = deps({
    verifyUser: () => Promise.reject(new ExpiredSessionError()),
  });
  const res = await createHandler(d)(post({ scope: "ocr" }));
  assertEquals(res.status, 401);
  await errorOf(res);
});

Deno.test("retourne 502 si Auth ne répond pas", async () => {
  const { d } = deps({
    verifyUser: () => Promise.reject(new Error("auth down")),
  });
  const res = await createHandler(d)(post({ scope: "stt" }));
  assertEquals(res.status, 502);
  await errorOf(res);
});

Deno.test("retourne 500 si MEDIA_TOKEN_SECRET est absente, trop courte ou non-ASCII", async () => {
  for (const badSecret of [undefined, "", "trop-courte", "é".repeat(40)]) {
    const { d } = deps({ secret: badSecret });
    const res = await createHandler(d)(post({ scope: "ocr" }));
    assertEquals(res.status, 500);
    await errorOf(res);
  }
});

Deno.test("émet un jeton HS256 signé avec cache-control no-store pour ocr et stt", async () => {
  assertEquals(ALLOWED_SCOPES, ["ocr", "stt"]);
  const { d, authCalls } = deps();

  const resOcr = await createHandler(d)(post({ scope: "ocr" }, "mon-jwt-supabase"));
  assertEquals(resOcr.status, 200);
  assertEquals(resOcr.headers.get("cache-control"), "no-store");
  assertEquals(authCalls, ["mon-jwt-supabase"]);

  const jsonOcr = await resOcr.json();
  assertEquals(jsonOcr.expires_in, TOKEN_TTL_SECONDS);
  assert(typeof jsonOcr.token === "string");
  assertEquals(await verifyHs256Signature(jsonOcr.token, VALID_SECRET), true);

  const [rawHeader, rawPayload] = jsonOcr.token.split(".");
  assertEquals(decodeBase64UrlJson(rawHeader), { alg: "HS256", typ: "JWT" });
  const payloadOcr = decodeBase64UrlJson(rawPayload);
  const expectedIat = Math.floor(new Date("2026-12-06T08:00:00Z").getTime() / 1000);
  assertEquals(payloadOcr.sub, USER_ID);
  assertEquals(payloadOcr.scope, "ocr");
  assertEquals(payloadOcr.aud, MEDIA_TOKEN_AUDIENCE);
  assertEquals(payloadOcr.iat, expectedIat);
  assertEquals(payloadOcr.exp, expectedIat + TOKEN_TTL_SECONDS);
  assert(typeof payloadOcr.jti === "string" && payloadOcr.jti.length >= 16);

  const resStt = await createHandler(d)(post({ scope: "stt" }, "mon-jwt-supabase"));
  assertEquals(resStt.status, 200);
  const jsonStt = await resStt.json();
  assertEquals(await verifyHs256Signature(jsonStt.token, VALID_SECRET), true);
  const payloadStt = decodeBase64UrlJson(jsonStt.token.split(".")[1]);
  assertEquals(payloadStt.scope, "stt");
  assertNotEquals(payloadStt.jti, payloadOcr.jti);
});

Deno.test("signMediaToken produit des jetons distincts et vérifiables", async () => {
  const t1 = await signMediaToken(
    { sub: USER_ID, scope: "ocr", nowSeconds: 1700000000 },
    VALID_SECRET,
  );
  const t2 = await signMediaToken(
    { sub: USER_ID, scope: "ocr", nowSeconds: 1700000000 },
    VALID_SECRET,
  );
  assertNotEquals(t1, t2);
  assertEquals(await verifyHs256Signature(t1, VALID_SECRET), true);
  assertEquals(await verifyHs256Signature(t1, "x".repeat(40)), false);
});

Deno.test("verifyUserViaAuth appelle /auth/v1/user avec anonKey, Bearer appelant et redirect error", async () => {
  const calls: { url: string; headers: Headers; redirect?: RequestRedirect }[] = [];
  const fn = verifyUserViaAuth("https://vca.tenkko.fr", "anon-pub", (input: string | URL | Request, init?: RequestInit) => {
    calls.push({
      url: String(input),
      headers: new Headers(init?.headers),
      redirect: init?.redirect,
    });
    return Promise.resolve(new Response(JSON.stringify({ id: USER_ID }), { status: 200 }));
  });

  const id = await fn("jwt-appelant");
  assertEquals(id, USER_ID);
  assertEquals(calls.length, 1);
  assertEquals(calls[0].url, "https://vca.tenkko.fr/auth/v1/user");
  assertEquals(calls[0].redirect, "error");
  assertEquals(calls[0].headers.get("apikey"), "anon-pub");
  assertEquals(calls[0].headers.get("authorization"), "Bearer jwt-appelant");
});

Deno.test("verifyUserViaAuth lève ExpiredSessionError sur 401 ou 403", async () => {
  for (const status of [401, 403]) {
    const fn = verifyUserViaAuth("https://vca.tenkko.fr", "anon-pub", () =>
      Promise.resolve(new Response("", { status })));
    let caught: unknown;
    try {
      await fn("jwt-expire");
    } catch (e) {
      caught = e;
    }
    assert(caught instanceof ExpiredSessionError);
  }
});

Deno.test("verifyUserViaAuth rejette un statut 500 ou une réponse sans id", async () => {
  const fn500 = verifyUserViaAuth("https://vca.tenkko.fr", "anon-pub", () =>
    Promise.resolve(new Response("", { status: 500 })));
  let err500: unknown;
  try {
    await fn500("jwt");
  } catch (e) {
    err500 = e;
  }
  assert(err500 instanceof Error && !(err500 instanceof ExpiredSessionError));

  const fnNoId = verifyUserViaAuth("https://vca.tenkko.fr", "anon-pub", () =>
    Promise.resolve(new Response(JSON.stringify({ email: "a@b.fr" }), { status: 200 })));
  let errNoId: unknown;
  try {
    await fnNoId("jwt");
  } catch (e) {
    errNoId = e;
  }
  assert(errNoId instanceof Error);
});

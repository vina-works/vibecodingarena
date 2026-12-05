import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import {
  createHandler,
  type CreateInvitationResult,
  type Deps,
  invitationLink,
  MESSAGES,
  supabaseDeps,
} from "./index.ts";

// Valeurs inventées, sans donnée réelle.
const recipient = "8a0c6f0e-3b7d-4c1a-9f2e-1d2c3b4a5f60";
const email = "proche.test@example.org";
const invitationToken = "jeton-invitation-de-test";
const serviceKey = "cle-secrete-de-test";
const anonKey = "cle-publique-de-test";
const siteUrl = "https://app.example.org";

type Spy = {
  createInvitation: { userToken: string; careRecipientId: string; email: string }[];
  sendEmail: { email: string; redirectTo: string }[];
};

function deps(over: Partial<Deps> = {}) {
  const spy: Spy = { createInvitation: [], sendEmail: [] };
  const d: Deps = {
    createInvitation: (userToken, careRecipientId, email) => {
      spy.createInvitation.push({ userToken, careRecipientId, email });
      return Promise.resolve({ ok: true, token: invitationToken } as CreateInvitationResult);
    },
    sendEmail: (email, redirectTo) => {
      spy.sendEmail.push({ email, redirectTo });
      return Promise.resolve(true);
    },
    ...over,
  };
  return { d, spy };
}

const valid = { care_recipient_id: recipient, email };

function post(body: unknown, token: string | null = "jeton-appelant"): Request {
  const headers: Record<string, string> = { "content-type": "application/json" };
  if (token) headers.authorization = `Bearer ${token}`;
  return new Request("http://local/invite-circle-member", {
    method: "POST",
    headers,
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

async function messageOf(res: Response): Promise<string> {
  const body = await res.json();
  assert(typeof body.message === "string" && body.message.length > 0);
  return body.message;
}

async function captureLogs<T>(fn: () => Promise<T>): Promise<{ result: T; logs: string }> {
  const lines: string[] = [];
  const original = console.error;
  console.error = (...args: unknown[]) => lines.push(args.map(String).join(" "));
  try {
    return { result: await fn(), logs: lines.join("\n") };
  } finally {
    console.error = original;
  }
}

// --- Le handler ---------------------------------------------------------------

Deno.test("201 : crée l'invitation avec le jeton de l'appelant et envoie le lien", async () => {
  const { d, spy } = deps();
  const res = await createHandler(d, siteUrl)(post({ ...valid, email: `  Proche.Test@Example.org ` }));
  assertEquals(res.status, 201);
  assertEquals(spy.createInvitation, [{ userToken: "jeton-appelant", careRecipientId: recipient, email }]);
  assertEquals(spy.sendEmail, [{ email, redirectTo: `${siteUrl}/?invitation=${invitationToken}` }]);
});

Deno.test("le lien garde le chemin de l'app et encode le jeton", () => {
  assertEquals(invitationLink("https://a.example/app", "a b"), "https://a.example/app?invitation=a+b");
});

Deno.test("405, 401, 400 : rien n'est créé", async () => {
  const cases: [Request, number, string][] = [
    [new Request("http://local/x"), 405, MESSAGES.method],
    [post(valid, null), 401, MESSAGES.unauthenticated],
    [post("{pas du json"), 400, MESSAGES.malformed],
    [post({ email }), 400, MESSAGES.careRecipient],
    [post({ care_recipient_id: recipient, email: "pas-une-adresse" }), 400, MESSAGES.email],
  ];
  for (const [req, status, message] of cases) {
    const { d, spy } = deps();
    const res = await createHandler(d, siteUrl)(req);
    assertEquals(res.status, status);
    assertEquals(await messageOf(res), message);
    assertEquals(spy.createInvitation.length, 0);
    assertEquals(spy.sendEmail.length, 0);
  }
});

Deno.test("la base refuse : statut et message, aucun e-mail", async () => {
  const cases: [CreateInvitationResult, number, string][] = [
    [{ ok: false, reason: "unauthenticated" }, 401, MESSAGES.unauthenticated],
    [{ ok: false, reason: "forbidden" }, 403, MESSAGES.forbidden],
    [{ ok: false, reason: "invalid_email" }, 400, MESSAGES.email],
    [{ ok: false, reason: "already_member" }, 409, MESSAGES.alreadyMember],
  ];
  for (const [result, status, message] of cases) {
    const { d, spy } = deps({ createInvitation: () => Promise.resolve(result) });
    const res = await createHandler(d, siteUrl)(post(valid));
    assertEquals(res.status, status);
    assertEquals(await messageOf(res), message);
    assertEquals(spy.sendEmail.length, 0);
  }
});

Deno.test("502 : l'e-mail ne part pas", async () => {
  for (const sendEmail of [() => Promise.resolve(false), () => Promise.reject(new Error("x"))]) {
    const { d } = deps({ sendEmail });
    const res = await createHandler(d, siteUrl)(post(valid));
    assertEquals(res.status, 502);
    assertEquals(await messageOf(res), MESSAGES.failed);
  }
});

// --- L'implémentation HTTP ----------------------------------------------------

type Call = { url: string; headers: Record<string, string>; body: unknown };

function fakeFetch(responses: Response[]) {
  const calls: Call[] = [];
  const f = (input: string | URL | Request, init?: RequestInit) => {
    calls.push({
      url: String(input),
      headers: Object.fromEntries(new Headers(init?.headers).entries()),
      body: init?.body ? JSON.parse(String(init.body)) : null,
    });
    return Promise.resolve(responses.shift() ?? new Response("{}", { status: 500 }));
  };
  return { f: f as typeof fetch, calls };
}

const config = (f: typeof fetch) => ({ supabaseUrl: "http://sb/", anonKey, serviceKey, fetch: f });

Deno.test("createInvitation appelle la RPC avec le jeton de l'appelant, jamais la clé secrète", async () => {
  const { f, calls } = fakeFetch([Response.json([{ invitation_id: "i", token: invitationToken }])]);
  const result = await supabaseDeps(config(f)).createInvitation("jeton-appelant", recipient, email);
  assertEquals(result, { ok: true, token: invitationToken });
  assertEquals(calls[0].url, "http://sb/rest/v1/rpc/create_circle_invitation");
  assertEquals(calls[0].headers.authorization, "Bearer jeton-appelant");
  assertEquals(calls[0].headers.apikey, anonKey);
  assertEquals(calls[0].body, { target_care_recipient: recipient, invitee_email: email });
});

Deno.test("createInvitation traduit les codes de la base", async () => {
  const cases: [number, string, CreateInvitationResult][] = [
    [403, "42501", { ok: false, reason: "forbidden" }],
    [400, "22023", { ok: false, reason: "invalid_email" }],
    [409, "23505", { ok: false, reason: "already_member" }],
    [401, "PGRST301", { ok: false, reason: "unauthenticated" }],
  ];
  for (const [status, code, expected] of cases) {
    const { f } = fakeFetch([Response.json({ code, message: "x" }, { status })]);
    assertEquals(await supabaseDeps(config(f)).createInvitation("t", recipient, email), expected);
  }
});

Deno.test("sendEmail : sans compte, l'invitation de l'Auth avec la clé secrète", async () => {
  const { f, calls } = fakeFetch([Response.json({ id: "u" })]);
  assert(await supabaseDeps(config(f)).sendEmail(email, `${siteUrl}/?invitation=x`));
  assertEquals(calls.length, 1);
  assertEquals(calls[0].url, `http://sb/auth/v1/invite?redirect_to=${encodeURIComponent(`${siteUrl}/?invitation=x`)}`);
  assertEquals(calls[0].headers.authorization, `Bearer ${serviceKey}`);
  assertEquals(calls[0].body, { email });
});

Deno.test("sendEmail : compte existant, un lien de connexion vers le même lien", async () => {
  const { f, calls } = fakeFetch([
    Response.json({ error_code: "email_exists" }, { status: 422 }),
    Response.json({}),
  ]);
  const { result, logs } = await captureLogs(() => supabaseDeps(config(f)).sendEmail(email, "https://a/?invitation=x"));
  assert(result);
  assertEquals(calls[1].url, `http://sb/auth/v1/otp?redirect_to=${encodeURIComponent("https://a/?invitation=x")}`);
  assertEquals(calls[1].body, { email, create_user: false });
  assert(!logs.includes(email));
});

Deno.test("sendEmail : une autre erreur de l'Auth, rien n'est envoyé ni journalisé de sensible", async () => {
  const { f, calls } = fakeFetch([Response.json({ error_code: "over_email_send_rate_limit" }, { status: 429 })]);
  const { result, logs } = await captureLogs(() => supabaseDeps(config(f)).sendEmail(email, "https://a/?invitation=x"));
  assertEquals(result, false);
  assertEquals(calls.length, 1);
  for (const secret of [email, serviceKey, "invitation=x"]) assert(!logs.includes(secret));
});

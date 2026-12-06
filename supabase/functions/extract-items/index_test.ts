import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import {
  createHandler,
  type Deps,
  ExpiredSessionError,
  MAX_BODY_BYTES,
  MAX_TEXT_LENGTH,
  membershipViaRpc,
  OPENROUTER_URL,
} from "./index.ts";

const recipient = "8a0c6f0e-3b7d-4c1a-9f2e-1d2c3b4a5f60";
// Texte inventé, sans donnée réelle.
const text =
  "Acheter du pain demain et rendez-vous chez le dentiste mardi à 10 h. J'ai payé 12,50 euros de pharmacie.";

const nominal = {
  tasks: [
    { title: "Acheter du pain", type: "course", due_at: "2026-12-06" },
    { title: "Dentiste", type: "rdv", due_at: "2026-12-08T10:00:00", note: "Prévoir la carte" },
  ],
  expenses: [{ title: "Pharmacie", amount: 12.5, date: "2026-12-05" }],
};

function modelReply(content: string, status = 200): Response {
  return new Response(JSON.stringify({ choices: [{ message: { content } }] }), { status });
}

type Call = { url: string; body: Record<string, unknown>; headers: Headers; redirect?: RequestRedirect };

function deps(
  over: Partial<Deps> = {},
  reply: () => Response = () => modelReply(JSON.stringify(nominal)),
) {
  const calls: Call[] = [];
  const memberChecks: { token: string; id: string }[] = [];
  const d: Deps = {
    apiKey: "cle-de-test",
    now: () => new Date("2026-12-05T09:00:00Z"),
    isMember: (token, id) => {
      memberChecks.push({ token, id });
      return Promise.resolve(true);
    },
    fetch: (input, init) => {
      calls.push({
        url: String(input),
        body: JSON.parse(String(init?.body)),
        headers: new Headers(init?.headers),
        redirect: init?.redirect,
      });
      return Promise.resolve(reply());
    },
    ...over,
  };
  return { d, calls, memberChecks };
}

function post(body: unknown, token: string | null = "jeton-appelant"): Request {
  const headers: Record<string, string> = { "content-type": "application/json" };
  if (token) headers.authorization = `Bearer ${token}`;
  return new Request("http://local/extract-items", {
    method: "POST",
    headers,
    body: JSON.stringify(body),
  });
}

async function errorOf(res: Response): Promise<string> {
  const json = await res.json();
  assert(typeof json.error === "string" && json.error.length > 0);
  return json.error;
}

Deno.test("refuse une autre méthode que POST", async () => {
  const { d } = deps();
  const res = await createHandler(d)(new Request("http://local/extract-items"));
  assertEquals(res.status, 405);
  await errorOf(res);
});

Deno.test("refuse sans jeton (401) sans appeler le modèle", async () => {
  const { d, calls, memberChecks } = deps();
  const res = await createHandler(d)(post({ care_recipient_id: recipient, text }, null));
  assertEquals(res.status, 401);
  await errorOf(res);
  assertEquals(calls.length, 0);
  assertEquals(memberChecks.length, 0);
});

Deno.test("refuse un en-tête Authorization sans Bearer (401)", async () => {
  const { d } = deps();
  const req = new Request("http://local/x", {
    method: "POST",
    headers: { authorization: "Basic abc" },
    body: JSON.stringify({ care_recipient_id: recipient, text }),
  });
  assertEquals((await createHandler(d)(req)).status, 401);
});

const invalidInputs: [string, unknown][] = [
  ["JSON illisible", "pas du json"],
  ["identifiant absent", { text }],
  ["identifiant qui n'est pas un uuid", { care_recipient_id: "123", text }],
  ["texte absent", { care_recipient_id: recipient }],
  ["texte vide", { care_recipient_id: recipient, text: "   " }],
  ["texte qui n'est pas une chaîne", { care_recipient_id: recipient, text: 42 }],
];
for (const [name, body] of invalidInputs) {
  Deno.test(`refuse une entrée invalide (400) : ${name}`, async () => {
    const { d, calls } = deps();
    const req = typeof body === "string"
      ? new Request("http://local/x", {
        method: "POST",
        headers: { authorization: "Bearer t" },
        body,
      })
      : post(body);
    const res = await createHandler(d)(req);
    assertEquals(res.status, 400);
    await errorOf(res);
    assertEquals(calls.length, 0);
  });
}

Deno.test("refuse un texte de plus de 4 000 caractères (400), accepte 4 000", async () => {
  assertEquals(MAX_TEXT_LENGTH, 4000);
  const { d, calls } = deps();
  const tooLong = await createHandler(d)(
    post({ care_recipient_id: recipient, text: "a".repeat(4001) }),
  );
  assertEquals(tooLong.status, 400);
  await errorOf(tooLong);
  assertEquals(calls.length, 0);
  const max = await createHandler(d)(post({ care_recipient_id: recipient, text: "a".repeat(4000) }));
  assertEquals(max.status, 200);
});

Deno.test("refuse un non-membre du cercle (403) sans appeler le modèle", async () => {
  const { d, calls } = deps({ isMember: () => Promise.resolve(false) });
  const res = await createHandler(d)(post({ care_recipient_id: recipient, text }));
  assertEquals(res.status, 403);
  await errorOf(res);
  assertEquals(calls.length, 0);
});

Deno.test("le contrôle d'appartenance reçoit le jeton de l'appelant", async () => {
  const { d, memberChecks } = deps();
  await createHandler(d)(post({ care_recipient_id: recipient, text }));
  assertEquals(memberChecks, [{ token: "jeton-appelant", id: recipient }]);
});

Deno.test("contrôle d'appartenance en panne : 502 sans appeler le modèle", async () => {
  const { d, calls } = deps({ isMember: () => Promise.reject(new Error("panne")) });
  const res = await createHandler(d)(post({ care_recipient_id: recipient, text }));
  assertEquals(res.status, 502);
  await errorOf(res);
  assertEquals(calls.length, 0);
});

Deno.test("OpenRouter en erreur : 502 avec une phrase", async () => {
  const { d } = deps({}, () => new Response("boom", { status: 500 }));
  const res = await createHandler(d)(post({ care_recipient_id: recipient, text }));
  assertEquals(res.status, 502);
  await errorOf(res);
});

Deno.test("OpenRouter injoignable : 502", async () => {
  const { d } = deps({ fetch: () => Promise.reject(new TypeError("réseau")) });
  const res = await createHandler(d)(post({ care_recipient_id: recipient, text }));
  assertEquals(res.status, 502);
  await errorOf(res);
});

const invalidReplies: [string, string][] = [
  ["JSON cassé", "{tasks: ["],
  ["listes absentes", JSON.stringify({ tasks: [] })],
  ["type inconnu", JSON.stringify({ tasks: [{ title: "x", type: "promenade" }], expenses: [] })],
  ["titre vide", JSON.stringify({ tasks: [{ title: " ", type: "rdv" }], expenses: [] })],
  ["montant négatif", JSON.stringify({ tasks: [], expenses: [{ title: "x", amount: -3 }] })],
  ["montant nul", JSON.stringify({ tasks: [], expenses: [{ title: "x", amount: 0 }] })],
  ["montant texte", JSON.stringify({ tasks: [], expenses: [{ title: "x", amount: "12" }] })],
  [
    "date invalide",
    JSON.stringify({ tasks: [{ title: "x", type: "rdv", due_at: "mardi" }], expenses: [] }),
  ],
  [
    "date impossible",
    JSON.stringify({ tasks: [], expenses: [{ title: "x", amount: 1, date: "2026-13-45" }] }),
  ],
  [
    "note qui n'est pas une chaîne",
    JSON.stringify({ tasks: [{ title: "x", type: "rdv", note: 3 }], expenses: [] }),
  ],
];
for (const [name, content] of invalidReplies) {
  Deno.test(`réponse du modèle invalide (502) : ${name}`, async () => {
    const { d } = deps({}, () => modelReply(content));
    const res = await createHandler(d)(post({ care_recipient_id: recipient, text }));
    assertEquals(res.status, 502);
    await errorOf(res);
  });
}

Deno.test("cas nominal : renvoie la forme attendue par l'app", async () => {
  const { d } = deps();
  const res = await createHandler(d)(post({ care_recipient_id: recipient, text }));
  assertEquals(res.status, 200);
  assertEquals(await res.json(), nominal);
});

Deno.test("cas nominal : retire les champs inconnus et les champs optionnels nuls", async () => {
  const content = JSON.stringify({
    tasks: [{ title: " Courses ", type: "course", due_at: null, note: null, extra: "x" }],
    expenses: [{ title: "Taxi", amount: 20, date: null }],
    extra: true,
  });
  const { d } = deps({}, () => modelReply("```json\n" + content + "\n```"));
  const res = await createHandler(d)(post({ care_recipient_id: recipient, text }));
  assertEquals(res.status, 200);
  assertEquals(await res.json(), {
    tasks: [{ title: "Courses", type: "course" }],
    expenses: [{ title: "Taxi", amount: 20 }],
  });
});

Deno.test("la requête à OpenRouter refuse la conservation des données", async () => {
  const { d, calls } = deps();
  await createHandler(d)(post({ care_recipient_id: recipient, text }));
  assertEquals(calls.length, 1);
  const [call] = calls;
  assertEquals(call.url, OPENROUTER_URL);
  assertEquals(call.redirect, "error");
  assertEquals((call.body.provider as Record<string, unknown>).data_collection, "deny");
  assertEquals(call.headers.get("authorization"), "Bearer cle-de-test");
  assert((call.body.temperature as number) <= 0.2);
  const messages = call.body.messages as { role: string; content: string }[];
  assertEquals(messages[0].role, "system");
  assert(messages[0].content.includes("2026-12-05"), "la date du jour est donnée au modèle");
  assertEquals(messages[1], { role: "user", content: text });
});

Deno.test("membershipViaRpc interroge is_in_circle avec le jeton de l'appelant", async () => {
  const seen: Call[] = [];
  const check = membershipViaRpc("https://api.local", "cle-publishable", (input, init) => {
    seen.push({
      url: String(input),
      body: JSON.parse(String(init?.body)),
      headers: new Headers(init?.headers),
      redirect: init?.redirect,
    });
    return Promise.resolve(new Response("true", { status: 200 }));
  });
  assertEquals(await check("jeton-appelant", recipient), true);
  assertEquals(seen[0].url, "https://api.local/rest/v1/rpc/is_in_circle");
  assertEquals(seen[0].redirect, "error");
  assertEquals(seen[0].headers.get("authorization"), "Bearer jeton-appelant");
  assertEquals(seen[0].headers.get("apikey"), "cle-publishable");
  assertEquals(seen[0].body, { target_care_recipient: recipient });
});

Deno.test("membershipViaRpc : false si la base répond false ou refuse le jeton", async () => {
  const answer = (body: string, status: number) =>
    membershipViaRpc("https://api.local", "k", () => Promise.resolve(new Response(body, { status })));
  assertEquals(await answer("false", 200)("t", recipient), false);
  assertEquals(await answer("{}", 403)("t", recipient), false);
  let failed = false;
  try {
    await answer("oups", 500)("t", recipient);
  } catch {
    failed = true;
  }
  assert(failed, "une base en panne lève une erreur, traduite en 502 par le handler");
});

Deno.test("membershipViaRpc : un jeton refusé par la base (401) signale une session expirée", async () => {
  const check = membershipViaRpc("https://api.local", "k", () => Promise.resolve(new Response("{}", { status: 401 })));
  let error: unknown;
  try {
    await check("jeton-expire", recipient);
  } catch (e) {
    error = e;
  }
  assert(error instanceof ExpiredSessionError, "un 401 de la base n'est pas un refus d'accès au cercle");
});

Deno.test("session expirée : 401 avec une phrase, sans appeler le modèle", async () => {
  const { d, calls } = deps({ isMember: () => Promise.reject(new ExpiredSessionError()) });
  const res = await createHandler(d)(post({ care_recipient_id: recipient, text }));
  assertEquals(res.status, 401);
  assertEquals(await errorOf(res), "Ta session a expiré, reconnecte-toi.");
  assertEquals(calls.length, 0);
});

Deno.test("sans clé OpenRouter configurée : 500 sans appel", async () => {
  const { d, calls } = deps({ apiKey: undefined });
  const res = await createHandler(d)(post({ care_recipient_id: recipient, text }));
  assertEquals(res.status, 500);
  await errorOf(res);
  assertEquals(calls.length, 0);
});

Deno.test("toutes les réponses JSON incluent cache-control: no-store", async () => {
  const { d } = deps();
  const ok = await createHandler(d)(post({ care_recipient_id: recipient, text }));
  assertEquals(ok.status, 200);
  assertEquals(ok.headers.get("cache-control"), "no-store");

  const methodErr = await createHandler(d)(new Request("http://local/extract-items"));
  assertEquals(methodErr.status, 405);
  assertEquals(methodErr.headers.get("cache-control"), "no-store");

  const authErr = await createHandler(d)(post({ care_recipient_id: recipient, text }, null));
  assertEquals(authErr.status, 401);
  assertEquals(authErr.headers.get("cache-control"), "no-store");

  const badInput = await createHandler(d)(post({ care_recipient_id: "123", text }));
  assertEquals(badInput.status, 400);
  assertEquals(badInput.headers.get("cache-control"), "no-store");

  const { d: noKey } = deps({ apiKey: undefined });
  const serverErr = await createHandler(noKey)(post({ care_recipient_id: recipient, text }));
  assertEquals(serverErr.status, 500);
  assertEquals(serverErr.headers.get("cache-control"), "no-store");
});

Deno.test("refuse un corps de requête de plus de 32 Ko (400) sans appeler le modèle", async () => {
  // Le texte reste court : seul un champ en trop alourdit le corps. Sans la limite,
  // la demande serait valide ; le refus ne vient donc pas de MAX_TEXT_LENGTH.
  const withPadding = (size: number) =>
    JSON.stringify({ care_recipient_id: recipient, text, padding: "x".repeat(size) });
  const request = (body: string) =>
    new Request("http://local/extract-items", {
      method: "POST",
      headers: {
        authorization: "Bearer jeton-appelant",
        "content-type": "application/json",
      },
      body,
    });
  const small = await createHandler(deps().d)(request(withPadding(MAX_BODY_BYTES - 1024)));
  assertEquals(small.status, 200);

  const { d, calls, memberChecks } = deps();
  const res = await createHandler(d)(request(withPadding(MAX_BODY_BYTES)));
  assertEquals(res.status, 400);
  assertEquals(res.headers.get("cache-control"), "no-store");
  await errorOf(res);
  assertEquals(calls.length, 0);
  assertEquals(memberChecks.length, 0);
});

Deno.test("refuse un en-tête content-length supérieur à 32 Ko (400)", async () => {
  const { d, calls, memberChecks } = deps();
  const res = await createHandler(d)(
    new Request("http://local/extract-items", {
      method: "POST",
      headers: {
        authorization: "Bearer jeton-appelant",
        "content-type": "application/json",
        "content-length": String(MAX_BODY_BYTES + 1),
      },
      body: JSON.stringify({ care_recipient_id: recipient, text }),
    }),
  );
  assertEquals(res.status, 400);
  assertEquals(res.headers.get("cache-control"), "no-store");
  await errorOf(res);
  assertEquals(calls.length, 0);
  assertEquals(memberChecks.length, 0);
});

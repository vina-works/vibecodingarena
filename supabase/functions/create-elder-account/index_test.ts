import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import {
  createHandler,
  type CreateUserResult,
  type Deps,
  MAX_BODY_BYTES,
  MESSAGES,
  supabaseDeps,
} from "./index.ts";

// Valeurs inventées, sans donnée réelle.
const recipient = "8a0c6f0e-3b7d-4c1a-9f2e-1d2c3b4a5f60";
const caller = "11111111-2222-4333-8444-555555555555";
const created = "99999999-8888-4777-8666-555555555555";
const email = "aine.test@example.org";
const password = "motdepasse-de-test";
const serviceKey = "cle-secrete-de-test";
const anonKey = "cle-publique-de-test";

type Spy = {
  createUser: { email: string; password: string }[];
  createdFor: string[];
  linkAccount: { careRecipientId: string; accountId: string }[];
  deleteUser: string[];
  isPrincipal: { token: string; callerId: string; careRecipientId: string }[];
  /** Appels de reprise, dans l'ordre : `find`, `traces:<id>`, `password:<id>`. */
  recovery: string[];
};

function deps(over: Partial<Deps> = {}) {
  const spy: Spy = {
    createUser: [],
    createdFor: [],
    linkAccount: [],
    deleteUser: [],
    isPrincipal: [],
    recovery: [],
  };
  const d: Deps = {
    callerId: (token) => Promise.resolve(token === "jeton-appelant" ? caller : null),
    isPrincipal: (token, callerId, careRecipientId) => {
      spy.isPrincipal.push({ token, callerId, careRecipientId });
      return Promise.resolve(true);
    },
    linkedAccount: () => Promise.resolve(null),
    createUser: (email, password, careRecipientId) => {
      spy.createUser.push({ email, password });
      spy.createdFor.push(careRecipientId);
      return Promise.resolve({ ok: true, id: created } as CreateUserResult);
    },
    // Par défaut aucun compte n'est retrouvé : « e-mail déjà pris » reste un 409.
    findUserByEmail: () => {
      spy.recovery.push("find");
      return Promise.resolve(null);
    },
    hasTraces: (id) => {
      spy.recovery.push(`traces:${id}`);
      return Promise.resolve(false);
    },
    setPassword: (id) => {
      spy.recovery.push(`password:${id}`);
      return Promise.resolve("ok" as const);
    },
    linkAccount: (careRecipientId, accountId) => {
      spy.linkAccount.push({ careRecipientId, accountId });
      return Promise.resolve(1);
    },
    deleteUser: (id) => {
      spy.deleteUser.push(id);
      return Promise.resolve();
    },
    ...over,
  };
  return { d, spy };
}

const valid = { care_recipient_id: recipient, email, password };

function post(body: unknown, token: string | null = "jeton-appelant"): Request {
  const headers: Record<string, string> = { "content-type": "application/json" };
  if (token) headers.authorization = `Bearer ${token}`;
  return new Request("http://local/create-elder-account", {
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

/** Capte les journaux pour prouver qu'aucune donnée sensible n'y passe. */
async function captureLogs<T>(fn: () => Promise<T>): Promise<{ result: T; logs: string }> {
  const lines: string[] = [];
  const original = { error: console.error, log: console.log, warn: console.warn };
  const record = (...args: unknown[]) => lines.push(args.map(String).join(" "));
  console.error = record;
  console.log = record;
  console.warn = record;
  try {
    return { result: await fn(), logs: lines.join("\n") };
  } finally {
    Object.assign(console, original);
  }
}

function assertNoSecrets(logs: string) {
  for (const secret of [email, password, serviceKey]) {
    assert(!logs.includes(secret), `les journaux contiennent « ${secret} »`);
  }
}

// --- Le handler ---------------------------------------------------------------

Deno.test("201 : l'aidant principal crée le compte et le lie", async () => {
  const { d, spy } = deps();
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 201);
  assertEquals(await res.json(), { account_id: created });
  assertEquals(spy.isPrincipal, [{ token: "jeton-appelant", callerId: caller, careRecipientId: recipient }]);
  assertEquals(spy.createUser, [{ email, password }]);
  assertEquals(spy.linkAccount, [{ careRecipientId: recipient, accountId: created }]);
  assertEquals(spy.deleteUser, []);
});

Deno.test("201 : l'e-mail est nettoyé de ses espaces, pas le mot de passe", async () => {
  const { d, spy } = deps();
  const res = await createHandler(d)(
    post({ care_recipient_id: recipient, email: `  ${email} `, password: ` ${password} ` }),
  );
  assertEquals(res.status, 201);
  assertEquals(spy.createUser, [{ email, password: ` ${password} ` }]);
});

Deno.test("405 : refuse une autre méthode que POST", async () => {
  const { d } = deps();
  const res = await createHandler(d)(new Request("http://local/create-elder-account"));
  assertEquals(res.status, 405);
  await messageOf(res);
});

Deno.test("401 : refuse sans jeton, sans rien créer", async () => {
  const { d, spy } = deps();
  const res = await createHandler(d)(post(valid, null));
  assertEquals(res.status, 401);
  assertEquals(await messageOf(res), MESSAGES.unauthenticated);
  assertEquals(spy.isPrincipal.length, 0);
  assertEquals(spy.createUser.length, 0);
});

Deno.test("401 : refuse un en-tête Authorization sans Bearer", async () => {
  const { d, spy } = deps();
  const req = new Request("http://local/x", {
    method: "POST",
    headers: { authorization: "Basic abc" },
    body: JSON.stringify(valid),
  });
  assertEquals((await createHandler(d)(req)).status, 401);
  assertEquals(spy.createUser.length, 0);
});

Deno.test("401 : refuse un jeton invalide, sans rien créer", async () => {
  const { d, spy } = deps();
  const res = await createHandler(d)(post(valid, "jeton-invalide"));
  assertEquals(res.status, 401);
  assertEquals(await messageOf(res), MESSAGES.unauthenticated);
  assertEquals(spy.isPrincipal.length, 0);
  assertEquals(spy.createUser.length, 0);
});

Deno.test("502 : l'Auth ne répond pas pour vérifier le jeton", async () => {
  const { d, spy } = deps({ callerId: () => Promise.reject(new Error("réseau")) });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 502);
  await messageOf(res);
  assertEquals(spy.createUser.length, 0);
});

const invalidInputs: [string, unknown, string][] = [
  ["JSON illisible", "pas du json", MESSAGES.malformed],
  ["corps qui est une liste", [valid], MESSAGES.malformed],
  ["identifiant absent", { email, password }, MESSAGES.careRecipient],
  ["identifiant qui n'est pas un uuid", { ...valid, care_recipient_id: "123" }, MESSAGES.careRecipient],
  ["e-mail absent", { care_recipient_id: recipient, password }, MESSAGES.email],
  ["e-mail sans arobase", { ...valid, email: "aine.example.org" }, MESSAGES.email],
  ["e-mail sans domaine", { ...valid, email: "aine@example" }, MESSAGES.email],
  ["e-mail avec un espace", { ...valid, email: "ai ne@example.org" }, MESSAGES.email],
  ["e-mail avec deux points de suite", { ...valid, email: "jean@gmail..com" }, MESSAGES.email],
  ["e-mail qui finit par un point", { ...valid, email: "jean@gmail.com." }, MESSAGES.email],
  ["e-mail avec un accent", { ...valid, email: "hélène@orange.fr" }, MESSAGES.email],
  ["e-mail avec un point en tête", { ...valid, email: ".jean@orange.fr" }, MESSAGES.email],
  ["e-mail trop long", { ...valid, email: `${"a".repeat(250)}@example.org` }, MESSAGES.email],
  ["mot de passe absent", { care_recipient_id: recipient, email }, MESSAGES.passwordShort],
  ["mot de passe de 7 caractères", { ...valid, password: "1234567" }, MESSAGES.passwordShort],
  ["mot de passe qui n'est pas une chaîne", { ...valid, password: 12345678 }, MESSAGES.passwordShort],
  ["mot de passe de plus de 72 octets", { ...valid, password: "é".repeat(37) }, MESSAGES.passwordLong],
];
for (const [name, body, message] of invalidInputs) {
  Deno.test(`400 : refuse une entrée invalide, ${name}`, async () => {
    const { d, spy } = deps();
    const res = await createHandler(d)(post(body));
    assertEquals(res.status, 400);
    assertEquals(await messageOf(res), message);
    assertEquals(spy.isPrincipal.length, 0);
    assertEquals(spy.createUser.length, 0);
  });
}

Deno.test("201 : accepte une adresse avec un plus et un sous-domaine", async () => {
  const { d } = deps();
  const res = await createHandler(d)(post({ ...valid, email: "jean.dupont+aine@mail.orange.fr" }));
  assertEquals(res.status, 201);
});

Deno.test("201 : accepte un mot de passe de 8 caractères pile", async () => {
  const { d } = deps();
  const res = await createHandler(d)(post({ ...valid, password: "12345678" }));
  assertEquals(res.status, 201);
});

Deno.test("403 : un compte qui n'est pas aidant principal ne crée rien", async () => {
  const { d, spy } = deps({ isPrincipal: () => Promise.resolve(false) });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 403);
  assertEquals(await messageOf(res), MESSAGES.forbidden);
  assertEquals(spy.createUser.length, 0);
  assertEquals(spy.linkAccount.length, 0);
});

Deno.test("502 : la vérification du rôle échoue, rien n'est créé", async () => {
  const { d, spy } = deps({ isPrincipal: () => Promise.reject(new Error("réseau")) });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 502);
  assertEquals(spy.createUser.length, 0);
});

Deno.test("409 : la personne aidée a déjà un compte, aucun utilisateur créé", async () => {
  const { d, spy } = deps({ linkedAccount: () => Promise.resolve(caller) });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 409);
  assertEquals(await messageOf(res), MESSAGES.alreadyLinked);
  assertEquals(spy.createUser.length, 0);
  assertEquals(spy.linkAccount.length, 0);
  assertEquals(spy.deleteUser.length, 0);
});

Deno.test("500 : account_id illisible (migration absente), aucun utilisateur créé", async () => {
  const { d, spy } = deps({ linkedAccount: () => Promise.reject(new Error("PGRST")) });
  const { result: res, logs } = await captureLogs(() => createHandler(d)(post(valid)));
  assertEquals(res.status, 500);
  await messageOf(res);
  assertEquals(spy.createUser.length, 0);
  assertNoSecrets(logs);
});

Deno.test("409 : l'e-mail est déjà pris, rien n'est lié", async () => {
  const { d, spy } = deps({
    createUser: () => Promise.resolve({ ok: false, reason: "email_taken" }),
  });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 409);
  assertEquals(await messageOf(res), MESSAGES.emailTaken);
  assertEquals(spy.linkAccount.length, 0);
  assertEquals(spy.deleteUser.length, 0);
});

// --- Reprise d'un compte orphelin (#104) -------------------------------------

const taken = (): Promise<CreateUserResult> =>
  Promise.resolve({ ok: false, reason: "email_taken" });
const orphan = { id: created, elderFor: recipient, signedIn: false };

Deno.test("201 : un compte orphelin créé pour cette personne aidée est repris et lié", async () => {
  const { d, spy } = deps({
    createUser: taken,
    findUserByEmail: () => Promise.resolve(orphan),
  });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 201);
  assertEquals(await res.json(), { account_id: created });
  // Le mot de passe saisi cette fois remplace celui du premier essai, avant la liaison.
  assertEquals(spy.recovery, [`traces:${created}`, `password:${created}`]);
  assertEquals(spy.linkAccount, [{ careRecipientId: recipient, accountId: created }]);
  assertEquals(spy.deleteUser, []);
});

Deno.test("201 : la création marque le compte avec la personne aidée", async () => {
  const { d, spy } = deps();
  await createHandler(d)(post(valid));
  assertEquals(spy.createdFor, [recipient]);
});

const notRecoverable: [string, Partial<Deps>][] = [
  ["aucun utilisateur trouvé", { findUserByEmail: () => Promise.resolve(null) }],
  [
    "compte qui n'a pas été créé par cette fonction",
    { findUserByEmail: () => Promise.resolve({ ...orphan, elderFor: null }) },
  ],
  [
    "compte créé pour une autre personne aidée",
    {
      findUserByEmail: () =>
        Promise.resolve({ ...orphan, elderFor: "7b1d2c3e-4f5a-4b6c-8d7e-9f0a1b2c3d4e" }),
    },
  ],
  [
    "compte déjà utilisé pour se connecter",
    { findUserByEmail: () => Promise.resolve({ ...orphan, signedIn: true }) },
  ],
  [
    "compte qui sert déjà à quelqu'un",
    {
      findUserByEmail: () => Promise.resolve(orphan),
      hasTraces: () => Promise.resolve(true),
    },
  ],
];
for (const [name, over] of notRecoverable) {
  Deno.test(`409 : pas de reprise, ${name}`, async () => {
    const { d, spy } = deps({ createUser: taken, ...over });
    const res = await createHandler(d)(post(valid));
    assertEquals(res.status, 409);
    assertEquals(await messageOf(res), MESSAGES.emailTaken);
    assertEquals(spy.linkAccount.length, 0);
    assertEquals(spy.deleteUser.length, 0);
    assert(!spy.recovery.some((c) => c.startsWith("password:")), "mot de passe retouché");
  });
}

Deno.test("502 : la recherche du compte échoue, rien n'est lié ni supprimé", async () => {
  const { d, spy } = deps({
    createUser: taken,
    findUserByEmail: () => Promise.reject(new Error("réseau")),
  });
  const { result: res, logs } = await captureLogs(() => createHandler(d)(post(valid)));
  assertEquals(res.status, 502);
  assertEquals(await messageOf(res), MESSAGES.failed);
  assertEquals(spy.linkAccount.length, 0);
  assertEquals(spy.deleteUser.length, 0);
  assertNoSecrets(logs);
});

Deno.test("502 : la vérification des traces échoue, rien n'est lié", async () => {
  const { d, spy } = deps({
    createUser: taken,
    findUserByEmail: () => Promise.resolve(orphan),
    hasTraces: () => Promise.reject(new Error("base")),
  });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 502);
  assertEquals(spy.linkAccount.length, 0);
  assertEquals(spy.deleteUser.length, 0);
});

Deno.test("400 : le mot de passe est trop faible pour l'Auth, rien n'est lié", async () => {
  const { d, spy } = deps({
    createUser: taken,
    findUserByEmail: () => Promise.resolve(orphan),
    setPassword: () => Promise.resolve("weak_password"),
  });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 400);
  assertEquals(await messageOf(res), MESSAGES.passwordWeak);
  assertEquals(spy.linkAccount.length, 0);
  assertEquals(spy.deleteUser.length, 0);
});

Deno.test("502 : le mot de passe ne peut pas être remplacé, rien n'est lié", async () => {
  const { d, spy } = deps({
    createUser: taken,
    findUserByEmail: () => Promise.resolve(orphan),
    setPassword: () => Promise.reject(new Error("auth")),
  });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 502);
  assertEquals(spy.linkAccount.length, 0);
  assertEquals(spy.deleteUser.length, 0);
});

Deno.test("409 : un compte a été lié entre-temps, le compte repris n'est PAS supprimé", async () => {
  const { d, spy } = deps({
    createUser: taken,
    findUserByEmail: () => Promise.resolve(orphan),
    linkAccount: () => Promise.resolve(0),
  });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 409);
  assertEquals(await messageOf(res), MESSAGES.alreadyLinked);
  assertEquals(spy.deleteUser, []);
});

Deno.test("500 : la liaison échoue, le compte repris n'est PAS supprimé", async () => {
  const { d, spy } = deps({
    createUser: taken,
    findUserByEmail: () => Promise.resolve(orphan),
    linkAccount: () => Promise.reject(new Error("base")),
  });
  const { result: res, logs } = await captureLogs(() => createHandler(d)(post(valid)));
  assertEquals(res.status, 500);
  assertEquals(await messageOf(res), MESSAGES.failed);
  assertEquals(spy.deleteUser, []);
  assertNoSecrets(logs);
});

Deno.test("400 : l'Auth juge le mot de passe trop faible", async () => {
  const { d, spy } = deps({
    createUser: () => Promise.resolve({ ok: false, reason: "weak_password" }),
  });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 400);
  assertEquals(await messageOf(res), MESSAGES.passwordWeak);
  assertEquals(spy.linkAccount.length, 0);
});

Deno.test("400 : l'Auth juge l'adresse invalide", async () => {
  const { d, spy } = deps({
    createUser: () => Promise.resolve({ ok: false, reason: "invalid_email" }),
  });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 400);
  assertEquals(await messageOf(res), MESSAGES.email);
  assertEquals(spy.linkAccount.length, 0);
});

Deno.test("500 : l'Auth refuse pour une autre raison", async () => {
  const { d, spy } = deps({
    createUser: () => Promise.resolve({ ok: false, reason: "failed" }),
  });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 500);
  assertEquals(spy.linkAccount.length, 0);
});

Deno.test("502 : l'Auth ne répond pas à la création", async () => {
  const { d, spy } = deps({ createUser: () => Promise.reject(new Error("réseau")) });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 502);
  assertEquals(spy.linkAccount.length, 0);
});

Deno.test("409 : un compte a été lié entre-temps, l'utilisateur créé est supprimé", async () => {
  const { d, spy } = deps({ linkAccount: () => Promise.resolve(0) });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 409);
  assertEquals(await messageOf(res), MESSAGES.alreadyLinked);
  assertEquals(spy.deleteUser, [created]);
});

Deno.test("500 : la liaison échoue, l'utilisateur créé est supprimé", async () => {
  const { d, spy } = deps({ linkAccount: () => Promise.reject(new Error("base")) });
  const { result: res, logs } = await captureLogs(() => createHandler(d)(post(valid)));
  assertEquals(res.status, 500);
  assertEquals(await messageOf(res), MESSAGES.failed);
  assertEquals(spy.deleteUser, [created]);
  assertNoSecrets(logs);
});

Deno.test("500 : la liaison et la suppression échouent, l'identifiant seul est journalisé", async () => {
  const { d } = deps({
    linkAccount: () => Promise.reject(new Error("base")),
    deleteUser: () => Promise.reject(new Error("auth")),
  });
  const { result: res, logs } = await captureLogs(() => createHandler(d)(post(valid)));
  assertEquals(res.status, 500);
  await messageOf(res);
  assert(logs.includes(created), "l'identifiant à nettoyer doit apparaître");
  assertNoSecrets(logs);
});

// --- L'implémentation HTTP (fetch simulé, aucun réseau) -----------------------

type Call = {
  url: URL;
  method: string;
  headers: Headers;
  body: unknown;
  redirect?: RequestRedirect;
};

function fakeFetch(routes: (call: Call) => Response) {
  const calls: Call[] = [];
  const doFetch: typeof fetch = (input, init) => {
    const call: Call = {
      url: new URL(String(input)),
      method: init?.method ?? "GET",
      headers: new Headers(init?.headers),
      body: init?.body ? JSON.parse(String(init.body)) : undefined,
      redirect: init?.redirect,
    };
    calls.push(call);
    return Promise.resolve(routes(call));
  };
  return { calls, doFetch };
}

const jsonRes = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });

function http(routes: (call: Call) => Response) {
  const { calls, doFetch } = fakeFetch(routes);
  const d = supabaseDeps({ supabaseUrl: "http://kong:8000/", anonKey, serviceKey, fetch: doFetch });
  return { d, calls };
}

Deno.test("http : le jeton est vérifié avec la clé publique, pas la clé secrète", async () => {
  const { d, calls } = http(() => jsonRes(200, { id: caller }));
  assertEquals(await d.callerId("jeton-appelant"), caller);
  assertEquals(calls[0].url.href, "http://kong:8000/auth/v1/user");
  assertEquals(calls[0].headers.get("authorization"), "Bearer jeton-appelant");
  assertEquals(calls[0].headers.get("apikey"), anonKey);
});

for (const status of [401, 403]) {
  Deno.test(`http : un jeton refusé (${status}) ne donne aucun appelant`, async () => {
    const { d } = http(() => jsonRes(status, { msg: "invalid JWT" }));
    assertEquals(await d.callerId("x"), null);
  });
}

Deno.test("http : le rôle est lu avec le jeton de l'appelant, membre accepté seulement", async () => {
  const { d, calls } = http(() => jsonRes(200, [{ id: "x" }]));
  assertEquals(await d.isPrincipal("jeton-appelant", caller, recipient), true);
  const { url, headers } = calls[0];
  assertEquals(url.pathname, "/rest/v1/circle_members");
  assertEquals(url.searchParams.get("care_recipient_id"), `eq.${recipient}`);
  assertEquals(url.searchParams.get("profile_id"), `eq.${caller}`);
  assertEquals(url.searchParams.get("role"), "eq.principal");
  assertEquals(url.searchParams.get("joined_at"), "not.is.null");
  assertEquals(headers.get("authorization"), "Bearer jeton-appelant");
  assertEquals(headers.get("apikey"), anonKey);
});

Deno.test("http : aucune ligne principal, pas aidant principal", async () => {
  const { d } = http(() => jsonRes(200, []));
  assertEquals(await d.isPrincipal("t", caller, recipient), false);
});

Deno.test("http : account_id est lu avec la clé secrète", async () => {
  const { d, calls } = http(() => jsonRes(200, [{ account_id: caller }]));
  assertEquals(await d.linkedAccount(recipient), caller);
  assertEquals(calls[0].url.pathname, "/rest/v1/care_recipients");
  assertEquals(calls[0].url.searchParams.get("id"), `eq.${recipient}`);
  assertEquals(calls[0].headers.get("authorization"), `Bearer ${serviceKey}`);
});

Deno.test("http : account_id vide, aucun compte lié", async () => {
  const { d } = http(() => jsonRes(200, [{ account_id: null }]));
  assertEquals(await d.linkedAccount(recipient), null);
});

Deno.test("http : colonne account_id absente, la lecture échoue", async () => {
  const { d } = http(() => jsonRes(400, { code: "42703" }));
  let failed = false;
  try {
    await d.linkedAccount(recipient);
  } catch {
    failed = true;
  }
  assert(failed);
});

Deno.test("http : l'utilisateur est créé avec l'e-mail confirmé et la personne aidée en marque", async () => {
  const { d, calls } = http(() => jsonRes(200, { id: created }));
  assertEquals(await d.createUser(email, password, recipient), { ok: true, id: created });
  const { url, method, headers, body } = calls[0];
  assertEquals(url.pathname, "/auth/v1/admin/users");
  assertEquals(method, "POST");
  assertEquals(headers.get("authorization"), `Bearer ${serviceKey}`);
  assertEquals(headers.get("apikey"), serviceKey);
  assertEquals(body, {
    email,
    password,
    email_confirm: true,
    app_metadata: { elder_for: recipient },
  });
});

const authErrors: [string, number, unknown, CreateUserResult][] = [
  ["email_exists", 422, { code: 422, error_code: "email_exists", msg: `${email} existe` }, {
    ok: false,
    reason: "email_taken",
  }],
  ["ancien message « already been registered »", 422, {
    code: 422,
    msg: "A user with this email address has already been registered",
  }, { ok: false, reason: "email_taken" }],
  ["weak_password", 422, { error_code: "weak_password", msg: "Password should be at least 8 characters" }, {
    ok: false,
    reason: "weak_password",
  }],
  ["validation_failed", 400, { error_code: "validation_failed", msg: `${email} invalide` }, {
    ok: false,
    reason: "invalid_email",
  }],
  ["email_address_invalid", 400, { error_code: "email_address_invalid" }, {
    ok: false,
    reason: "invalid_email",
  }],
  ["autre 422", 422, { error_code: "unexpected_failure", msg: `${email} ?` }, {
    ok: false,
    reason: "failed",
  }],
  ["500 de l'Auth", 500, { msg: "boom" }, { ok: false, reason: "failed" }],
  ["corps illisible", 502, "pas du json", { ok: false, reason: "failed" }],
];
for (const [name, status, body, expected] of authErrors) {
  Deno.test(`http : erreur de l'Auth, ${name}`, async () => {
    const { d } = http(() =>
      typeof body === "string" ? new Response(body, { status }) : jsonRes(status, body)
    );
    const { result, logs } = await captureLogs(() => d.createUser(email, password, recipient));
    assertEquals(result, expected);
    assertNoSecrets(logs);
  });
}

const authUser = (over: Record<string, unknown> = {}) => ({
  id: created,
  email,
  app_metadata: { provider: "email", elder_for: recipient },
  ...over,
});

Deno.test("http : l'utilisateur est cherché par l'API admin, adresse exacte seulement", async () => {
  const { d, calls } = http(() =>
    jsonRes(200, {
      users: [
        authUser({ id: "autre", email: `x${email}` }),
        authUser({ email: email.toUpperCase() }),
      ],
    })
  );
  assertEquals(await d.findUserByEmail(email), {
    id: created,
    elderFor: recipient,
    signedIn: false,
  });
  const { url, method, headers } = calls[0];
  assertEquals(method, "GET");
  assertEquals(url.pathname, "/auth/v1/admin/users");
  assertEquals(url.searchParams.get("filter"), email);
  assertEquals(headers.get("authorization"), `Bearer ${serviceKey}`);
});

Deno.test("http : le filtre de l'Auth distingue les majuscules, l'adresse est cherchée en minuscules", async () => {
  const { d, calls } = http(() => jsonRes(200, { users: [authUser()] }));
  const found = await d.findUserByEmail(email.toUpperCase());
  assertEquals(found?.id, created);
  assertEquals(calls[0].url.searchParams.get("filter"), email);
});

Deno.test("http : un utilisateur déjà connecté ou sans marque est signalé comme tel", async () => {
  const { d } = http(() =>
    jsonRes(200, {
      users: [authUser({ last_sign_in_at: "2026-12-01T10:00:00Z", app_metadata: {} })],
    })
  );
  assertEquals(await d.findUserByEmail(email), { id: created, elderFor: null, signedIn: true });
});

Deno.test("http : aucun utilisateur ne porte cette adresse", async () => {
  const { d } = http(() => jsonRes(200, { users: [authUser({ email: `x${email}` })] }));
  assertEquals(await d.findUserByEmail(email), null);
});

Deno.test("http : la recherche échoue sans citer l'adresse", async () => {
  const { d } = http(() => jsonRes(500, { msg: email }));
  let message = "";
  try {
    await d.findUserByEmail(email);
  } catch (e) {
    message = String(e);
  }
  assert(message.length > 0, "la recherche aurait dû échouer");
  assert(!message.includes(email), "le message d'erreur cite l'adresse");
});

function tracesRoutes(rows: Record<string, unknown[]>) {
  return ({ url }: Call) => jsonRes(200, rows[url.pathname.split("/").pop()!] ?? []);
}

Deno.test("http : aucune trace, le compte est libre", async () => {
  const { d, calls } = http(tracesRoutes({ profiles: [{ role: "user" }] }));
  assertEquals(await d.hasTraces(created), false);
  const byTable = Object.fromEntries(calls.map((c) => [c.url.pathname.split("/").pop(), c]));
  assertEquals(byTable.care_recipients.url.searchParams.get("account_id"), `eq.${created}`);
  assertEquals(byTable.circle_members.url.searchParams.get("profile_id"), `eq.${created}`);
  assertEquals(byTable.organization_staff.url.searchParams.get("profile_id"), `eq.${created}`);
  assertEquals(byTable.profiles.url.searchParams.get("id"), `eq.${created}`);
  for (const c of calls) assertEquals(c.headers.get("authorization"), `Bearer ${serviceKey}`);
});

const traceCases: [string, Record<string, unknown[]>][] = [
  ["lié à une personne aidée", { profiles: [{ role: "user" }], care_recipients: [{ id: "x" }] }],
  ["membre d'un cercle", { profiles: [{ role: "user" }], circle_members: [{ id: "x" }] }],
  ["personnel d'une structure", { profiles: [{ role: "user" }], organization_staff: [{}] }],
  ["profil d'un autre rôle", { profiles: [{ role: "admin" }] }],
  ["profil introuvable", { profiles: [] }],
];
for (const [name, rows] of traceCases) {
  Deno.test(`http : une trace suffit, ${name}`, async () => {
    const { d } = http(tracesRoutes(rows));
    assertEquals(await d.hasTraces(created), true);
  });
}

Deno.test("http : une lecture des traces qui échoue remonte, jamais « libre »", async () => {
  const { d } = http(({ url }) =>
    url.pathname.endsWith("circle_members") ? jsonRes(500, {}) : jsonRes(200, [{ role: "user" }])
  );
  let failed = false;
  try {
    await d.hasTraces(created);
  } catch {
    failed = true;
  }
  assert(failed);
});

Deno.test("http : le mot de passe est remplacé par l'API admin", async () => {
  const { d, calls } = http(() => jsonRes(200, { id: created }));
  assertEquals(await d.setPassword(created, password), "ok");
  const { url, method, body, headers } = calls[0];
  assertEquals(url.pathname, `/auth/v1/admin/users/${created}`);
  assertEquals(method, "PUT");
  assertEquals(body, { password });
  assertEquals(headers.get("authorization"), `Bearer ${serviceKey}`);
});

Deno.test("http : un mot de passe trop faible est signalé, sans le journaliser", async () => {
  const { d } = http(() => jsonRes(422, { error_code: "weak_password", msg: password }));
  const { result, logs } = await captureLogs(() => d.setPassword(created, password));
  assertEquals(result, "weak_password");
  assertNoSecrets(logs);
});

Deno.test("http : un autre refus de l'Auth sur le mot de passe remonte", async () => {
  const { d } = http(() => jsonRes(500, { msg: "boom" }));
  let failed = false;
  try {
    await d.setPassword(created, password);
  } catch {
    failed = true;
  }
  assert(failed);
});

Deno.test("http : bout en bout, réponse perdue puis nouvel essai : le compte est repris", async () => {
  let attempts = 0;
  let linked: unknown = null;
  const { d, calls } = http(({ url, method, body }) => {
    const path = url.pathname;
    if (path === "/auth/v1/user") return jsonRes(200, { id: caller });
    if (path === "/rest/v1/circle_members" && url.searchParams.has("role")) {
      return jsonRes(200, [{ id: "m" }]);
    }
    if (path === "/rest/v1/care_recipients" && method === "GET" && url.searchParams.has("id")) {
      return jsonRes(200, [{ account_id: linked }]);
    }
    if (path === "/auth/v1/admin/users" && method === "POST") {
      attempts++;
      // 1er essai : l'Auth crée le compte mais la réponse se perd (coupure). 2e : adresse prise.
      if (attempts === 1) throw new TypeError("connexion perdue");
      return jsonRes(422, { error_code: "email_exists", msg: `${email} existe` });
    }
    if (path === "/auth/v1/admin/users" && method === "GET") {
      return jsonRes(200, { users: [authUser()] });
    }
    if (path === `/auth/v1/admin/users/${created}` && method === "PUT") {
      return jsonRes(200, { id: created });
    }
    if (path === "/rest/v1/profiles") return jsonRes(200, [{ role: "user" }]);
    if (method === "GET") return jsonRes(200, []); // care_recipients.account_id, circle_members, staff
    if (method === "PATCH") {
      linked = (body as { account_id: string }).account_id;
      return jsonRes(200, [{ id: recipient }]);
    }
    return jsonRes(404, {});
  });
  const handler = createHandler(d);
  const first = await captureLogs(() => handler(post(valid)));
  assertEquals(first.result.status, 502);
  const second = await captureLogs(() => handler(post(valid)));
  assertEquals(second.result.status, 201);
  assertEquals(await second.result.json(), { account_id: created });
  assertEquals(linked, created);
  assert(!calls.some((c) => c.method === "DELETE"), "aucun compte ne doit être supprimé");
  assertNoSecrets(first.logs + second.logs);
});

Deno.test("http : la liaison ne remplit account_id que s'il est vide", async () => {
  const { d, calls } = http(() => jsonRes(200, [{ id: recipient }]));
  assertEquals(await d.linkAccount(recipient, created), 1);
  const { url, method, headers, body } = calls[0];
  assertEquals(url.pathname, "/rest/v1/care_recipients");
  assertEquals(method, "PATCH");
  assertEquals(url.searchParams.get("id"), `eq.${recipient}`);
  assertEquals(url.searchParams.get("account_id"), "is.null");
  assertEquals(url.searchParams.get("select"), "id");
  assertEquals(headers.get("prefer"), "return=representation");
  assertEquals(headers.get("authorization"), `Bearer ${serviceKey}`);
  assertEquals(body, { account_id: created });
});

Deno.test("http : la liaison ne touche aucune ligne", async () => {
  const { d } = http(() => jsonRes(200, []));
  assertEquals(await d.linkAccount(recipient, created), 0);
});

Deno.test("http : la liaison échoue, une erreur remonte", async () => {
  const { d } = http(() => jsonRes(409, { code: "23505" }));
  let failed = false;
  try {
    await d.linkAccount(recipient, created);
  } catch {
    failed = true;
  }
  assert(failed);
});

Deno.test("http : la suppression vise l'utilisateur créé", async () => {
  const { d, calls } = http(() => jsonRes(200, {}));
  await d.deleteUser(created);
  assertEquals(calls[0].url.pathname, `/auth/v1/admin/users/${created}`);
  assertEquals(calls[0].method, "DELETE");
  assertEquals(calls[0].headers.get("authorization"), `Bearer ${serviceKey}`);
});

Deno.test("http : bout en bout, la liaison échoue et l'utilisateur est supprimé", async () => {
  const { d, calls } = http(({ url, method }) => {
    if (url.pathname === "/auth/v1/user") return jsonRes(200, { id: caller });
    if (url.pathname === "/rest/v1/circle_members") return jsonRes(200, [{ id: "m" }]);
    if (url.pathname === "/rest/v1/care_recipients" && method === "GET") {
      return jsonRes(200, [{ account_id: null }]);
    }
    if (url.pathname === "/auth/v1/admin/users") return jsonRes(200, { id: created });
    if (method === "PATCH") return jsonRes(500, { message: "boom" });
    if (method === "DELETE") return jsonRes(200, {});
    return jsonRes(404, {});
  });
  const { result: res, logs } = await captureLogs(() => createHandler(d)(post(valid)));
  assertEquals(res.status, 500);
  assertEquals(
    calls.map((c) => `${c.method} ${c.url.pathname}`),
    [
      "GET /auth/v1/user",
      "GET /rest/v1/circle_members",
      "GET /rest/v1/care_recipients",
      "POST /auth/v1/admin/users",
      "PATCH /rest/v1/care_recipients",
      `DELETE /auth/v1/admin/users/${created}`,
    ],
  );
  assertNoSecrets(logs);
});

// --- Durcissement HTTP -------------------------------------------------------

Deno.test("cache-control : toutes les réponses JSON portent no-store", async () => {
  const { d } = deps();
  const ok = await createHandler(d)(post(valid));
  assertEquals(ok.headers.get("cache-control"), "no-store");
  await ok.text();

  const badMethod = await createHandler(d)(new Request("http://local/create-elder-account"));
  assertEquals(badMethod.headers.get("cache-control"), "no-store");
  await badMethod.text();

  const unauth = await createHandler(d)(post(valid, null));
  assertEquals(unauth.headers.get("cache-control"), "no-store");
  await unauth.text();

  const badInput = await createHandler(d)(post({ ...valid, email: "invalide" }));
  assertEquals(badInput.headers.get("cache-control"), "no-store");
  await badInput.text();
});

Deno.test("400 : refuse un corps qui dépasse la limite de taille (avant JSON.parse)", async () => {
  const { d, spy } = deps();
  const oversized = JSON.stringify({ ...valid, extra: "a".repeat(MAX_BODY_BYTES) });
  const res = await createHandler(d)(post(oversized));
  assertEquals(res.status, 400);
  assertEquals(res.headers.get("cache-control"), "no-store");
  assertEquals(await messageOf(res), MESSAGES.malformed);
  assertEquals(spy.isPrincipal.length, 0);
  assertEquals(spy.createUser.length, 0);
});

Deno.test("400 : refuse un content-length supérieur à la limite", async () => {
  const { d, spy } = deps();
  const req = new Request("http://local/create-elder-account", {
    method: "POST",
    headers: {
      "content-type": "application/json",
      authorization: "Bearer jeton-appelant",
      "content-length": String(MAX_BODY_BYTES + 1),
    },
    body: JSON.stringify(valid),
  });
  const res = await createHandler(d)(req);
  assertEquals(res.status, 400);
  assertEquals(res.headers.get("cache-control"), "no-store");
  assertEquals(await messageOf(res), MESSAGES.malformed);
  assertEquals(spy.isPrincipal.length, 0);
  assertEquals(spy.createUser.length, 0);
});

Deno.test("http : les appels Supabase Auth/REST désactivent les redirections", async () => {
  const { d, calls } = http(({ url, method }) => {
    if (url.pathname === "/auth/v1/user") return jsonRes(200, { id: caller });
    if (url.pathname === "/rest/v1/circle_members") return jsonRes(200, [{ id: "m" }]);
    if (url.pathname === "/rest/v1/care_recipients" && method === "GET") {
      return jsonRes(200, [{ account_id: null }]);
    }
    if (url.pathname === "/auth/v1/admin/users") return jsonRes(200, { id: created });
    if (method === "PATCH") return jsonRes(200, [{ id: recipient }]);
    return jsonRes(404, {});
  });
  const res = await createHandler(d)(post(valid));
  assertEquals(res.status, 201);
  assert(calls.length > 0);
  for (const call of calls) {
    assertEquals(call.redirect, "error");
  }
});

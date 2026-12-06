import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import {
  buildMail,
  createHandler,
  DEFAULT_SITE_URL,
  type Deps,
  type Invitation,
  json,
  type Mail,
  MAX_BODY_BYTES,
  MESSAGES,
  resolveSiteUrl,
  sha256Hex,
  smtpConfig,
  smtpSender,
  type TransportOptions,
  supabaseDeps,
} from "./handler.ts";

// Valeurs inventées, sans donnée réelle.
const caller = "11111111-2222-4333-8444-555555555555";
const other = "66666666-7777-4888-9999-000000000000";
const invitationId = "8a0c6f0e-3b7d-4c1a-9f2e-1d2c3b4a5f60";
const token = "AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_abcde";
const email = "invite.test@example.org";
const recipientName = "Paulette Testeuse";
const inviterName = "Jean Testeur";
const serviceKey = "cle-secrete-de-test";
const anonKey = "cle-publique-de-test";
const now = new Date("2026-12-06T10:00:00.000Z");
const sentAt = "2026-12-06T10:00:00+00:00";
const claimedAt = "2026-12-06T10:00:00.000Z";

function invitation(over: Partial<Invitation> = {}): Invitation {
  return {
    id: invitationId,
    email,
    invitedBy: caller,
    // 13 décembre, 11 h 30 à Paris (UTC+1 en hiver).
    expiresAt: "2026-12-13T10:30:00+00:00",
    acceptedAt: null,
    revokedAt: null,
    emailSentAt: null,
    careRecipientName: recipientName,
    inviterName,
    ...over,
  };
}

type Spy = {
  hashes: string[];
  claims: string[];
  confirms: string[][];
  releases: string[][];
  mails: Mail[];
};

function deps(over: Partial<Deps> = {}, found: Invitation | null = invitation()) {
  const spy: Spy = { hashes: [], claims: [], confirms: [], releases: [], mails: [] };
  const d: Deps = {
    callerId: (t) => Promise.resolve(t === "jeton-session" ? caller : null),
    findInvitation: (hash) => {
      spy.hashes.push(hash);
      return Promise.resolve(found);
    },
    claimEmail: (id) => {
      spy.claims.push(id);
      return Promise.resolve(claimedAt);
    },
    confirmEmail: (id, at) => {
      spy.confirms.push([id, at]);
      return Promise.resolve();
    },
    releaseEmail: (id, at) => {
      spy.releases.push([id, at]);
      return Promise.resolve();
    },
    sendMail: (mail) => {
      spy.mails.push(mail);
      return Promise.resolve();
    },
    siteUrl: "https://vca.tenkko.fr",
    now: () => now,
    ...over,
  };
  return { d, spy };
}

function post(body: unknown, session: string | null = "jeton-session"): Request {
  const headers: Record<string, string> = { "content-type": "application/json" };
  if (session) headers.authorization = `Bearer ${session}`;
  return new Request("http://local/send-circle-invitation", {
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

/** Capte tous les journaux pour prouver qu'aucune donnée personnelle n'y passe. */
async function captureLogs<T>(fn: () => Promise<T>): Promise<{ result: T; logs: string }> {
  const lines: string[] = [];
  const keys = ["error", "log", "warn", "info", "debug"] as const;
  const original = Object.fromEntries(keys.map((k) => [k, console[k]]));
  const record = (...args: unknown[]) => lines.push(args.map(String).join(" "));
  for (const k of keys) console[k] = record;
  try {
    return { result: await fn(), logs: lines.join("\n") };
  } finally {
    Object.assign(console, original);
  }
}

function assertNoPersonalData(logs: string) {
  for (const secret of [email, token, recipientName, inviterName, serviceKey, anonKey, "jeton-session"]) {
    assert(!logs.includes(secret), `les journaux contiennent « ${secret} »`);
  }
}

// --- Le handler ---------------------------------------------------------------

Deno.test("202 : l'e-mail part avec le lien, les noms et la date d'expiration", async () => {
  const { d, spy } = deps();
  const { result: res, logs } = await captureLogs(() => createHandler(d)(post({ token })));
  assertEquals(res.status, 202);
  await messageOf(res);
  assertEquals(spy.hashes, [await sha256Hex(token)]);
  assertEquals(spy.claims, [invitationId]);
  assertEquals(spy.confirms, [[invitationId, claimedAt]]);
  assertEquals(spy.mails.length, 1);
  const mail = spy.mails[0];
  assertEquals(mail.to, email);
  assert(mail.text.includes(`https://vca.tenkko.fr/invitation?token=${token}`));
  assert(mail.text.includes(recipientName));
  assert(mail.text.includes(inviterName));
  assert(mail.text.includes("13 décembre 2026 à 11 h 30"), mail.text);
  assertEquals(spy.releases, []);
  assertNoPersonalData(logs);
});

Deno.test("405 : refuse une autre méthode que POST", async () => {
  const { d } = deps();
  const res = await createHandler(d)(new Request("http://local/x"));
  assertEquals(res.status, 405);
  await messageOf(res);
});

for (const session of [null, "jeton-refuse"]) {
  Deno.test(`401 : sans session valide (${session ?? "aucun jeton"}), rien n'est lu`, async () => {
    const { d, spy } = deps();
    const res = await createHandler(d)(post({ token }, session));
    assertEquals(res.status, 401);
    assertEquals(await messageOf(res), MESSAGES.unauthenticated);
    assertEquals(spy.hashes.length, 0);
    assertEquals(spy.mails.length, 0);
  });
}

for (const body of ["pas du json", {}, { token: 42 }, { token: "trop-court" }, { token: `${token}x` }, { token: token.replace("A", "+") }]) {
  Deno.test(`400 : refuse ${JSON.stringify(body)}`, async () => {
    const { d, spy } = deps();
    const res = await createHandler(d)(post(body));
    assertEquals(res.status, 400);
    await messageOf(res);
    assertEquals(spy.hashes.length, 0);
  });
}

Deno.test("403 : l'invitation d'un autre aidant n'est pas envoyée", async () => {
  const { d, spy } = deps({}, invitation({ invitedBy: other }));
  const res = await createHandler(d)(post({ token }));
  assertEquals(res.status, 403);
  assertEquals(await messageOf(res), MESSAGES.forbidden);
  assertEquals(spy.claims.length, 0);
  assertEquals(spy.mails.length, 0);
});

Deno.test("403 : un jeton inconnu ne dit pas s'il existe", async () => {
  const { d, spy } = deps({}, null);
  const res = await createHandler(d)(post({ token }));
  assertEquals(res.status, 403);
  assertEquals(await messageOf(res), MESSAGES.forbidden);
  assertEquals(spy.mails.length, 0);
});

const notPending: [string, Partial<Invitation>][] = [
  ["acceptée", { acceptedAt: "2026-12-06T09:00:00+00:00" }],
  ["révoquée", { revokedAt: "2026-12-06T09:00:00+00:00" }],
  ["expirée", { expiresAt: "2026-12-06T10:00:00+00:00" }],
];
for (const [label, over] of notPending) {
  Deno.test(`409 : une invitation ${label} n'est pas envoyée`, async () => {
    const { d, spy } = deps({}, invitation(over));
    const res = await createHandler(d)(post({ token }));
    assertEquals(res.status, 409);
    assertEquals(await messageOf(res), MESSAGES.notPending);
    assertEquals(spy.claims.length, 0);
    assertEquals(spy.mails.length, 0);
  });
}

Deno.test("une invitation déjà envoyée reste refusée en 409 sans réservation tentée", async () => {
  const { d, spy } = deps({}, invitation({ emailSentAt: sentAt }));
  const res = await createHandler(d)(post({ token }));
  assertEquals(res.status, 409);
  assertEquals(await messageOf(res), MESSAGES.alreadySent);
  assertEquals(spy.claims.length, 0);
  assertEquals(spy.confirms.length, 0);
  assertEquals(spy.mails.length, 0);
});

Deno.test("un envoi réussi appelle confirmEmail avec la réservation", async () => {
  const { d, spy } = deps();
  const res = await createHandler(d)(post({ token }));
  assertEquals(res.status, 202);
  assertEquals(spy.claims, [invitationId]);
  assertEquals(spy.confirms, [[invitationId, claimedAt]]);
  assertEquals(spy.releases, []);
});

Deno.test("un envoi SMTP en échec appelle releaseEmail avec la réservation, et confirmEmail n'est pas appelé", async () => {
  const { d, spy } = deps({
    // Une erreur SMTP cite souvent l'adresse : elle ne doit pas finir dans les journaux.
    sendMail: () => Promise.reject(new Error(`550 mailbox ${email} unavailable`)),
  });
  const { result: res, logs } = await captureLogs(() => createHandler(d)(post({ token })));
  assertEquals(res.status, 502);
  assertEquals(await messageOf(res), MESSAGES.sendFailed);
  assertEquals(spy.releases, [[invitationId, claimedAt]]);
  assertEquals(spy.confirms, []);
  assertNoPersonalData(logs);
});

Deno.test("202 : si confirmEmail échoue après l'envoi, l'erreur est journalisée et le 202 est maintenu", async () => {
  const { d, spy } = deps({
    confirmEmail: () => Promise.reject(new Error("base inaccessible")),
  });
  const { result: res, logs } = await captureLogs(() => createHandler(d)(post({ token })));
  assertEquals(res.status, 202);
  assertEquals(spy.mails.length, 1);
  assertEquals(spy.releases, []);
  assert(logs.includes(`confirmation de l'envoi impossible pour ${invitationId}`));
  assertNoPersonalData(logs);
});

Deno.test("503 : sans SMTP, rien n'est lu ni réservé", async () => {
  const { d, spy } = deps({ sendMail: null });
  const { result: res, logs } = await captureLogs(() => createHandler(d)(post({ token })));
  assertEquals(res.status, 503);
  assertEquals(await messageOf(res), MESSAGES.smtpMissing);
  assert(logs.includes("SMTP non configuré"));
  assertEquals(spy.hashes.length, 0);
  assertEquals(spy.claims.length, 0);
});

Deno.test("502 : la base ne répond pas, aucun e-mail", async () => {
  const { d, spy } = deps({ findInvitation: () => Promise.reject(new Error(email)) });
  const { result: res, logs } = await captureLogs(() => createHandler(d)(post({ token })));
  assertEquals(res.status, 502);
  assertEquals(spy.mails.length, 0);
  assertNoPersonalData(logs);
});

Deno.test("durcissement : en-tête cache-control: no-store sur toutes les réponses JSON", async () => {
  assertEquals(json(200, { ok: true }).headers.get("cache-control"), "no-store");

  const { d } = deps();
  const okRes = await createHandler(d)(post({ token }));
  assertEquals(okRes.status, 202);
  assertEquals(okRes.headers.get("cache-control"), "no-store");

  const errRes = await createHandler(d)(new Request("http://local/x"));
  assertEquals(errRes.status, 405);
  assertEquals(errRes.headers.get("cache-control"), "no-store");

  const badRes = await createHandler(d)(post({}));
  assertEquals(badRes.status, 400);
  assertEquals(badRes.headers.get("cache-control"), "no-store");
});

Deno.test("durcissement : corps de requête supérieur à 4 Ko refusé en 400 sans lecture en base", async () => {
  const { d, spy } = deps();
  const oversized = JSON.stringify({ token, padding: "a".repeat(MAX_BODY_BYTES) });
  assert(new TextEncoder().encode(oversized).byteLength > MAX_BODY_BYTES);
  const res = await createHandler(d)(post(oversized));
  assertEquals(res.status, 400);
  assertEquals(res.headers.get("cache-control"), "no-store");
  assertEquals(await messageOf(res), MESSAGES.malformed);
  assertEquals(spy.hashes.length, 0);
});

Deno.test("durcissement : en-tête content-length supérieur à 4 Ko refusé en 400", async () => {
  const { d, spy } = deps();
  const req = new Request("http://local/send-circle-invitation", {
    method: "POST",
    headers: {
      "content-type": "application/json",
      authorization: "Bearer jeton-session",
      "content-length": String(MAX_BODY_BYTES + 1),
    },
    body: JSON.stringify({ token }),
  });
  const res = await createHandler(d)(req);
  assertEquals(res.status, 400);
  assertEquals(await messageOf(res), MESSAGES.malformed);
  assertEquals(spy.hashes.length, 0);
});

for (
  const badUrl of [
    "javascript:alert(1)",
    "data:text/html,<script>alert(1)</script>",
    "http://vca.tenkko.fr",
    "http://localhost.evil.com",
    "https://user:pass@vca.tenkko.fr",
    "pas-une-url",
    "",
  ]
) {
  Deno.test(`durcissement : siteUrl invalide (${JSON.stringify(badUrl)}) se replie sur DEFAULT_SITE_URL`, () => {
    assertEquals(resolveSiteUrl(badUrl), DEFAULT_SITE_URL);
    const mail = buildMail(invitation(), token, badUrl);
    assert(mail.text.includes(`${DEFAULT_SITE_URL}/invitation?token=${token}`), mail.text);
  });
}

for (
  const [raw, expectedPrefix] of [
    ["https://vca.tenkko.fr/", "https://vca.tenkko.fr"],
    ["http://localhost:8080", "http://localhost:8080"],
    ["http://127.0.0.1:54321/", "http://127.0.0.1:54321"],
  ]
) {
  Deno.test(`durcissement : siteUrl autorisé (${raw}) est conservé`, () => {
    const mail = buildMail(invitation(), token, raw);
    assert(mail.text.includes(`${expectedPrefix}/invitation?token=${token}`), mail.text);
  });
}

// --- Le contenu de l'e-mail et la configuration --------------------------------

Deno.test("e-mail : noms absents, repli neutre ; aucun saut de ligne dans le sujet", () => {
  const mail = buildMail(invitation({ inviterName: null, careRecipientName: "Paul\r\nBcc: x@y.z" }), token, "https://site.test/");
  assert(!/[\r\n]/.test(mail.subject), mail.subject);
  assert(mail.text.includes("https://site.test/invitation?token="));
  assert(mail.text.includes("Quelqu'un de ta famille"));
});

Deno.test("smtp : une variable manquante, pas de configuration", () => {
  const full: Record<string, string> = {
    SMTP_HOST: "smtp.test",
    SMTP_PORT: "587",
    SMTP_USER: "u",
    SMTP_PASS: "p",
    SMTP_ADMIN_EMAIL: "noreply@site.test",
  };
  assertEquals(smtpConfig((k) => full[k])?.sender, "noreply@site.test");
  assertEquals(smtpConfig((k) => ({ ...full, SMTP_SENDER: "envoi@site.test" })[k])?.sender, "envoi@site.test");
  for (const key of Object.keys(full)) {
    assertEquals(smtpConfig((k) => (k === key ? undefined : full[k])), null, key);
  }
  assertEquals(smtpConfig((k) => ({ ...full, SMTP_PORT: "abc" })[k]), null);
});

Deno.test("smtp : les valeurs factices du .env.example de Supabase comptent comme absentes", () => {
  // Recopiées par setup.sh tant qu'aucun vrai SMTP n'est posé.
  const placeholder: Record<string, string> = {
    SMTP_HOST: "supabase-mail",
    SMTP_PORT: "2500",
    SMTP_USER: "fake_mail_user",
    SMTP_PASS: "fake_mail_password",
    SMTP_ADMIN_EMAIL: "admin@example.com",
  };
  assertEquals(smtpConfig((k) => placeholder[k]), null);
  // Chaque garde seul, sur une base de vraies valeurs.
  const real: Record<string, string> = {
    SMTP_HOST: "smtp.test",
    SMTP_PORT: "587",
    SMTP_USER: "u",
    SMTP_PASS: "p",
    SMTP_ADMIN_EMAIL: "noreply@site.test",
  };
  assert(smtpConfig((k) => real[k]) !== null);
  for (const key of ["SMTP_HOST", "SMTP_USER", "SMTP_PASS"]) {
    assertEquals(smtpConfig((k) => ({ ...real, [key]: placeholder[key] })[k]), null, key);
  }
});

Deno.test("e-mail : le premier du mois et une heure du matin se lisent naturellement", () => {
  const mail = buildMail(invitation({ expiresAt: "2027-01-01T08:05:00+00:00" }), token, "https://site.test");
  assert(mail.text.includes("1er janvier 2027 à 9 h 05"), mail.text);
});

// Hameçonnage par les noms (#197) : les noms sont du texte libre, envoyé depuis
// l'adresse du domaine. Un nom qui ressemble à un lien est remplacé en entier
// par le texte neutre ; les autres restent tels quels.

const subject = "Invitation à rejoindre un cercle familial";
const reportLine = "Tu ne connais pas cette personne ? Ignore ce message, rien ne se passera sans toi.";
const neutralInviter = "Quelqu'un de ta famille";
const neutralRecipient = "ton proche";
const ch = (code: number) => String.fromCodePoint(code);

/** Le corps sans la ligne du lien, la seule qui a le droit de porter une adresse web. */
function bodyWithoutLink(mail: Mail): string {
  return mail.text.split("\n").filter((line) => !line.includes("/invitation?token=")).join("\n");
}

Deno.test("e-mail : le sujet est fixe et ne contient aucun nom", () => {
  const mail = buildMail(invitation(), token, "https://site.test");
  assertEquals(mail.subject, subject);
  assert(!mail.subject.includes(inviterName));
  assert(!mail.subject.includes(recipientName));
});

// [cas, nom piégé, morceaux qui ne doivent jamais paraître dans le corps]
const trapped: [string, string, string[]][] = [
  ["une URL", "Ameli : ton remboursement sur https://ameli-remb.fr", ["Ameli", "ameli", "remb", "https"]],
  ["une URL en capitales", "HTTPS://AMELI.FR/x", ["AMELI", "HTTPS"]],
  ["www", "Va sur www.ameli-remb.fr", ["www", "ameli", "Va sur"]],
  ["un domaine nu", "Albert ameli-remb.fr", ["Albert", "ameli"]],
  ["un sous-domaine", "remb.ameli.gouv.fr", ["remb", "gouv"]],
  ["un raccourcisseur", "bit.ly/abc", ["bit", "abc"]],
  ["une adresse e-mail", "Écris à support@ameli-remb.fr", ["Écris", "support", "ameli"]],
  ["une arobase seule", "Paulo @moi", ["Paulo", "moi", "@"]],
  ["une URL sans domaine", "Albert http://", ["Albert", "http"]],
  ["un point pleine chasse", `ameli${ch(0xFF0E)}fr`, ["ameli"]],
  ["une arobase pleine chasse", `a${ch(0xFF20)}b`, [ch(0xFF20)]],
  ["un point idéographique", `ameli${ch(0x3002)}fr`, ["ameli"]],
  ["une espace invisible avant le point", `ameli${ch(0x200B)}.fr`, ["ameli"]],
  ["un caractère combinant avant le point", `ameli${ch(0x332)}.fr`, ["ameli"]],
  ["un symbole avant le point", `ameli${ch(0x1F600)}.fr`, ["ameli"]],
];

for (const [label, name, fragments] of trapped) {
  Deno.test(`e-mail : un pseudo avec ${label} devient le texte neutre`, () => {
    const mail = buildMail(invitation({ inviterName: name }), token, "https://site.test");
    assert(mail.text.includes(`${neutralInviter} t'invite à rejoindre le cercle familial de ${recipientName}.`), mail.text);
    for (const f of fragments) assert(!bodyWithoutLink(mail).includes(f), `« ${f} » dans ${mail.text}`);
    assertEquals(mail.subject, subject);
  });

  Deno.test(`e-mail : un nom de proche avec ${label} devient le texte neutre`, () => {
    const mail = buildMail(invitation({ careRecipientName: name }), token, "https://site.test");
    assert(mail.text.includes(`${inviterName} t'invite à rejoindre le cercle familial de ${neutralRecipient}.`), mail.text);
    for (const f of fragments) assert(!bodyWithoutLink(mail).includes(f), `« ${f} » dans ${mail.text}`);
  });
}

for (
  const name of ["Jean-Pierre", "Mme Dupont", "M. Martin", "Marie-Hélène", "J. Dupont", "J.-P. Martin", "Dr. House", "St.-Étienne"]
) {
  Deno.test(`e-mail : le nom légitime « ${name} » reste intact`, () => {
    const mail = buildMail(invitation({ inviterName: name, careRecipientName: name }), token, "https://site.test");
    assert(mail.text.includes(`${name} t'invite à rejoindre le cercle familial de ${name}.`), mail.text);
  });
}

Deno.test("e-mail : la ligne de signalement termine le corps", () => {
  const mail = buildMail(invitation(), token, "https://site.test");
  assertEquals(mail.text.split("\n").at(-1), reportLine);
});

Deno.test("e-mail : le lien d'invitation reste exact, même avec des noms piégés", () => {
  const mail = buildMail(
    invitation({ inviterName: "https://ameli-remb.fr", careRecipientName: "a@b.fr" }),
    token,
    "https://vca.tenkko.fr/",
  );
  assert(mail.text.split("\n").includes(`https://vca.tenkko.fr/invitation?token=${token}`), mail.text);
});

Deno.test("smtp : transport sans journal, STARTTLS exigé hors du port 465", async () => {
  const seen: { options?: TransportOptions; message?: unknown } = {};
  const send = smtpSender(
    { host: "smtp.test", port: 587, user: "u", pass: "p", sender: "noreply@site.test", senderName: "Cercle" },
    (options) => {
      seen.options = options;
      return { sendMail: (message) => Promise.resolve(seen.message = message) };
    },
  );
  await send({ to: email, subject: "s", text: "t" });
  assertEquals(seen.options?.secure, false);
  assertEquals(seen.options?.requireTLS, true);
  assertEquals(seen.options?.logger, false);
  assertEquals(seen.options?.debug, false);
  assertEquals(seen.message, {
    from: { name: "Cercle", address: "noreply@site.test" },
    to: email,
    subject: "s",
    text: "t",
  });
});

// --- L'implémentation HTTP (fetch simulé, aucun réseau) -----------------------

type Call = { url: URL; method: string; headers: Headers; body: unknown };

function http(route: (call: Call) => Response) {
  const calls: Call[] = [];
  const doFetch: typeof fetch = (input, init) => {
    const call: Call = {
      url: new URL(String(input)),
      method: init?.method ?? "GET",
      headers: new Headers(init?.headers),
      body: init?.body ? JSON.parse(String(init.body)) : undefined,
    };
    calls.push(call);
    return Promise.resolve(route(call));
  };
  const d = supabaseDeps({ supabaseUrl: "http://kong:8000/", anonKey, serviceKey, fetch: doFetch });
  return { d, calls };
}

const jsonRes = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });

Deno.test("sha256Hex : même empreinte que pg sha256(convert_to(jeton, 'UTF8'))", async () => {
  assertEquals(await sha256Hex("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
});

Deno.test("http : l'appelant est identifié avec la clé publique et son jeton", async () => {
  const { d, calls } = http(() => jsonRes(200, { id: caller }));
  assertEquals(await d.callerId("jeton-session"), caller);
  assertEquals(calls[0].url.href, "http://kong:8000/auth/v1/user");
  assertEquals(calls[0].headers.get("apikey"), anonKey);
  assertEquals(calls[0].headers.get("authorization"), "Bearer jeton-session");
});

Deno.test("http : un jeton refusé ne donne aucun appelant", async () => {
  const { d } = http(() => jsonRes(401, {}));
  assertEquals(await d.callerId("x"), null);
});

Deno.test("http : l'invitation est lue par son empreinte bytea, avec la clé secrète", async () => {
  const { d, calls } = http(() =>
    jsonRes(200, [{
      id: invitationId,
      email,
      invited_by: caller,
      expires_at: "2026-12-13T10:30:00+00:00",
      accepted_at: null,
      revoked_at: null,
      email_sent_at: null,
      care_recipient: { full_name: recipientName },
      inviter: { display_name: inviterName },
    }])
  );
  assertEquals(await d.findInvitation("ab12"), invitation());
  const { url, headers } = calls[0];
  assertEquals(url.pathname, "/rest/v1/circle_invitations");
  assertEquals(url.searchParams.get("token_hash"), "eq.\\xab12");
  assert(!url.searchParams.get("select")!.includes("token_hash"));
  assertEquals(headers.get("authorization"), `Bearer ${serviceKey}`);
});

Deno.test("http : aucune ligne, aucune invitation", async () => {
  const { d } = http(() => jsonRes(200, []));
  assertEquals(await d.findInvitation("ab12"), null);
});

Deno.test(
  "une réservation périmée est reprise : le PATCH de claimEmail porte bien le filtre or avec la date d'il y a deux minutes, et rend la nouvelle réservation",
  async () => {
    const { d, calls } = http(() => jsonRes(200, [{ email_claimed_at: claimedAt }]));
    assertEquals(await d.claimEmail(invitationId, now), claimedAt);
    const { url, method, headers, body } = calls[0];
    assertEquals(method, "PATCH");
    assertEquals(url.searchParams.get("select"), "email_claimed_at");
    assertEquals(url.searchParams.get("id"), `eq.${invitationId}`);
    assertEquals(url.searchParams.get("email_sent_at"), "is.null");
    assertEquals(url.searchParams.get("accepted_at"), "is.null");
    assertEquals(url.searchParams.get("revoked_at"), "is.null");
    assertEquals(url.searchParams.get("expires_at"), `gt.${now.toISOString()}`);
    assertEquals(
      url.searchParams.get("or"),
      "(email_claimed_at.is.null,email_claimed_at.lt.2026-12-06T09:58:00.000Z)",
    );
    assertEquals(headers.get("prefer"), "return=representation");
    assertEquals(body, { email_claimed_at: now.toISOString() });
  },
);

Deno.test("http : réservation perdue, aucune ligne touchée", async () => {
  const { d } = http(() => jsonRes(200, []));
  assertEquals(await d.claimEmail(invitationId, now), null);
});

Deno.test("http : confirmEmail marque email_sent_at pour la réservation correspondante", async () => {
  const { d, calls } = http(() => new Response(null, { status: 204 }));
  await d.confirmEmail(invitationId, claimedAt);
  const { url, method, headers, body } = calls[0];
  assertEquals(method, "PATCH");
  assertEquals(url.searchParams.get("id"), `eq.${invitationId}`);
  assertEquals(url.searchParams.get("email_claimed_at"), `eq.${claimedAt}`);
  assertEquals(headers.get("prefer"), "return=minimal");
  assertEquals(body, { email_sent_at: claimedAt });
});

Deno.test("http : la remise à null ne défait que sa propre réservation", async () => {
  const { d, calls } = http(() => new Response(null, { status: 204 }));
  await d.releaseEmail(invitationId, claimedAt);
  const { url, method, headers, body } = calls[0];
  assertEquals(method, "PATCH");
  assertEquals(url.searchParams.get("id"), `eq.${invitationId}`);
  assertEquals(url.searchParams.get("email_claimed_at"), `eq.${claimedAt}`);
  assertEquals(headers.get("prefer"), "return=minimal");
  assertEquals(body, { email_claimed_at: null });
});

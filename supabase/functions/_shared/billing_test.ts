import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1.0.13";
import {
  type CheckoutParams,
  createBillingHandler,
  type Deps,
  MESSAGES,
  stripeApi,
  type StripeApi,
  type Subscription,
  supabaseDeps,
} from "./billing.ts";

// Valeurs inventées, sans clé ni identifiant Stripe réel.
const caller = "11111111-2222-4333-8444-555555555555";
const careRecipient = "8a0c6f0e-3b7d-4c1a-9f2e-1d2c3b4a5f60";
const priceId = "price_fake1";
const siteUrl = "https://vca.exemple.test";
const secretKey = "cle-stripe-de-test";

type Spy = {
  customers: string[];
  saved: string[][];
  checkouts: CheckoutParams[];
  portals: Record<string, string>[];
  principalChecks: string[][];
  liveChecks: string[];
};

function setup(
  over: Partial<Deps> = {},
  subscription: Subscription | null = { customerId: null, status: null },
  stripeOver: Partial<StripeApi> = {},
) {
  const spy: Spy = { customers: [], saved: [], checkouts: [], portals: [], principalChecks: [], liveChecks: [] };
  const stripe: StripeApi = {
    createCustomer: (id) => {
      spy.customers.push(id);
      return Promise.resolve("cus_fake_new");
    },
    hasLiveSubscription: (customerId) => {
      spy.liveChecks.push(customerId);
      return Promise.resolve(false);
    },
    createCheckoutSession: (p) => {
      spy.checkouts.push(p);
      return Promise.resolve("https://checkout.exemple.test/session");
    },
    createPortalSession: (p) => {
      spy.portals.push(p);
      return Promise.resolve("https://portail.exemple.test/session");
    },
    ...stripeOver,
  };
  const deps: Deps = {
    callerId: (t) => Promise.resolve(t === "jeton-principal" || t === "jeton-membre" ? caller : null),
    isPrincipal: (t, id, cr) => {
      spy.principalChecks.push([t, id, cr]);
      return Promise.resolve(t === "jeton-principal" && cr === careRecipient);
    },
    findSubscription: () => Promise.resolve(subscription),
    saveCustomerId: (cr, customer) => {
      spy.saved.push([cr, customer]);
      return Promise.resolve(customer);
    },
    stripe,
    priceId,
    siteUrl,
    ...over,
  };
  return { deps, spy };
}

function post(body: unknown, token: string | null = "jeton-principal", method = "POST") {
  const headers: Record<string, string> = { "content-type": "application/json" };
  if (token) headers.authorization = `Bearer ${token}`;
  return new Request("https://exemple.test/f", {
    method,
    headers,
    body: method === "POST" ? (typeof body === "string" ? body : JSON.stringify(body)) : undefined,
  });
}

/** Capte console.error pour vérifier ce que les journaux contiennent. */
function captureErrors() {
  const original = console.error;
  const lines: string[] = [];
  console.error = (...args: unknown[]) => void lines.push(args.join(" "));
  return { lines, restore: () => (console.error = original) };
}

const ask = { care_recipient_id: careRecipient };

for (const kind of ["checkout", "portal"] as const) {
  Deno.test(`${kind} : refuse ce qui n'est pas un POST`, async () => {
    const { deps } = setup();
    const res = await createBillingHandler(kind, deps)(post(null, "jeton-principal", "GET"));
    assertEquals(res.status, 405);
  });

  Deno.test(`${kind} : sans jeton ou avec un jeton refusé, 401 et rien chez Stripe`, async () => {
    for (const token of [null, "jeton-inconnu"]) {
      const { deps, spy } = setup();
      const res = await createBillingHandler(kind, deps)(post(ask, token));
      assertEquals(res.status, 401);
      assertEquals((await res.json()).error, MESSAGES.unauthenticated);
      assertEquals(spy.customers.length + spy.checkouts.length + spy.portals.length, 0);
    }
  });

  Deno.test(`${kind} : une demande mal formée répond 400`, async () => {
    for (const body of ["pas du json", {}, { care_recipient_id: 12 }, { care_recipient_id: "x" }]) {
      const { deps, spy } = setup();
      const res = await createBillingHandler(kind, deps)(post(body));
      assertEquals(res.status, 400);
      assertEquals(spy.principalChecks.length, 0);
    }
  });

  Deno.test(`${kind} : un membre non principal ou un tiers reçoit 403, rien chez Stripe`, async () => {
    const { deps, spy } = setup();
    const res = await createBillingHandler(kind, deps)(post(ask, "jeton-membre"));
    assertEquals(res.status, 403);
    assertEquals((await res.json()).error, MESSAGES.forbidden);
    // Le jeton de l'appelant est transmis : la RLS répond, pas la clé service.
    assertEquals(spy.principalChecks, [["jeton-membre", caller, careRecipient]]);
    assertEquals(spy.customers.length + spy.checkouts.length + spy.portals.length, 0);
    assertEquals(spy.saved.length, 0);
  });

  Deno.test(`${kind} : une panne de la base ou de l'Auth répond 502`, async () => {
    const boom = () => Promise.reject(new Error("secret: cle-secrete"));
    for (const over of [{ callerId: boom }, { isPrincipal: boom }, { findSubscription: boom }]) {
      const { deps } = setup(over as Partial<Deps>);
      const res = await createBillingHandler(kind, deps)(post(ask));
      assertEquals(res.status, 502);
      assert(!JSON.stringify(await res.json()).includes("cle-secrete"));
    }
  });

  Deno.test(`${kind} : sans ligne d'abonnement, 404`, async () => {
    const { deps } = setup({}, null);
    const res = await createBillingHandler(kind, deps)(post(ask));
    assertEquals(res.status, 404);
  });

  Deno.test(`${kind} : Stripe en panne répond 502 sans citer l'erreur`, async () => {
    const boom = () => Promise.reject(new Error("Stripe a dit secret-de-stripe"));
    const { deps } = setup({}, { customerId: "cus_fake1", status: "canceled" }, {
      createCheckoutSession: boom,
      createPortalSession: boom,
    });
    const logs = captureErrors();
    const res = await createBillingHandler(kind, deps)(post(ask));
    logs.restore();
    assertEquals(res.status, 502);
    assert(!JSON.stringify(await res.json()).includes("secret-de-stripe"));
    assert(!logs.lines.join(" ").includes("secret-de-stripe"));
  });
}

Deno.test("checkout : un client Stripe est créé, enregistré, puis la session s'ouvre", async () => {
  const { deps, spy } = setup();
  const res = await createBillingHandler("checkout", deps)(
    // Le prix n'est jamais lu dans la demande.
    post({ ...ask, price_id: "price_evil", priceId: "price_evil", success_url: "https://evil.test" }),
  );
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { url: "https://checkout.exemple.test/session" });
  assertEquals(spy.customers, [careRecipient]);
  assertEquals(spy.saved, [[careRecipient, "cus_fake_new"]]);
  assertEquals(spy.checkouts, [{
    customerId: "cus_fake_new",
    priceId,
    careRecipientId: careRecipient,
    successUrl: `${siteUrl}/abonnement?retour=ok`,
    cancelUrl: `${siteUrl}/abonnement?retour=annule`,
  }]);
});

Deno.test("checkout : le client Stripe déjà connu est réutilisé", async () => {
  const { deps, spy } = setup({}, { customerId: "cus_fake1", status: "canceled" });
  const res = await createBillingHandler("checkout", deps)(post(ask));
  assertEquals(res.status, 200);
  assertEquals(spy.liveChecks, ["cus_fake1"]);
  assertEquals(spy.customers.length, 0);
  assertEquals(spy.saved.length, 0);
  assertEquals(spy.checkouts[0].customerId, "cus_fake1");
});

Deno.test("checkout : un abonnement encore en vie répond 409, sans second Checkout", async () => {
  for (const status of ["active", "trialing", "past_due", "unpaid", "paused"]) {
    const { deps, spy } = setup({}, { customerId: "cus_fake1", status });
    const res = await createBillingHandler("checkout", deps)(post(ask));
    assertEquals(res.status, 409, status);
    assertEquals((await res.json()).error, MESSAGES.alreadySubscribed);
    assertEquals(spy.checkouts.length + spy.customers.length, 0);
  }
});

Deno.test("checkout : Stripe connaît un abonnement en vie que la base ignore encore (webhook en retard) : 409", async () => {
  for (const status of [null, "incomplete", "canceled"]) {
    const { deps, spy } = setup({ }, { customerId: "cus_fake1", status }, {
      hasLiveSubscription: () => Promise.resolve(true),
    });
    const res = await createBillingHandler("checkout", deps)(post(ask));
    assertEquals(res.status, 409, String(status));
    assertEquals(spy.checkouts.length, 0);
  }
});

Deno.test("checkout : si Stripe ne répond pas sur les abonnements du client, 502 et aucune session", async () => {
  const { deps, spy } = setup({}, { customerId: "cus_fake1", status: "canceled" }, {
    hasLiveSubscription: () => Promise.reject(new Error("stripe /subscriptions : 403")),
  });
  const res = await createBillingHandler("checkout", deps)(post(ask));
  assertEquals(res.status, 502);
  assertEquals(spy.checkouts.length, 0);
});

Deno.test("checkout : une demande simultanée a déjà enregistré un autre client Stripe, c'est lui qui sert", async () => {
  const { deps, spy } = setup({ saveCustomerId: () => Promise.resolve("cus_fake_gagnant") });
  const res = await createBillingHandler("checkout", deps)(post(ask));
  assertEquals(res.status, 200);
  assertEquals(spy.checkouts[0].customerId, "cus_fake_gagnant");
});

Deno.test("checkout : la création ou l'enregistrement du client Stripe en échec répond 502, sans session", async () => {
  const boom = () => Promise.reject(new Error("secret-de-stripe"));
  for (const [over, stripeOver] of [[{}, { createCustomer: boom }], [{ saveCustomerId: boom }, {}]] as const) {
    const { deps, spy } = setup(over as Partial<Deps>, { customerId: null, status: null }, stripeOver);
    const res = await createBillingHandler("checkout", deps)(post(ask));
    assertEquals(res.status, 502);
    assertEquals(spy.checkouts.length, 0);
  }
});

Deno.test("checkout : les journaux disent le statut de Stripe (clé refusée, portail absent), jamais autre chose", async () => {
  const cases: [Error, string][] = [
    [new Error("stripe /checkout/sessions : 401"), "(stripe /checkout/sessions : 401)"],
    [new Error("TypeError: https://api.stripe.com/v1 cus_fake1 refusé"), ""],
  ];
  for (const [error, expected] of cases) {
    const { deps } = setup({}, { customerId: "cus_fake1", status: "canceled" }, {
      createCheckoutSession: () => Promise.reject(error),
    });
    const logs = captureErrors();
    await createBillingHandler("checkout", deps)(post(ask));
    logs.restore();
    const line = logs.lines.join(" ");
    if (expected) assert(line.includes(expected));
    assert(!line.includes("cus_fake1") && !line.includes("api.stripe.com"));
  }
});

Deno.test("checkout : un abonnement annulé, expiré ou sans carte ouvre un nouveau Checkout", async () => {
  for (const status of ["canceled", "incomplete", "incomplete_expired", null]) {
    const { deps, spy } = setup({}, { customerId: "cus_fake1", status });
    const res = await createBillingHandler("checkout", deps)(post(ask));
    assertEquals(res.status, 200, String(status));
    assertEquals(spy.checkouts.length, 1);
  }
});

// --- Essai : l'aidant qui s'abonne pendant l'essai garde ses jours restants. ---

const HOUR = 3_600_000;
const now = new Date("2026-12-10T12:00:00.000Z");

Deno.test("checkout : plus de 48 h d'essai restantes, la session garde la fin de l'essai (secondes Unix)", async () => {
  for (const hours of [72, 24 * 13]) {
    const trialEndsAt = new Date(now.getTime() + hours * HOUR);
    const { deps, spy } = setup({ now: () => now }, { customerId: "cus_fake1", status: null, trialEndsAt });
    const res = await createBillingHandler("checkout", deps)(post(ask));
    assertEquals(res.status, 200, `${hours} h`);
    assertEquals(spy.checkouts[0].trialEnd, trialEndsAt.getTime() / 1000, `${hours} h`);
  }
});

Deno.test("checkout : la fin de l'essai est arrondie à la seconde inférieure", async () => {
  const trialEndsAt = new Date(now.getTime() + 72 * HOUR + 999);
  const { deps, spy } = setup({ now: () => now }, { customerId: "cus_fake1", status: null, trialEndsAt });
  await createBillingHandler("checkout", deps)(post(ask));
  assertEquals(spy.checkouts[0].trialEnd, (now.getTime() + 72 * HOUR) / 1000);
});

Deno.test("checkout : 48 h 05 d'essai ou moins, l'abonnement démarre tout de suite (Stripe refuserait trial_end)", async () => {
  // 48 h pile serait refusé aussi : le temps de la requête suffit à passer sous la limite.
  for (const ms of [48 * HOUR + 5 * 60_000, 48 * HOUR + 60_000, 48 * HOUR, 47 * HOUR, HOUR, 1000]) {
    const trialEndsAt = new Date(now.getTime() + ms);
    const { deps, spy } = setup({ now: () => now }, { customerId: "cus_fake1", status: null, trialEndsAt });
    const res = await createBillingHandler("checkout", deps)(post(ask));
    assertEquals(res.status, 200, `${ms} ms`);
    assertEquals(spy.checkouts.length, 1, `${ms} ms`);
    assert(!("trialEnd" in spy.checkouts[0]), `${ms} ms`);
  }
});

Deno.test("checkout : juste au-dessus de la marge de 48 h 05, la fin de l'essai est gardée", async () => {
  const trialEndsAt = new Date(now.getTime() + 48 * HOUR + 5 * 60_000 + 1000);
  const { deps, spy } = setup({ now: () => now }, { customerId: "cus_fake1", status: null, trialEndsAt });
  await createBillingHandler("checkout", deps)(post(ask));
  assertEquals(spy.checkouts[0].trialEnd, trialEndsAt.getTime() / 1000);
});

Deno.test("checkout : essai passé, absent ou date illisible, comportement inchangé", async () => {
  const past = new Date(now.getTime() - HOUR);
  const cases: (Date | null | undefined)[] = [past, now, null, undefined, new Date("n'importe quoi")];
  for (const trialEndsAt of cases) {
    const { deps, spy } = setup({ now: () => now }, { customerId: "cus_fake1", status: "canceled", trialEndsAt });
    const res = await createBillingHandler("checkout", deps)(post(ask));
    assertEquals(res.status, 200);
    assert(!("trialEnd" in spy.checkouts[0]));
  }
});

Deno.test("checkout : un client Stripe tout neuf garde aussi les jours d'essai", async () => {
  const trialEndsAt = new Date(now.getTime() + 100 * HOUR);
  const { deps, spy } = setup({ now: () => now }, { customerId: null, status: null, trialEndsAt });
  await createBillingHandler("checkout", deps)(post(ask));
  assertEquals(spy.checkouts[0].customerId, "cus_fake_new");
  assertEquals(spy.checkouts[0].trialEnd, trialEndsAt.getTime() / 1000);
});

Deno.test("checkout : l'essai ne vient jamais de la demande", async () => {
  const { deps, spy } = setup({ now: () => now }, { customerId: "cus_fake1", status: null });
  await createBillingHandler("checkout", deps)(post({ ...ask, trial_end: 4102444800, trialEnd: 4102444800 }));
  assert(!("trialEnd" in spy.checkouts[0]));
});

Deno.test("checkout et portail : sans prix ou sans clé Stripe configurés, 503", async () => {
  for (const over of [{ priceId: "" }, { stripe: null }]) {
    const { deps, spy } = setup(over as Partial<Deps>);
    const res = await createBillingHandler("checkout", deps)(post(ask));
    assertEquals(res.status, 503);
    assertEquals(spy.customers.length, 0);
  }
  const { deps } = setup({ stripe: null });
  assertEquals((await createBillingHandler("portal", deps)(post(ask))).status, 503);
});

Deno.test("portail : sans client Stripe, 404", async () => {
  const { deps, spy } = setup();
  const res = await createBillingHandler("portal", deps)(post(ask));
  assertEquals(res.status, 404);
  assertEquals(spy.portals.length + spy.customers.length, 0);
});

Deno.test("portail : l'aidant principal reçoit l'adresse du portail, même sans abonnement actif", async () => {
  for (const status of ["active", "canceled", null]) {
    const { deps, spy } = setup({}, { customerId: "cus_fake1", status });
    const res = await createBillingHandler("portal", deps)(post(ask));
    assertEquals(res.status, 200);
    assertEquals(await res.json(), { url: "https://portail.exemple.test/session" });
    assertEquals(spy.portals, [{ customerId: "cus_fake1", returnUrl: `${siteUrl}/abonnement` }]);
  }
});

// --- Client Stripe : un faux fetch, aucun réseau. ---

type Call = { url: string; init: RequestInit };
function fakeFetch(reply: unknown, status = 200) {
  const calls: Call[] = [];
  const doFetch = ((url: string | URL, init: RequestInit) => {
    calls.push({ url: String(url), init });
    return Promise.resolve(new Response(JSON.stringify(reply), { status }));
  }) as typeof fetch;
  return { calls, doFetch };
}
const form = (c: Call) => new URLSearchParams(String(c.init.body));
const header = (c: Call, name: string) => new Headers(c.init.headers).get(name);

Deno.test("stripeApi : crée le client Stripe rattaché à la personne aidée", async () => {
  const { calls, doFetch } = fakeFetch({ id: "cus_fake9" });
  const id = await stripeApi(secretKey, doFetch).createCustomer(careRecipient);
  assertEquals(id, "cus_fake9");
  assertEquals(calls[0].url, "https://api.stripe.com/v1/customers");
  assertEquals(calls[0].init.method, "POST");
  assertEquals(header(calls[0], "authorization"), `Bearer ${secretKey}`);
  assertEquals(form(calls[0]).get("metadata[care_recipient_id]"), careRecipient);
});

Deno.test("stripeApi : la session Checkout est un abonnement au prix donné, rattaché à la personne aidée", async () => {
  const { calls, doFetch } = fakeFetch({ url: "https://checkout.exemple.test/s" });
  const url = await stripeApi(secretKey, doFetch).createCheckoutSession({
    customerId: "cus_fake1",
    priceId,
    careRecipientId: careRecipient,
    successUrl: "https://a.test/ok",
    cancelUrl: "https://a.test/non",
  });
  assertEquals(url, "https://checkout.exemple.test/s");
  assertEquals(calls[0].url, "https://api.stripe.com/v1/checkout/sessions");
  const f = form(calls[0]);
  assertEquals(f.get("mode"), "subscription");
  assertEquals(f.get("customer"), "cus_fake1");
  assertEquals(f.get("line_items[0][price]"), priceId);
  assertEquals(f.get("line_items[0][quantity]"), "1");
  assertEquals(f.get("client_reference_id"), careRecipient);
  // Le webhook retrouve la personne aidée par ces deux métadonnées.
  assertEquals(f.get("metadata[care_recipient_id]"), careRecipient);
  assertEquals(f.get("subscription_data[metadata][care_recipient_id]"), careRecipient);
  assertEquals(f.get("success_url"), "https://a.test/ok");
  assertEquals(f.get("cancel_url"), "https://a.test/non");
});

Deno.test("stripeApi : trialEnd devient subscription_data[trial_end], absent sans trialEnd", async () => {
  const params = {
    customerId: "cus_fake1",
    priceId,
    careRecipientId: careRecipient,
    successUrl: "https://a.test/ok",
    cancelUrl: "https://a.test/non",
  };
  const withTrial = fakeFetch({ url: "https://checkout.exemple.test/s" });
  await stripeApi(secretKey, withTrial.doFetch).createCheckoutSession({ ...params, trialEnd: 1_800_000_000 });
  const f = form(withTrial.calls[0]);
  assertEquals(f.get("subscription_data[trial_end]"), "1800000000");
  // Stripe refuse trial_end avec trial_period_days : un seul des deux.
  assertEquals(f.has("subscription_data[trial_period_days]"), false);

  const without = fakeFetch({ url: "https://checkout.exemple.test/s" });
  await stripeApi(secretKey, without.doFetch).createCheckoutSession(params);
  assertEquals(form(without.calls[0]).has("subscription_data[trial_end]"), false);
});

Deno.test("stripeApi : la session du portail", async () => {
  const { calls, doFetch } = fakeFetch({ url: "https://portail.exemple.test/s" });
  const url = await stripeApi(secretKey, doFetch).createPortalSession({
    customerId: "cus_fake1",
    returnUrl: "https://a.test/retour",
  });
  assertEquals(url, "https://portail.exemple.test/s");
  assertEquals(calls[0].url, "https://api.stripe.com/v1/billing_portal/sessions");
  assertEquals(form(calls[0]).get("customer"), "cus_fake1");
  assertEquals(form(calls[0]).get("return_url"), "https://a.test/retour");
});

Deno.test("stripeApi : une erreur de Stripe ou une réponse sans adresse lève, sans citer la réponse", async () => {
  const bad = fakeFetch({ error: { message: "détail privé" } }, 402);
  const e = await assertRejects(() => stripeApi(secretKey, bad.doFetch).createCustomer(careRecipient));
  assert(!String(e).includes("détail privé"));
  const noUrl = fakeFetch({});
  await assertRejects(() =>
    stripeApi(secretKey, noUrl.doFetch).createPortalSession({ customerId: "c", returnUrl: "https://a.test" })
  );
});

Deno.test("stripeApi : hasLiveSubscription lit tous les abonnements du client et ne retient que ceux qui facturent", async () => {
  for (const [list, expected] of [
    [[{ status: "canceled" }, { status: "incomplete_expired" }], false],
    [[], false],
    [[{ status: "canceled" }, { status: "past_due" }], true],
    [[{ status: "active" }], true],
  ] as const) {
    const { calls, doFetch } = fakeFetch({ data: list });
    assertEquals(await stripeApi(secretKey, doFetch).hasLiveSubscription("cus_fake1"), expected);
    const url = new URL(calls[0].url);
    assertEquals(url.origin + url.pathname, "https://api.stripe.com/v1/subscriptions");
    assertEquals(url.searchParams.get("customer"), "cus_fake1");
    assertEquals(url.searchParams.get("status"), "all");
    assertEquals(calls[0].init.method, "GET");
  }
});

// --- Base : un faux fetch vers l'Auth et PostgREST. ---

Deno.test("supabaseDeps : l'abonnement se lit avec la clé service, le rôle avec le jeton de l'appelant", async () => {
  const { calls, doFetch } = fakeFetch([{ stripe_customer_id: "cus_fake1", status: "active" }]);
  const d = supabaseDeps({
    supabaseUrl: "https://api.exemple.test/",
    anonKey: "anon-test",
    serviceKey: "service-test",
    fetch: doFetch,
  });
  assertEquals(await d.findSubscription(careRecipient), {
    customerId: "cus_fake1",
    status: "active",
    trialEndsAt: null,
  });
  assertEquals(new URL(calls[0].url).searchParams.get("select"), "stripe_customer_id,status,trial_ends_at");
  assert(calls[0].url.startsWith("https://api.exemple.test/rest/v1/subscriptions?"));
  assertEquals(new URL(calls[0].url).searchParams.get("care_recipient_id"), `eq.${careRecipient}`);
  assertEquals(header(calls[0], "authorization"), "Bearer service-test");

  await d.isPrincipal("jeton-x", caller, careRecipient);
  const q = new URL(calls[1].url).searchParams;
  assertEquals(q.get("role"), "eq.principal");
  assertEquals(q.get("joined_at"), "not.is.null");
  assertEquals(q.get("profile_id"), `eq.${caller}`);
  assertEquals(q.get("care_recipient_id"), `eq.${careRecipient}`);
  assertEquals(header(calls[1], "authorization"), "Bearer jeton-x");
  assertEquals(header(calls[1], "apikey"), "anon-test");
});

function sequenceFetch(replies: unknown[]) {
  const calls: Call[] = [];
  const doFetch = ((url: string | URL, init: RequestInit) => {
    calls.push({ url: String(url), init });
    return Promise.resolve(new Response(JSON.stringify(replies.shift() ?? []), { status: 200 }));
  }) as typeof fetch;
  return { calls, doFetch };
}
const config = (doFetch: typeof fetch) => ({
  supabaseUrl: "https://api.exemple.test",
  anonKey: "a",
  serviceKey: "s",
  fetch: doFetch,
});

Deno.test("supabaseDeps : findSubscription lit la fin de l'essai", async () => {
  const { doFetch } = sequenceFetch([[{
    stripe_customer_id: null,
    status: null,
    trial_ends_at: "2026-12-20T10:00:00+00:00",
  }]]);
  assertEquals(await supabaseDeps(config(doFetch)).findSubscription(careRecipient), {
    customerId: null,
    status: null,
    trialEndsAt: new Date("2026-12-20T10:00:00Z"),
  });
});

Deno.test("supabaseDeps : sans ligne, findSubscription rend null", async () => {
  const { doFetch } = sequenceFetch([[]]);
  assertEquals(await supabaseDeps(config(doFetch)).findSubscription(careRecipient), null);
});

Deno.test("supabaseDeps : le client Stripe ne s'écrit que s'il est vide", async () => {
  const { calls, doFetch } = sequenceFetch([[{ care_recipient_id: careRecipient }]]);
  const saved = await supabaseDeps(config(doFetch)).saveCustomerId(careRecipient, "cus_fake1");
  assertEquals(saved, "cus_fake1");
  assertEquals(calls.length, 1);
  assertEquals(calls[0].init.method, "PATCH");
  const q = new URL(calls[0].url).searchParams;
  assertEquals(q.get("care_recipient_id"), `eq.${careRecipient}`);
  assertEquals(q.get("stripe_customer_id"), "is.null");
  assertEquals(JSON.parse(String(calls[0].init.body)), { stripe_customer_id: "cus_fake1" });
  assertEquals(new Headers(calls[0].init.headers).get("prefer"), "return=representation");
});

Deno.test("supabaseDeps : si une autre demande a posé son client Stripe, c'est lui qui est rendu", async () => {
  // PATCH : 0 ligne touchée ; puis relecture : le client posé entre-temps.
  const { doFetch } = sequenceFetch([[], [{ stripe_customer_id: "cus_fake_gagnant", status: null }]]);
  assertEquals(
    await supabaseDeps(config(doFetch)).saveCustomerId(careRecipient, "cus_fake1"),
    "cus_fake_gagnant",
  );
  // Aucun client relu : l'état est incohérent, on échoue plutôt que d'ouvrir Checkout sur un client non enregistré.
  const none = sequenceFetch([[], []]);
  await assertRejects(() => supabaseDeps(config(none.doFetch)).saveCustomerId(careRecipient, "cus_fake1"));
});

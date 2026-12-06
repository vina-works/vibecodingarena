import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1.0.13";
import {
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
  checkouts: Record<string, string>[];
  portals: Record<string, string>[];
  principalChecks: string[][];
};

function setup(
  over: Partial<Deps> = {},
  subscription: Subscription | null = { customerId: null, status: null },
  stripeOver: Partial<StripeApi> = {},
) {
  const spy: Spy = { customers: [], saved: [], checkouts: [], portals: [], principalChecks: [] };
  const stripe: StripeApi = {
    createCustomer: (id) => {
      spy.customers.push(id);
      return Promise.resolve("cus_fake_new");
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
      return Promise.resolve();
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
    const res = await createBillingHandler(kind, deps)(post(ask));
    assertEquals(res.status, 502);
    assert(!JSON.stringify(await res.json()).includes("secret-de-stripe"));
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

Deno.test("checkout : un abonnement annulé, expiré ou sans carte ouvre un nouveau Checkout", async () => {
  for (const status of ["canceled", "incomplete", "incomplete_expired", null]) {
    const { deps, spy } = setup({}, { customerId: "cus_fake1", status });
    const res = await createBillingHandler("checkout", deps)(post(ask));
    assertEquals(res.status, 200, String(status));
    assertEquals(spy.checkouts.length, 1);
  }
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

Deno.test("stripeApi : crée le client Stripe avec une clé d'idempotence liée à la personne aidée", async () => {
  const { calls, doFetch } = fakeFetch({ id: "cus_fake9" });
  const id = await stripeApi(secretKey, doFetch).createCustomer(careRecipient);
  assertEquals(id, "cus_fake9");
  assertEquals(calls[0].url, "https://api.stripe.com/v1/customers");
  assertEquals(calls[0].init.method, "POST");
  assertEquals(header(calls[0], "authorization"), `Bearer ${secretKey}`);
  assertEquals(header(calls[0], "idempotency-key"), `customer-${careRecipient}`);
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

// --- Base : un faux fetch vers l'Auth et PostgREST. ---

Deno.test("supabaseDeps : l'abonnement se lit avec la clé service, le rôle avec le jeton de l'appelant", async () => {
  const { calls, doFetch } = fakeFetch([{ stripe_customer_id: "cus_fake1", status: "active" }]);
  const d = supabaseDeps({
    supabaseUrl: "https://api.exemple.test/",
    anonKey: "anon-test",
    serviceKey: "service-test",
    fetch: doFetch,
  });
  assertEquals(await d.findSubscription(careRecipient), { customerId: "cus_fake1", status: "active" });
  assert(calls[0].url.startsWith("https://api.exemple.test/rest/v1/subscriptions?"));
  assertEquals(new URL(calls[0].url).searchParams.get("care_recipient_id"), `eq.${careRecipient}`);
  assertEquals(header(calls[0], "authorization"), "Bearer service-test");

  await d.isPrincipal("jeton-x", caller, careRecipient);
  const q = new URL(calls[1].url).searchParams;
  assertEquals(q.get("role"), "eq.principal");
  assertEquals(q.get("joined_at"), "not.is.null");
  assertEquals(header(calls[1], "authorization"), "Bearer jeton-x");
  assertEquals(header(calls[1], "apikey"), "anon-test");
});

Deno.test("supabaseDeps : sans ligne, findSubscription rend null ; le client Stripe ne s'écrit que s'il est vide", async () => {
  const empty = fakeFetch([]);
  const d = supabaseDeps({
    supabaseUrl: "https://api.exemple.test",
    anonKey: "a",
    serviceKey: "s",
    fetch: empty.doFetch,
  });
  assertEquals(await d.findSubscription(careRecipient), null);
  await d.saveCustomerId(careRecipient, "cus_fake1");
  const patch = empty.calls[1];
  assertEquals(patch.init.method, "PATCH");
  const q = new URL(patch.url).searchParams;
  assertEquals(q.get("care_recipient_id"), `eq.${careRecipient}`);
  assertEquals(q.get("stripe_customer_id"), "is.null");
  assertEquals(JSON.parse(String(patch.init.body)), { stripe_customer_id: "cus_fake1" });
});

import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import {
  createHandler,
  type Deps,
  MAX_BODY_BYTES,
  MESSAGES,
  type Row,
  StripeHttpError,
  stripeSubscriptions,
  type SubscriptionState,
  supabaseDeps,
  type Values,
  verifySignature,
} from "./handler.ts";

// Valeurs inventées, sans clé ni identifiant Stripe réel.
const secret = "secret-webhook-de-test";
const careRecipient = "8a0c6f0e-3b7d-4c1a-9f2e-1d2c3b4a5f60";
const other = "11111111-2222-4333-8444-555555555555";
const now = new Date("2026-12-06T10:00:00.000Z");
const nowSeconds = Math.floor(now.getTime() / 1000);
const periodEnd = 1_800_000_000; // 2027-01-15T08:00:00Z

const enc = new TextEncoder();
const hex = (bytes: ArrayBuffer) =>
  Array.from(new Uint8Array(bytes), (b) => b.toString(16).padStart(2, "0")).join("");

async function sign(body: string, key = secret, t = nowSeconds): Promise<string> {
  const k = await crypto.subtle.importKey("raw", enc.encode(key), { name: "HMAC", hash: "SHA-256" }, false, [
    "sign",
  ]);
  return `t=${t},v1=${hex(await crypto.subtle.sign("HMAC", k, enc.encode(`${t}.${body}`)))}`;
}

function sub(over: Partial<SubscriptionState> = {}): SubscriptionState {
  return {
    id: "sub_fake1",
    customerId: "cus_fake1",
    status: "active",
    careRecipientId: careRecipient,
    currentPeriodEnd: periodEnd,
    ...over,
  };
}

/** Faux magasin en mémoire : même règle que la base (une ligne par personne aidée). */
function setup(
  state: SubscriptionState | Error = sub(),
  rows: Row[] = [{ careRecipientId: careRecipient, customerId: null, subscriptionId: null, status: null }],
  over: Partial<Deps> = {},
  /** États (ou erreurs) que Stripe rend pour d'autres abonnements que celui de l'événement. */
  others: Record<string, SubscriptionState | Error> = {},
) {
  const store = new Map(rows.map((r) => [r.careRecipientId, { ...r }]));
  const spy = { retrieved: [] as string[], saves: [] as [string, string | null, Values][] };
  const deps: Deps = {
    webhookSecret: secret,
    stripe: {
      retrieveSubscription: (id) => {
        spy.retrieved.push(id);
        const answer = others[id] ?? state;
        return answer instanceof Error ? Promise.reject(answer) : Promise.resolve(answer);
      },
    },
    findRow: (by) => {
      const all = [...store.values()];
      const row = "careRecipientId" in by
        ? store.get(by.careRecipientId)
        : all.find((r) => r.customerId === by.customerId);
      return Promise.resolve(row ? { ...row } : null);
    },
    saveSubscription: (id, previous, values) => {
      spy.saves.push([id, previous, values]);
      const row = store.get(id)!;
      if (row.subscriptionId !== previous) return Promise.resolve(false);
      store.set(id, {
        careRecipientId: id,
        customerId: values.customerId,
        subscriptionId: values.subscriptionId,
        status: values.status,
      });
      return Promise.resolve(true);
    },
    now: () => now,
    ...over,
  };
  return { deps, spy, store };
}

async function deliver(deps: Deps, event: unknown, header?: string | null) {
  const body = typeof event === "string" ? event : JSON.stringify(event);
  const headers: Record<string, string> = {};
  const sig = header === undefined ? await sign(body) : header;
  if (sig) headers["stripe-signature"] = sig;
  return await createHandler(deps)(
    new Request("https://exemple.test/f", { method: "POST", headers, body }),
  );
}

const subscriptionEvent = (type: string, id = "sub_fake1") => ({
  id: "evt_fake1",
  type,
  data: { object: { id, object: "subscription" } },
});
const checkoutEvent = {
  id: "evt_fake2",
  type: "checkout.session.completed",
  data: {
    object: { mode: "subscription", subscription: "sub_fake1", customer: "cus_fake1", client_reference_id: careRecipient },
  },
};
const invoiceEvent = (object: unknown) => ({ id: "evt_fake3", type: "invoice.payment_failed", data: { object } });

// --- Signature ---

Deno.test("signature : sans en-tête, ou avec une mauvaise valeur, 400 et aucune écriture", async () => {
  const body = JSON.stringify(subscriptionEvent("customer.subscription.updated"));
  const headers = [
    null,
    "n'importe quoi",
    await sign(body, "un-autre-secret"),
    await sign(body + " "),
    await sign(body, secret, nowSeconds - 3600),
    `t=${nowSeconds},v1=zz`,
    `v1=${"a".repeat(64)}`,
  ];
  for (const header of headers) {
    const { deps, spy } = setup();
    const res = await deliver(deps, body, header);
    assertEquals(res.status, 400, String(header));
    assertEquals((await res.json()).error, MESSAGES.badSignature);
    assertEquals(spy.retrieved.length + spy.saves.length, 0);
  }
});

Deno.test("signature : plusieurs v1 (rotation de secret), un seul valide, passe", async () => {
  const body = JSON.stringify(subscriptionEvent("customer.subscription.updated"));
  const good = await sign(body);
  const header = `t=${nowSeconds},v1=${"0".repeat(64)},${good.split(",")[1]}`;
  assert(await verifySignature(body, header, secret, now));
  assert(!await verifySignature(body, header, "autre", now));
});

Deno.test("signature : un horodatage à plus de cinq minutes est refusé, pas un de quatre", async () => {
  const body = "{}";
  assert(!await verifySignature(body, await sign(body, secret, nowSeconds - 301), secret, now));
  assert(await verifySignature(body, await sign(body, secret, nowSeconds - 240), secret, now));
});

Deno.test("sans STRIPE_WEBHOOK_SECRET ou sans clé Stripe, 503 et aucune écriture", async () => {
  for (const over of [{ webhookSecret: "" }, { stripe: null }]) {
    const { deps, spy } = setup(sub(), undefined, over as Partial<Deps>);
    const res = await deliver(deps, subscriptionEvent("customer.subscription.updated"));
    assertEquals(res.status, 503);
    assertEquals(spy.saves.length, 0);
  }
});

Deno.test("refuse ce qui n'est pas un POST", async () => {
  const { deps } = setup();
  const res = await createHandler(deps)(new Request("https://exemple.test/f", { method: "GET" }));
  assertEquals(res.status, 405);
});

Deno.test("un corps signé mais qui n'est pas du JSON répond 400", async () => {
  const { deps, spy } = setup();
  assertEquals((await deliver(deps, "pas du json")).status, 400);
  assertEquals(spy.saves.length, 0);
});

Deno.test("réponses JSON : en-tête cache-control no-store", async () => {
  const { deps } = setup();
  const ok = await deliver(deps, checkoutEvent);
  assertEquals(ok.status, 200);
  assertEquals(ok.headers.get("cache-control"), "no-store");

  const err = await createHandler(deps)(new Request("https://exemple.test/f", { method: "GET" }));
  assertEquals(err.status, 405);
  assertEquals(err.headers.get("cache-control"), "no-store");
});

Deno.test("un corps au-delà de MAX_BODY_BYTES répond 413 sans lire ni écrire", async () => {
  const { deps, spy } = setup();
  const oversized = "x".repeat(MAX_BODY_BYTES + 1);
  const res = await createHandler(deps)(
    new Request("https://exemple.test/f", { method: "POST", body: oversized }),
  );
  assertEquals(res.status, 413);
  assertEquals(res.headers.get("cache-control"), "no-store");
  assertEquals((await res.json()).error, MESSAGES.payloadTooLarge);
  assertEquals(spy.retrieved.length + spy.saves.length, 0);

  const declared = await createHandler(deps)(
    new Request("https://exemple.test/f", {
      method: "POST",
      headers: { "content-length": String(MAX_BODY_BYTES + 1) },
      body: "{}",
    }),
  );
  assertEquals(declared.status, 413);
});

// --- Événements ---

Deno.test("checkout.session.completed : l'état de l'abonnement est relu chez Stripe puis écrit", async () => {
  const { deps, spy, store } = setup();
  const res = await deliver(deps, checkoutEvent);
  assertEquals(res.status, 200);
  assertEquals(spy.retrieved, ["sub_fake1"]);
  assertEquals(spy.saves.length, 1);
  assertEquals(spy.saves[0][2], {
    customerId: "cus_fake1",
    subscriptionId: "sub_fake1",
    status: "active",
    currentPeriodEnd: "2027-01-15T08:00:00.000Z",
  });
  assertEquals(store.get(careRecipient)?.status, "active");
});

Deno.test("checkout.session.completed sans abonnement (paiement unique) : ignoré", async () => {
  const { deps, spy } = setup();
  const event = { ...checkoutEvent, data: { object: { mode: "payment", subscription: null } } };
  assertEquals((await deliver(deps, event)).status, 200);
  assertEquals(spy.retrieved.length + spy.saves.length, 0);
});

Deno.test("customer.subscription.updated : le statut relu est écrit", async () => {
  const { deps, store } = setup(sub({ status: "past_due" }));
  assertEquals((await deliver(deps, subscriptionEvent("customer.subscription.updated"))).status, 200);
  assertEquals(store.get(careRecipient)?.status, "past_due");
});

Deno.test("customer.subscription.deleted : le statut passe à canceled", async () => {
  const { deps, store } = setup(sub({ status: "canceled" }), [
    { careRecipientId: careRecipient, customerId: "cus_fake1", subscriptionId: "sub_fake1", status: "active" },
  ]);
  assertEquals((await deliver(deps, subscriptionEvent("customer.subscription.deleted"))).status, 200);
  assertEquals(store.get(careRecipient)?.status, "canceled");
});

Deno.test("invoice.payment_failed : l'abonnement de la facture, ancienne ou nouvelle forme", async () => {
  for (
    const object of [
      { subscription: "sub_fake1" },
      { subscription: { id: "sub_fake1" } },
      { parent: { subscription_details: { subscription: "sub_fake1" } } },
    ]
  ) {
    const { deps, store } = setup(sub({ status: "past_due" }));
    assertEquals((await deliver(deps, invoiceEvent(object))).status, 200);
    assertEquals(store.get(careRecipient)?.status, "past_due");
  }
});

Deno.test("invoice.payment_failed sans abonnement, et événement inconnu : 200, rien d'écrit", async () => {
  for (const event of [invoiceEvent({ subscription: null }), { id: "evt_x", type: "customer.created", data: { object: {} } }]) {
    const { deps, spy } = setup();
    assertEquals((await deliver(deps, event)).status, 200);
    assertEquals(spy.retrieved.length + spy.saves.length, 0);
  }
});

Deno.test("un événement rejoué deux fois donne le même état que reçu une fois", async () => {
  const once = setup();
  await deliver(once.deps, checkoutEvent);
  const twice = setup();
  await deliver(twice.deps, checkoutEvent);
  assertEquals((await deliver(twice.deps, checkoutEvent)).status, 200);
  assertEquals(twice.store, once.store);
  assertEquals(twice.spy.saves[1][2], twice.spy.saves[0][2]);
});

Deno.test("des événements dans le désordre aboutissent à l'état réel de Stripe, pas à celui de leur corps", async () => {
  // Stripe a annulé. Les corps des événements en retard disent encore « active » : ils sont ignorés.
  const stale = (type: string) => ({
    id: "evt_stale",
    type,
    data: { object: { id: "sub_fake1", object: "subscription", status: "active" } },
  });
  const { deps, store } = setup(sub({ status: "canceled" }));
  await deliver(deps, stale("customer.subscription.deleted"));
  await deliver(deps, stale("customer.subscription.updated"));
  await deliver(deps, checkoutEvent);
  assertEquals(store.get(careRecipient)?.status, "canceled");
});

Deno.test("le `deleted` en retard de l'ancien abonnement n'écrase pas le nouveau", async () => {
  const rows: Row[] = [{ careRecipientId: careRecipient, customerId: "cus_fake1", subscriptionId: "sub_nouveau", status: "active" }];
  const { deps, spy, store } = setup(
    sub({ id: "sub_ancien", status: "canceled" }),
    rows,
    {},
    { sub_nouveau: sub({ id: "sub_nouveau", status: "active" }) },
  );
  assertEquals((await deliver(deps, subscriptionEvent("customer.subscription.deleted", "sub_ancien"))).status, 200);
  assertEquals(spy.saves.length, 0);
  assertEquals(store.get(careRecipient)?.subscriptionId, "sub_nouveau");
});

Deno.test("l'ancien abonnement est annulé chez Stripe mais pas encore en base : le nouveau est écrit", async () => {
  const rows: Row[] = [{ careRecipientId: careRecipient, customerId: "cus_fake1", subscriptionId: "sub_ancien", status: "active" }];
  for (const old of [sub({ id: "sub_ancien", status: "canceled" }), new StripeHttpError(404)]) {
    const { deps, store } = setup(sub({ id: "sub_nouveau" }), rows, {}, { sub_ancien: old });
    assertEquals((await deliver(deps, subscriptionEvent("customer.subscription.updated", "sub_nouveau"))).status, 200);
    assertEquals(store.get(careRecipient)?.subscriptionId, "sub_nouveau");
    assertEquals(store.get(careRecipient)?.status, "active");
  }
});

Deno.test("la personne aidée se retrouve par le client Stripe quand la métadonnée manque", async () => {
  const rows: Row[] = [{ careRecipientId: other, customerId: "cus_fake1", subscriptionId: null, status: null }];
  const { deps, store } = setup(sub({ careRecipientId: null }), rows);
  assertEquals((await deliver(deps, subscriptionEvent("customer.subscription.updated"))).status, 200);
  assertEquals(store.get(other)?.subscriptionId, "sub_fake1");
});

Deno.test("une personne aidée introuvable : 200 (Stripe ne doit pas réessayer), rien d'écrit", async () => {
  const { deps, spy } = setup(sub({ careRecipientId: null }), []);
  assertEquals((await deliver(deps, subscriptionEvent("customer.subscription.updated"))).status, 200);
  assertEquals(spy.saves.length, 0);
});

Deno.test("un statut que la table ne connaît pas n'est pas écrit", async () => {
  const { deps, spy } = setup(sub({ status: "nouveau_statut" }));
  assertEquals((await deliver(deps, subscriptionEvent("customer.subscription.updated"))).status, 200);
  assertEquals(spy.saves.length, 0);
});

Deno.test("un second abonnement ne remplace pas un abonnement encore en vie", async () => {
  for (const status of ["active", "trialing", "past_due", "unpaid", "paused"]) {
    const rows: Row[] = [{ careRecipientId: careRecipient, customerId: "cus_fake1", subscriptionId: "sub_vivant", status }];
    const stripeLive = { sub_vivant: sub({ id: "sub_vivant", status }) };
    const { deps, spy, store } = setup(sub({ id: "sub_second" }), rows, {}, stripeLive);
    assertEquals((await deliver(deps, subscriptionEvent("customer.subscription.updated", "sub_second"))).status, 200);
    assertEquals(spy.saves.length, 0, status);
    assertEquals(store.get(careRecipient)?.subscriptionId, "sub_vivant");
  }
});

Deno.test("un nouvel abonnement remplace un abonnement annulé ou jamais payé", async () => {
  for (const status of ["canceled", "incomplete", "incomplete_expired", null]) {
    const rows: Row[] = [{ careRecipientId: careRecipient, customerId: "cus_fake1", subscriptionId: "sub_ancien", status }];
    const { deps, store } = setup(sub({ id: "sub_nouveau" }), rows);
    assertEquals((await deliver(deps, subscriptionEvent("customer.subscription.updated", "sub_nouveau"))).status, 200);
    assertEquals(store.get(careRecipient)?.subscriptionId, "sub_nouveau");
  }
});

Deno.test("Stripe ou la base en panne : 500 pour que Stripe réessaie, sans citer l'erreur", async () => {
  const failures: [Parameters<typeof setup>[0], Partial<Deps>][] = [
    [new Error("clé cle-secrete refusée"), {}],
    [sub(), { saveSubscription: () => Promise.reject(new Error("cle-secrete")) }],
    [sub(), { saveSubscription: () => Promise.resolve(false) }], // la ligne a bougé entre-temps
    [sub(), { findRow: () => Promise.reject(new Error("cle-secrete")) }],
  ];
  for (const [state, over] of failures) {
    const { deps } = setup(state, undefined, over);
    const res = await deliver(deps, subscriptionEvent("customer.subscription.updated"));
    assertEquals(res.status, 500);
    assert(!JSON.stringify(await res.json()).includes("cle-secrete"));
  }
});

Deno.test("sans métadonnée utilisable ni client connu, l'indice de la session retrouve la personne aidée", async () => {
  for (const careRecipientId of [null, other]) { // `other` : un identifiant sans ligne en base
    const { deps, store } = setup(sub({ careRecipientId, customerId: "cus_inconnu" }));
    assertEquals((await deliver(deps, checkoutEvent)).status, 200);
    assertEquals(store.get(careRecipient)?.subscriptionId, "sub_fake1");
  }
});

Deno.test("un abonnement inconnu de Stripe (404) est acquitté ; une autre erreur de Stripe répond 500 avec son statut dans le journal", async () => {
  const unknown = setup(new StripeHttpError(404));
  assertEquals((await deliver(unknown.deps, subscriptionEvent("customer.subscription.updated"))).status, 200);
  assertEquals(unknown.spy.saves.length, 0);

  const denied = setup(new StripeHttpError(401));
  const logs = captureErrors();
  const res = await deliver(denied.deps, subscriptionEvent("customer.subscription.updated"));
  logs.restore();
  assertEquals(res.status, 500);
  const line = logs.lines.join(" ");
  assert(line.includes("stripe subscriptions : 401"));
  assert(!line.includes("sub_fake1"));
});

Deno.test("deux événements du même abonnement qui se croisent : le perdant du compare-and-swap réécrit, sans 500", async () => {
  const { deps, store } = setup();
  let first = true;
  const save = deps.saveSubscription;
  deps.saveSubscription = (id, previous, values, at) => {
    if (first) {
      // L'autre événement a écrit entre notre lecture et notre écriture.
      first = false;
      store.set(id, { careRecipientId: id, customerId: values.customerId, subscriptionId: values.subscriptionId, status: values.status });
      return Promise.resolve(false);
    }
    return save(id, previous, values, at);
  };
  assertEquals((await deliver(deps, checkoutEvent)).status, 200);
  assertEquals(store.get(careRecipient)?.status, "active");
});

function captureErrors() {
  const original = console.error;
  const lines: string[] = [];
  console.error = (...args: unknown[]) => void lines.push(args.join(" "));
  return { lines, restore: () => (console.error = original) };
}

// --- Client Stripe et base : faux fetch, aucun réseau ---

function fakeFetch(reply: unknown, status = 200) {
  const calls: { url: string; init: RequestInit }[] = [];
  const doFetch = ((url: string | URL, init: RequestInit) => {
    calls.push({ url: String(url), init });
    return Promise.resolve(new Response(JSON.stringify(reply), { status }));
  }) as typeof fetch;
  return { calls, doFetch };
}

Deno.test("stripeSubscriptions : relit l'abonnement, période sur l'abonnement ou sur ses lignes", async () => {
  const shapes = [
    { current_period_end: periodEnd },
    { items: { data: [{ current_period_end: periodEnd }] } },
  ];
  for (const extra of shapes) {
    const { calls, doFetch } = fakeFetch({
      id: "sub_fake1",
      customer: { id: "cus_fake1" },
      status: "active",
      metadata: { care_recipient_id: careRecipient },
      ...extra,
    });
    const state = await stripeSubscriptions("cle-stripe-de-test", doFetch).retrieveSubscription("sub_fake1");
    assertEquals(state, sub());
    assertEquals(calls[0].url, "https://api.stripe.com/v1/subscriptions/sub_fake1");
    assertEquals(calls[0].init.redirect, "error");
    assertEquals(new Headers(calls[0].init.headers).get("authorization"), "Bearer cle-stripe-de-test");
  }
});

Deno.test("stripeSubscriptions : une erreur de Stripe lève sans citer la réponse", async () => {
  const { doFetch } = fakeFetch({ error: { message: "détail privé" } }, 404);
  try {
    await stripeSubscriptions("k", doFetch).retrieveSubscription("sub_fake1");
    throw new Error("devait lever");
  } catch (e) {
    assert(!String(e).includes("détail privé") && String(e) !== "Error: devait lever");
  }
});

Deno.test("supabaseDeps : la lecture et l'écriture conditionnelle de la ligne d'abonnement", async () => {
  const { calls, doFetch } = fakeFetch([
    { care_recipient_id: careRecipient, stripe_customer_id: "cus_fake1", stripe_subscription_id: "sub_fake1", status: "active" },
  ]);
  const d = supabaseDeps({ supabaseUrl: "https://api.exemple.test/", serviceKey: "service-test", fetch: doFetch });
  assertEquals(await d.findRow({ customerId: "cus_fake1" }), {
    careRecipientId: careRecipient,
    customerId: "cus_fake1",
    subscriptionId: "sub_fake1",
    status: "active",
  });
  assertEquals(new URL(calls[0].url).searchParams.get("stripe_customer_id"), "eq.cus_fake1");
  assertEquals(calls[0].init.redirect, "error");

  const ok = await d.saveSubscription(
    careRecipient,
    "sub_fake1",
    { customerId: "cus_fake1", subscriptionId: "sub_fake2", status: "active", currentPeriodEnd: null },
    now,
  );
  assert(ok);
  const patch = calls[1];
  assertEquals(patch.init.method, "PATCH");
  assertEquals(patch.init.redirect, "error");
  const q = new URL(patch.url).searchParams;
  assertEquals(q.get("care_recipient_id"), `eq.${careRecipient}`);
  // Compare-and-swap : la ligne ne change que si elle porte encore l'abonnement lu.
  assertEquals(q.get("stripe_subscription_id"), "eq.sub_fake1");
  assertEquals(JSON.parse(String(patch.init.body)), {
    stripe_customer_id: "cus_fake1",
    stripe_subscription_id: "sub_fake2",
    status: "active",
    current_period_end: null,
    updated_at: now.toISOString(),
  });
  assertEquals(new Headers(patch.init.headers).get("authorization"), "Bearer service-test");

  await d.saveSubscription(careRecipient, null, { customerId: "c", subscriptionId: "s", status: "active", currentPeriodEnd: null }, now);
  assertEquals(new URL(calls[2].url).searchParams.get("stripe_subscription_id"), "is.null");
});

Deno.test("supabaseDeps : une écriture qui ne touche aucune ligne rend false, et findRow sait chercher par personne aidée", async () => {
  const { calls, doFetch } = fakeFetch([]);
  const d = supabaseDeps({ supabaseUrl: "https://api.exemple.test", serviceKey: "s", fetch: doFetch });
  const values = { customerId: "c", subscriptionId: "s", status: "active", currentPeriodEnd: null };
  assertEquals(await d.saveSubscription(careRecipient, "sub_fake1", values, now), false);
  assertEquals(new Headers(calls[0].init.headers).get("prefer"), "return=representation");
  assertEquals(await d.findRow({ careRecipientId: careRecipient }), null);
  assertEquals(new URL(calls[1].url).searchParams.get("care_recipient_id"), `eq.${careRecipient}`);
});

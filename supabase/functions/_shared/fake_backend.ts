// Faux Auth, faux PostgREST et faux Stripe derrière un seul `fetch`, pour les
// tests de câblage des `index.ts` : aucun réseau.

export const FAKE_CALLER = "11111111-2222-4333-8444-555555555555";
export const FAKE_CARE_RECIPIENT = "8a0c6f0e-3b7d-4c1a-9f2e-1d2c3b4a5f60";

export const FAKE_ENV: Record<string, string> = {
  SUPABASE_URL: "https://api.exemple.test",
  SUPABASE_ANON_KEY: "anon-de-test",
  SUPABASE_SERVICE_ROLE_KEY: "service-de-test",
  STRIPE_SECRET_KEY: "cle-stripe-de-test",
  STRIPE_PRICE_ID: "price_fake1",
  SITE_URL: "https://vca.exemple.test",
};

/** Un aidant principal dont l'abonnement est annulé, avec un client Stripe déjà connu. */
export function fakeBackend(options: { trialEndsAt?: string | null } = {}) {
  const calls: string[] = [];
  /** Ce que chaque appel a envoyé : pour vérifier les clés, le prix et les adresses. */
  const requests: { path: string; authorization: string | null; apikey: string | null; body: URLSearchParams }[] = [];
  const doFetch = ((input: string | URL, init?: RequestInit) => {
    const url = new URL(String(input));
    calls.push(url.pathname);
    const headers = new Headers(init?.headers);
    const raw = typeof init?.body === "string" ? init.body : String(init?.body ?? "");
    requests.push({
      path: url.pathname,
      authorization: headers.get("authorization"),
      apikey: headers.get("apikey"),
      body: new URLSearchParams(raw),
    });
    let body: unknown = [];
    if (url.pathname === "/auth/v1/user") body = { id: FAKE_CALLER };
    else if (url.pathname === "/rest/v1/circle_members") body = [{ id: "membre" }];
    else if (url.pathname === "/rest/v1/subscriptions") {
      body = [{ stripe_customer_id: "cus_fake1", status: "canceled", trial_ends_at: options.trialEndsAt ?? null }];
    } else if (url.pathname === "/v1/subscriptions") body = { data: [] };
    else if (url.pathname === "/v1/checkout/sessions") body = { url: "https://checkout.exemple.test/s" };
    else if (url.pathname === "/v1/billing_portal/sessions") body = { url: "https://portail.exemple.test/s" };
    return Promise.resolve(new Response(JSON.stringify(body), { status: 200 }));
  }) as typeof fetch;
  return { calls, requests, doFetch };
}

export function fakeRequest(): Request {
  return new Request("https://exemple.test/f", {
    method: "POST",
    headers: { authorization: "Bearer jeton-de-test", "content-type": "application/json" },
    body: JSON.stringify({ care_recipient_id: FAKE_CARE_RECIPIENT }),
  });
}

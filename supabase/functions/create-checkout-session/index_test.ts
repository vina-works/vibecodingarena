import { assertEquals } from "jsr:@std/assert@1.0.13";
import { FAKE_ENV, fakeBackend, fakeRequest } from "../_shared/fake_backend.ts";
import { handler } from "./index.ts";

Deno.test("create-checkout-session : ouvre Checkout, jamais le portail", async () => {
  const { calls, doFetch } = fakeBackend();
  const res = await handler((k) => FAKE_ENV[k], doFetch)(fakeRequest());
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { url: "https://checkout.exemple.test/s" });
  assertEquals(calls.includes("/v1/checkout/sessions"), true);
  assertEquals(calls.includes("/v1/billing_portal/sessions"), false);
});

Deno.test("create-checkout-session : chaque appel porte la bonne clé, le prix de l'environnement et l'adresse du site", async () => {
  const { requests, doFetch } = fakeBackend();
  await handler((k) => FAKE_ENV[k], doFetch)(fakeRequest());
  const at = (path: string) => requests.find((r) => r.path === path)!;
  // L'Auth et la lecture du rôle : clé publique, jeton de l'appelant.
  assertEquals(at("/auth/v1/user").apikey, FAKE_ENV.SUPABASE_ANON_KEY);
  assertEquals(at("/auth/v1/user").authorization, "Bearer jeton-de-test");
  assertEquals(at("/rest/v1/circle_members").apikey, FAKE_ENV.SUPABASE_ANON_KEY);
  assertEquals(at("/rest/v1/circle_members").authorization, "Bearer jeton-de-test");
  // L'abonnement : clé secrète de Supabase.
  assertEquals(at("/rest/v1/subscriptions").authorization, `Bearer ${FAKE_ENV.SUPABASE_SERVICE_ROLE_KEY}`);
  // Stripe : clé secrète de Stripe, prix de l'environnement, retour sur SITE_URL.
  const session = at("/v1/checkout/sessions");
  assertEquals(session.authorization, `Bearer ${FAKE_ENV.STRIPE_SECRET_KEY}`);
  assertEquals(session.body.get("line_items[0][price]"), FAKE_ENV.STRIPE_PRICE_ID);
  assertEquals(session.body.get("success_url"), `${FAKE_ENV.SITE_URL}/abonnement?retour=ok`);
});

Deno.test("create-checkout-session : sans clé secrète de Supabase, 500", async () => {
  const { doFetch } = fakeBackend();
  const env: Record<string, string> = { ...FAKE_ENV, SUPABASE_SERVICE_ROLE_KEY: "" };
  const res = await handler((k) => env[k], doFetch)(fakeRequest());
  assertEquals(res.status, 500);
});

Deno.test("create-checkout-session : sans STRIPE_PRICE_ID, 503", async () => {
  const { doFetch } = fakeBackend();
  const env: Record<string, string> = { ...FAKE_ENV, STRIPE_PRICE_ID: "" };
  assertEquals((await handler((k) => env[k], doFetch)(fakeRequest())).status, 503);
});

Deno.test("create-checkout-session : l'essai restant de la base arrive chez Stripe en secondes Unix", async () => {
  const end = new Date(Date.now() + 10 * 24 * 3_600_000);
  const { requests, doFetch } = fakeBackend({ trialEndsAt: end.toISOString() });
  const res = await handler((k) => FAKE_ENV[k], doFetch)(fakeRequest());
  assertEquals(res.status, 200);
  const session = requests.find((r) => r.path === "/v1/checkout/sessions")!;
  assertEquals(session.body.get("subscription_data[trial_end]"), String(Math.floor(end.getTime() / 1000)));
});

Deno.test("create-checkout-session : sans essai en cours, pas de trial_end", async () => {
  for (const trialEndsAt of [null, new Date(Date.now() - 3_600_000).toISOString()]) {
    const { requests, doFetch } = fakeBackend({ trialEndsAt });
    await handler((k) => FAKE_ENV[k], doFetch)(fakeRequest());
    const session = requests.find((r) => r.path === "/v1/checkout/sessions")!;
    assertEquals(session.body.has("subscription_data[trial_end]"), false);
  }
});

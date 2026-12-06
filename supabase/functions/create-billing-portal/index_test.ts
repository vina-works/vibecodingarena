import { assertEquals } from "jsr:@std/assert@1.0.13";
import { FAKE_ENV, fakeBackend, fakeRequest } from "../_shared/fake_backend.ts";
import { handler } from "./index.ts";

Deno.test("create-billing-portal : ouvre le portail, jamais Checkout", async () => {
  const { calls, doFetch } = fakeBackend();
  const res = await handler((k) => FAKE_ENV[k], doFetch)(fakeRequest());
  assertEquals(res.status, 200);
  assertEquals(res.headers.get("cache-control"), "no-store");
  assertEquals(await res.json(), { url: "https://portail.exemple.test/s" });
  assertEquals(calls.includes("/v1/billing_portal/sessions"), true);
  assertEquals(calls.includes("/v1/checkout/sessions"), false);
});

Deno.test("create-billing-portal : chaque appel porte la bonne clé et l'adresse de retour du site", async () => {
  const { requests, doFetch } = fakeBackend();
  await handler((k) => FAKE_ENV[k], doFetch)(fakeRequest());
  const at = (path: string) => requests.find((r) => r.path === path)!;
  assertEquals(at("/auth/v1/user").apikey, FAKE_ENV.SUPABASE_ANON_KEY);
  assertEquals(at("/rest/v1/circle_members").authorization, "Bearer jeton-de-test");
  assertEquals(at("/rest/v1/subscriptions").authorization, `Bearer ${FAKE_ENV.SUPABASE_SERVICE_ROLE_KEY}`);
  const session = at("/v1/billing_portal/sessions");
  assertEquals(session.authorization, `Bearer ${FAKE_ENV.STRIPE_SECRET_KEY}`);
  assertEquals(session.body.get("customer"), "cus_fake1");
  assertEquals(session.body.get("return_url"), `${FAKE_ENV.SITE_URL}/abonnement`);
});

Deno.test("create-billing-portal : le portail ne demande pas de prix", async () => {
  const { doFetch } = fakeBackend();
  const env: Record<string, string> = { ...FAKE_ENV, STRIPE_PRICE_ID: "" };
  assertEquals((await handler((k) => env[k], doFetch)(fakeRequest())).status, 200);
});

Deno.test("create-billing-portal : sans clé secrète de Supabase, 500", async () => {
  const { doFetch } = fakeBackend();
  const env: Record<string, string> = { ...FAKE_ENV, SUPABASE_SERVICE_ROLE_KEY: "" };
  assertEquals((await handler((k) => env[k], doFetch)(fakeRequest())).status, 500);
});

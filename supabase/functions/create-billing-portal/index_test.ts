import { assertEquals } from "jsr:@std/assert@1.0.13";
import { FAKE_ENV, fakeBackend, fakeRequest } from "../_shared/fake_backend.ts";
import { handler } from "./index.ts";

Deno.test("create-billing-portal : ouvre le portail, jamais Checkout", async () => {
  const { calls, doFetch } = fakeBackend();
  const res = await handler((k) => FAKE_ENV[k], doFetch)(fakeRequest());
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { url: "https://portail.exemple.test/s" });
  assertEquals(calls.includes("/v1/billing_portal/sessions"), true);
  assertEquals(calls.includes("/v1/checkout/sessions"), false);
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

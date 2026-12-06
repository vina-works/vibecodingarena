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

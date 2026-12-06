// Point d'entrée de `stripe-webhook` : lit l'environnement et branche Stripe et
// la base sur la logique de `handler.ts`, testée sans réseau.
import { createHandler, json, MESSAGES, stripeSubscriptions, supabaseDeps } from "./handler.ts";

const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
if (!serviceKey) {
  // Seule l'absence est signalée, jamais la valeur.
  console.error("stripe-webhook : SUPABASE_SERVICE_ROLE_KEY absente");
  Deno.serve(() => json(500, { error: MESSAGES.failed }));
} else {
  const secretKey = Deno.env.get("STRIPE_SECRET_KEY") ?? "";
  Deno.serve(createHandler({
    ...supabaseDeps({ supabaseUrl: Deno.env.get("SUPABASE_URL") ?? "", serviceKey }),
    webhookSecret: Deno.env.get("STRIPE_WEBHOOK_SECRET") ?? "",
    stripe: secretKey ? stripeSubscriptions(secretKey) : null,
  }));
}

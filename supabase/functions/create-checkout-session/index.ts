// Edge Function `create-checkout-session` : l'aidant principal ouvre le paiement
// de l'abonnement de la personne aidée sur Stripe Checkout (#258). Toute la
// logique vit dans `_shared/billing.ts`.
import { handlerFromEnv } from "../_shared/billing.ts";

/** Le handler de cette fonction, sur un environnement et un `fetch` donnés. */
export const handler = (env: (key: string) => string | undefined, doFetch?: typeof fetch) =>
  handlerFromEnv("checkout", env, doFetch);

if (import.meta.main) Deno.serve(handler((key) => Deno.env.get(key)));

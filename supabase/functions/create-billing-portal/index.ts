// Edge Function `create-billing-portal` : l'aidant principal ouvre le portail
// client Stripe pour gérer ou annuler l'abonnement (#258). Toute la logique vit
// dans `_shared/billing.ts`.
import { handlerFromEnv } from "../_shared/billing.ts";

/** Le handler de cette fonction, sur un environnement et un `fetch` donnés. */
export const handler = (env: (key: string) => string | undefined, doFetch?: typeof fetch) =>
  handlerFromEnv("portal", env, doFetch);

if (import.meta.main) Deno.serve(handler((key) => Deno.env.get(key)));

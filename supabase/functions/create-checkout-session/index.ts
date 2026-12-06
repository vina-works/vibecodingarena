// Edge Function `create-checkout-session` : l'aidant principal ouvre le paiement
// de l'abonnement de la personne aidée sur Stripe Checkout (#258). Toute la
// logique vit dans `_shared/billing.ts`.
import { handlerFromEnv } from "../_shared/billing.ts";

Deno.serve(handlerFromEnv("checkout"));

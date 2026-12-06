// Edge Function `create-billing-portal` : l'aidant principal ouvre le portail
// client Stripe pour gérer ou annuler l'abonnement (#258). Toute la logique vit
// dans `_shared/billing.ts`.
import { handlerFromEnv } from "../_shared/billing.ts";

Deno.serve(handlerFromEnv("portal"));

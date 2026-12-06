// Point d'entrée de `generate-monthly-recap` : lit l'environnement serveur et
// branche `Deno.serve` sur la logique testée dans `handler.ts`.

import { CORS_HEADERS, createHandler, MESSAGES, supabaseDeps } from "./handler.ts";

const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
if (!serviceKey) {
  // Seule l'absence est signalée, jamais la valeur.
  console.error("generate-monthly-recap : SUPABASE_SERVICE_ROLE_KEY absente");
  Deno.serve(() =>
    new Response(JSON.stringify({ message: MESSAGES.failed }), {
      status: 500,
      headers: { ...CORS_HEADERS, "content-type": "application/json; charset=utf-8" },
    })
  );
} else {
  Deno.serve(createHandler(supabaseDeps({
    supabaseUrl: Deno.env.get("SUPABASE_URL") ?? "",
    anonKey: Deno.env.get("SUPABASE_ANON_KEY") ?? "",
    serviceKey,
    cronSecret: Deno.env.get("MONTHLY_RECAP_CRON_SECRET")?.trim() || undefined,
  })));
}

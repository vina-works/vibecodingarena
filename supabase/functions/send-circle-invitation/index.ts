// Point d'entrée de `send-circle-invitation` : lit l'environnement et branche
// nodemailer sur la logique de `handler.ts`, testée sans réseau ni SMTP.

// @deno-types="npm:@types/nodemailer@6.4.17"
import nodemailer from "npm:nodemailer@6.10.1";
import {
  createHandler,
  DEFAULT_SITE_URL,
  json,
  MESSAGES,
  smtpConfig,
  smtpSender,
  supabaseDeps,
} from "./handler.ts";

const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const smtp = smtpConfig((k) => Deno.env.get(k));
if (!serviceKey) {
  // Seule l'absence est signalée, jamais la valeur.
  console.error("send-circle-invitation : SUPABASE_SERVICE_ROLE_KEY absente");
  Deno.serve(() => json(500, { message: MESSAGES.sendFailed }));
} else {
  Deno.serve(createHandler({
    ...supabaseDeps({
      supabaseUrl: Deno.env.get("SUPABASE_URL") ?? "",
      anonKey: Deno.env.get("SUPABASE_ANON_KEY") ?? "",
      serviceKey,
    }),
    // null si une variable SMTP manque : chaque appel répond alors 503.
    sendMail: smtp ? smtpSender(smtp, (options) => nodemailer.createTransport(options)) : null,
    siteUrl: Deno.env.get("SITE_URL") || DEFAULT_SITE_URL,
  }));
}

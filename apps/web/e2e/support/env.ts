// Cible de la suite : la pile Supabase locale uniquement (voir README.md).
// La clé publishable par défaut de la pile locale n'a aucune valeur hors de ta machine.
export const SUPABASE_URL = process.env.E2E_SUPABASE_URL ?? 'http://127.0.0.1:54421';
export const PUBLISHABLE_KEY =
  process.env.E2E_SUPABASE_PUBLISHABLE_KEY ?? 'sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH';
export const MAILPIT_URL = process.env.E2E_MAILPIT_URL ?? 'http://127.0.0.1:54424';
export const APP_PORT = Number(process.env.E2E_PORT ?? 3210);
export const APP_URL = `http://127.0.0.1:${APP_PORT}`;
export const SEED_FILE = new URL('../.seed.json', import.meta.url);

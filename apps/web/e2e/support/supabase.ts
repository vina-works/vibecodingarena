// Appels directs à l'API Supabase, comme le font les apps : clé publishable et
// jeton de l'utilisateur. Jamais la clé secrète : la RLS s'applique à tout.
import { PUBLISHABLE_KEY, SUPABASE_URL } from './env';

export type Session = { userId: string; token: string; email: string };

async function call(path: string, init: RequestInit & { token?: string } = {}) {
  const headers: Record<string, string> = {
    apikey: PUBLISHABLE_KEY,
    'content-type': 'application/json',
    ...(init.headers as Record<string, string>),
  };
  if (init.token) headers.authorization = `Bearer ${init.token}`;
  const res = await fetch(`${SUPABASE_URL}${path}`, { ...init, headers });
  const text = await res.text();
  const body = text ? JSON.parse(text) : null;
  return { status: res.status, body };
}

export async function signUp(email: string, password: string, displayName: string): Promise<Session> {
  const res = await call('/auth/v1/signup', {
    method: 'POST',
    body: JSON.stringify({ email, password, data: { display_name: displayName } }),
  });
  if (res.status >= 300 || !res.body?.access_token) {
    throw new Error(`Inscription impossible pour ${email} : ${res.status} ${JSON.stringify(res.body)}`);
  }
  return { userId: res.body.user.id, token: res.body.access_token, email };
}

export async function signIn(email: string, password: string): Promise<Session> {
  const res = await call('/auth/v1/token?grant_type=password', {
    method: 'POST',
    body: JSON.stringify({ email, password }),
  });
  if (res.status >= 300) throw new Error(`Connexion impossible pour ${email} : ${res.status}`);
  return { userId: res.body.user.id, token: res.body.access_token, email };
}

/** Requête REST (PostgREST). Rend le statut et le corps, sans lever d'erreur. */
export function rest(s: Session, method: string, path: string, body?: unknown, prefer = 'return=representation') {
  return call(`/rest/v1/${path}`, {
    method,
    token: s.token,
    headers: { prefer },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
}

export function rpc(s: Session, fn: string, args: Record<string, unknown>) {
  return call(`/rest/v1/rpc/${fn}`, { method: 'POST', token: s.token, body: JSON.stringify(args) });
}

/** Comme rest(), mais lève une erreur si la base refuse : pour préparer les données. */
export async function must(promise: Promise<{ status: number; body: any }>, what: string) {
  const res = await promise;
  if (res.status >= 300) throw new Error(`${what} : ${res.status} ${JSON.stringify(res.body)}`);
  return res.body;
}

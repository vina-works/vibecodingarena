// Boîte de test de la pile locale : on y lit l'e-mail de récupération.
import { APP_URL, MAILPIT_URL } from './env';

type Message = { ID: string; Subject: string };

export async function waitForMail(to: string, timeoutMs = 15_000): Promise<{ subject: string; text: string; html: string }> {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const res = await fetch(`${MAILPIT_URL}/api/v1/search?query=${encodeURIComponent(`to:"${to}"`)}`);
    const { messages } = (await res.json()) as { messages: Message[] };
    if (messages?.length) {
      const msg = await (await fetch(`${MAILPIT_URL}/api/v1/message/${messages[0].ID}`)).json();
      return { subject: msg.Subject, text: msg.Text, html: msg.HTML };
    }
    await new Promise((r) => setTimeout(r, 500));
  }
  throw new Error(`Aucun e-mail reçu pour ${to}`);
}

/**
 * Suit le lien de l'e-mail jusqu'à l'app. La pile locale n'autorise que le port
 * 3000 comme adresse de retour : on remplace l'origine par celle de la suite, en
 * gardant le code PKCE.
 */
export async function resolveRecoveryLink(html: string): Promise<string> {
  const href = html.match(/href="([^"]+)"/)?.[1]?.replace(/&amp;/g, '&');
  if (!href) throw new Error("Pas de lien dans l'e-mail");
  const res = await fetch(href, { redirect: 'manual' });
  const location = res.headers.get('location');
  if (!location) throw new Error(`Le lien n'a pas redirigé (${res.status})`);
  const target = new URL(location);
  return `${APP_URL}${target.pathname}${target.search}${target.hash}`;
}

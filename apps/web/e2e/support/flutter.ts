// Pilotage d'une app Flutter web. Flutter dessine dans un canvas : on active son
// arbre d'accessibilité, qui pose de vrais éléments (input, role=button) dans le DOM.
import { expect, type Locator, type Page } from '@playwright/test';
import { readFileSync, mkdirSync } from 'node:fs';
import { APP_URL, SEED_FILE } from './env';
import type { Seed } from './seed';

export const seedData = (): Seed => JSON.parse(readFileSync(SEED_FILE, 'utf8'));

export async function openApp(page: Page, path = '/') {
  await page.goto(`${APP_URL}${path}`);
  await enableSemantics(page);
}

export async function enableSemantics(page: Page) {
  const placeholder = page.locator('flt-semantics-placeholder');
  await placeholder.waitFor({ state: 'attached', timeout: 30_000 });
  await placeholder.evaluate((el: HTMLElement) => el.click());
  await page.locator('flt-semantics').first().waitFor({ state: 'attached' });
}

export const escape = (v: string) => v.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/** Champ par son libellé. Flutter ajoute le texte d'aide (hintText) au nom accessible. */
export const field = (page: Page, label: string) =>
  page
    .getByRole('textbox', { name: label, exact: true })
    .or(page.getByRole('textbox', { name: `${label} ` }));

/**
 * Valeur d'un champ. Flutter ne recopie la valeur dans l'input accessible qu'une
 * fois le champ actif : on le focalise avant de lire.
 */
export async function expectValue(locator: Locator, value: string) {
  await locator.click();
  await expect(locator).toHaveValue(value);
}
export const button = (page: Page, name: string | RegExp) =>
  page.getByRole('button', { name, exact: typeof name === 'string' });
/**
 * Texte visible. Flutter fusionne souvent les textes d'une carte dans l'aria-label
 * de son conteneur : on cherche donc dans le texte et dans les libellés.
 */
export const text = (page: Page, value: string) =>
  page
    .getByText(value)
    .or(page.locator(`[aria-label*="${value.replace(/["\\]/g, '\\$&')}"]`))
    .first();

/**
 * Active un champ. Flutter crée son input d'édition une image après le clic : des
 * touches envoyées avant seraient perdues.
 */
export async function focus(locator: Locator) {
  await locator.click();
  const page = locator.page();
  await page.waitForFunction(() => document.activeElement?.closest('flt-text-editing-host, flt-semantics') != null);
  await page.waitForTimeout(150);
}

/**
 * Saisie au clavier. Une fois le champ actif, Flutter route les touches vers son
 * propre input d'édition : on passe donc par le clavier de la page, pas par l'élément.
 */
export async function type(locator: Locator, value: string) {
  await focus(locator);
  const page = locator.page();
  await page.keyboard.press('ControlOrMeta+A');
  await page.keyboard.press('Backspace');
  if (value) await page.keyboard.type(value);
}

export async function login(page: Page, email: string, password: string) {
  await openApp(page);
  await type(field(page, 'E-mail'), email);
  await type(field(page, 'Mot de passe'), password);
  await button(page, 'Se connecter').click();
  await expect(button(page, 'Se déconnecter')).toBeVisible({ timeout: 15_000 });
}

/** Capture rangée dans screenshots/, reprise dans la page Notion de la recette. */
export async function shot(page: Page, name: string) {
  mkdirSync('screenshots', { recursive: true });
  await page.waitForTimeout(400); // fin des animations Material
  await page.screenshot({ path: `screenshots/${name}.png` });
}

/** Compte neuf, sans structure, créé par l'API pour un scénario. */
export async function freshAccount(who: string) {
  const { signUp } = await import('./supabase');
  const s = seedData();
  const suffix = `${s.run}-${Math.random().toString(36).slice(2, 7)}`;
  const name = `${who} ${suffix}`;
  const session = await signUp(`recette-web-${who.toLowerCase()}-${suffix}@example.test`, s.password, name);
  return { email: session.email, password: s.password, name, session };
}

const TIME_BUTTON_PATTERNS: Record<'Début' | 'Fin', RegExp> = {
  'Début': /^Début : /,
  'Fin': /^Fin : /,
};

/**
 * Choisit une heure dans le sélecteur Material, en mode saisie au clavier
 * (le cadran se pilote mal). Le sélecteur est en anglais et au format 12 h.
 */
export async function pickTime(page: Page, which: 'Début' | 'Fin', hour12: number, minute: number, period: 'AM' | 'PM') {
  await page.getByRole('button', { name: TIME_BUTTON_PATTERNS[which] }).click();
  await page.getByRole('button', { name: 'Switch to text input mode' }).click();
  await type(page.getByRole('textbox', { name: 'Hour' }), String(hour12));
  await type(page.getByRole('textbox', { name: 'Minute' }), String(minute).padStart(2, '0'));
  await page.getByRole('radio', { name: period }).click();
  await page.getByRole('button', { name: 'OK', exact: true }).click();
}

/**
 * Aucun bouton ne sort de l'écran. Flutter dessine dans un canvas à la taille de
 * la fenêtre : la page ne défile jamais en largeur, et les bandes de débordement
 * n'existent qu'en debug. On vérifie donc la position de chaque bouton accessible.
 */
export async function expectButtonsInsideViewport(page: Page) {
  const width = page.viewportSize()!.width;
  const outside: string[] = [];
  for (const el of await page.getByRole('button').all()) {
    const box = await el.boundingBox();
    if (!box || box.width === 0) continue;
    if (box.x < -1 || box.x + box.width > width + 1) {
      outside.push(`${(await el.getAttribute('aria-label')) ?? (await el.textContent())} (${Math.round(box.x)} -> ${Math.round(box.x + box.width)})`);
    }
  }
  expect(outside, `boutons hors de l'écran à ${width} px`).toEqual([]);
}

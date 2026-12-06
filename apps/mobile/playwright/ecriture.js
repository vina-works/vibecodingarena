// Parcours avec écriture réelle : inscription, cercle, invitation, compte Aîné.
// Phase 1 : node ecriture.js <config> inscription. Phase 2 : node ecriture.js <config> suite <lien de confirmation>.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const cfg = JSON.parse(fs.readFileSync(process.argv[2] || path.join(__dirname, '../../../config/e2e.json'), 'utf8'));
const APP = process.env.APP_URL || 'http://127.0.0.1:3000/';
const OUT = path.join(__dirname, 'shots-ecriture');
const PHASE = process.argv[3];
if (PHASE === 'inscription') fs.rmSync(OUT, { recursive: true, force: true });
fs.mkdirSync(OUT, { recursive: true });
const P = cfg.E2E_CARE_RECIPIENT;
const V = cfg.E2E_EMPTY_CARE_RECIPIENT;
const prefix = 'e2e-' + new Date().toISOString().replace(/\D/g, '').slice(0, 14) + '-';

const esc = (t) => t.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
class Skip extends Error {}
const results = [];
let n = fs.readdirSync(OUT).filter((f) => f.endsWith('.png')).length;
let page;

async function shot(name) {
  n += 1;
  const file = `${String(n).padStart(2, '0')}-${name}.png`;
  await page.screenshot({ path: path.join(OUT, file) });
  return file;
}

async function step(name, fn) {
  let status = 'OK', note = '';
  try {
    note = (await fn()) || '';
  } catch (e) {
    status = e instanceof Skip ? 'NV' : 'KO';
    note = String(e.message || e).split('\n')[0].slice(0, 300);
    if (status === 'KO') {
      const aria = await page.locator('body').ariaSnapshot().catch(() => '');
      fs.writeFileSync(path.join(OUT, `${String(n + 1).padStart(2, '0')}-${name}.aria.txt`), aria);
    }
  }
  await page.waitForTimeout(400);
  const file = await shot(name);
  results.push({ name, status, note, file });
  console.log(`${status}  ${name}${note ? '  : ' + note : ''}`);
}

const role = (r, name, opts = {}) =>
  page.getByRole(r, { name: r === 'textbox' ? new RegExp('(^| )' + esc(name) + '( [A-ZÉ]|$)') : name, ...opts });
const text = (t, exact = false) => page.getByText(t, { exact });
async function see(t, timeout = 15000) {
  const end = Date.now() + timeout;
  while (Date.now() < end) {
    if ((await page.locator('body').ariaSnapshot()).includes(t)) return;
    await page.waitForTimeout(400);
  }
  throw new Error(`« ${t} » n'apparaît pas à l'écran`);
}
async function clickNamed(t) {
  const b = page.getByRole('button', { name: new RegExp(esc(t)) });
  if (await b.count()) return b.first().click({ force: true });
  return text(t).first().click({ force: true });
}
async function fill(label, value) {
  for (let i = 0; i < 4; i++) {
    const box = role('textbox', label).first();
    await box.click({ force: true });
    await page.waitForTimeout(250);
    await role('textbox', label).first().fill(value);
    await page.waitForTimeout(150);
    if ((await role('textbox', label).first().inputValue().catch(() => null)) === value) return;
  }
  throw new Error(`le champ « ${label} » ne prend pas la saisie`);
}
async function back() { await role('button', 'Back').first().click({ timeout: 5000, force: true }); await page.waitForTimeout(800); }
// Flutter dessine tout sur un canvas : un bouton caché sous la barre d'onglets reçoit le clic de la barre.
// On fait défiler jusqu'à ce que le bouton soit dégagé, puis on clique à son centre.
async function tap(name, r = 'button') {
  const loc = role(r, name).first();
  await loc.waitFor({ state: 'attached' });
  for (let i = 0; i < 8; i++) {
    const b = await loc.boundingBox();
    if (b && b.y > 60 && b.y + b.height < 720) {
      await page.mouse.click(b.x + b.width / 2, b.y + b.height / 2);
      return;
    }
    await page.mouse.move(187, 400);
    await page.mouse.wheel(0, b && b.y <= 60 ? -300 : 300);
    await page.waitForTimeout(350);
  }
  await loc.click({ force: true });
}
async function nav(label) { await page.getByRole('tab', { name: label }).first().click({ force: true }); await page.waitForTimeout(800); }

async function api(email, password) {
  const h = { apikey: cfg.SUPABASE_PUBLISHABLE_KEY, 'Content-Type': 'application/json' };
  const res = await fetch(`${cfg.SUPABASE_URL}/auth/v1/token?grant_type=password`, {
    method: 'POST', headers: h, body: JSON.stringify({ email, password }),
  });
  const t = await res.json();
  const auth = { ...h, Authorization: `Bearer ${t.access_token}` };
  return (q, init = {}) => fetch(`${cfg.SUPABASE_URL}/rest/v1/${q}`, { ...init, headers: { ...auth, ...(init.headers || {}) } });
}

// Remet P et V dans leur état de référence et supprime les tâches e2e, sous RLS avec le compte A.
async function resetData() {
  const rest = await api(cfg.E2E_PRINCIPAL_EMAIL, cfg.E2E_PRINCIPAL_PASSWORD);
  const names = encodeURIComponent(`("${P}","${V}")`);
  const crs = await (await rest(`care_recipients?select=id,full_name&full_name=in.${names}`)).json();
  const out = [];
  for (const cr of crs) {
    const del = await rest(`tasks?care_recipient_id=eq.${cr.id}&title=like.e2e-*`, {
      method: 'DELETE', headers: { Prefer: 'return=representation' },
    });
    const gone = del.ok ? (await del.json()).length : `HTTP ${del.status}`;
    const body = cr.full_name === P ? { city: 'Lille', interests: ['musique', 'jardinage'] } : { city: null, interests: [] };
    const up = await rest(`care_recipients?id=eq.${cr.id}`, { method: 'PATCH', body: JSON.stringify(body) });
    out.push(`${cr.full_name} : ${gone} tâche(s) e2e supprimée(s), état remis (HTTP ${up.status})`);
  }
  return out;
}

async function cleanText() {
  const snap = await page.locator('body').ariaSnapshot();
  const bad = snap.match(/[—·•]|\p{Extended_Pictographic}/gu);
  if (bad) throw new Error('Caractère interdit à l\'écran : ' + [...new Set(bad)].join(' '));
}

async function open() {
  await page.goto(APP);
  await page.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 30000 });
  await page.waitForTimeout(1500);
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click({ force: true }));
  await page.waitForTimeout(800);
}

async function login(email, password) {
  await fill('E-mail', email);
  await fill('Mot de passe', password);
  await tap('Se connecter');
  await see('Mes proches', 20000);
}

async function chooseCareRecipient(name) {
  await nav('Cercle');
  await page.mouse.move(187, 400);
  for (let i = 0; i < 4; i++) { await page.mouse.wheel(0, -1500); await page.waitForTimeout(250); }
  await page.getByRole('button', { name: new RegExp('^' + esc(name) + '( |$)') }).first().click({ force: true });
  await page.waitForTimeout(1500);
}
const STATE = path.join(__dirname, 'ecriture-etat.json');
const stamp = prefix.slice(4, -1);
// Les comptes créés sont des alias de la boîte du compte A (adressage « + ») : les e-mails y arrivent.
const at = (tag) => {
  const [local, domain] = cfg.E2E_PRINCIPAL_EMAIL.split('@');
  return `${local.split('+')[0]}+vca-${tag}-${stamp}@${domain}`;
};

(async () => {
  const browser = await chromium.launch({ channel: 'chrome' });
  const ctx = await browser.newContext({ viewport: { width: 375, height: 812 }, locale: 'fr-FR', permissions: ['clipboard-read', 'clipboard-write'] });
  page = await ctx.newPage();
  page.setDefaultTimeout(10000);
  const consoleErrors = [];
  page.on('pageerror', (e) => consoleErrors.push(e.message));
  let st = fs.existsSync(STATE) && PHASE !== 'inscription' ? JSON.parse(fs.readFileSync(STATE, 'utf8')) : {};

  if (PHASE === 'inscription') {
    st = { email: at('nouveau'), password: 'Vca-' + Math.random().toString(36).slice(2, 12) + 'Aa9', name: `e2e ${stamp}`,
      careRecipient: `e2e-${stamp} Proche`, elderEmail: at('aine'), elderPassword: 'Aine-' + Math.random().toString(36).slice(2, 12) };
    fs.writeFileSync(STATE, JSON.stringify(st, null, 2));
    await open();
    await step('inscription-reelle', async () => {
      await tap("Pas encore de compte ? S'inscrire"); await see('Créer un compte');
      await fill('Pseudo', st.name); await fill('E-mail', st.email); await fill('Mot de passe', st.password);
      await tap("S'inscrire");
      await see('Compte créé. Confirme ton adresse e-mail pour te connecter.');
    });
    await step('connexion-avant-confirmation', async () => {
      await open();
      await fill('E-mail', st.email); await fill('Mot de passe', st.password); await tap('Se connecter');
      await see('Confirme ton adresse e-mail avant de te connecter.');
    });
    await step('mot-de-passe-oublie-envoi', async () => {
      await open();
      await tap('Mot de passe oublié ?'); await see('Envoyer le lien');
      await fill('E-mail', cfg.E2E_MEMBER_EMAIL); await tap('Envoyer le lien');
      await see('Si un compte existe avec cette adresse');
      return 'vérifie aussi que l\'e-mail arrive dans la boîte de B';
    });
  }

  if (PHASE === 'suite') {
    await step('confirmation-adresse', async () => {
      await page.goto(process.argv[4]);
      await page.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 30000 });
      await page.waitForTimeout(2500);
      await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
      await page.waitForTimeout(1500);
      const snap = await page.locator('body').ariaSnapshot();
      if (!snap.includes('Mes proches')) { await open(); await login(st.email, st.password); }
      await see('Mes proches'); await cleanText();
    });
    await step('creer-cercle-reel', async () => {
      await fill('Nom de ton proche', st.careRecipient);
      await fill('Ville de ton proche (facultatif)', 'Lille');
      await tap('Créer le cercle');
      await see(`Le cercle de ${st.careRecipient} est créé.`, 8000);
    });
    await step('cercle-cree-principal', async () => {
      await chooseCareRecipient(st.careRecipient);
      await see(st.name); await see('Principal'); await see('Inviter un membre');
    });
    await step('inviter-membre', async () => {
      await tap('Inviter un membre');
      await see(`Inviter dans le cercle de ${st.careRecipient}`);
      await fill('Adresse e-mail de la personne à inviter', cfg.E2E_MEMBER_EMAIL);
      await tap('Créer le lien');
      await see('Ce lien sert une seule fois');
      await tap('Copier le lien'); await see('Lien copié.', 4000);
      st.invite = await page.evaluate(() => navigator.clipboard.readText());
      fs.writeFileSync(STATE, JSON.stringify(st, null, 2));
      if (!/^https?:\/\//.test(st.invite)) throw new Error('lien copié illisible : ' + st.invite);
      return 'lien : ' + st.invite.replace(/[?#].*/, '?...');
    });
    await step('invite-en-attente', async () => {
      await back(); await chooseCareRecipient(st.careRecipient);
      await see('Invité'); await see("Annuler l'invitation");
    });
    await step('compte-aine-reel', async () => {
      await tap('Créer son compte Aîné');
      await see(`Compte Aîné de ${st.careRecipient}`);
      await fill('Adresse e-mail de ton proche', st.elderEmail);
      await fill('Mot de passe à lui transmettre', st.elderPassword);
      await tap('Créer le compte');
      await see(`Le compte Aîné de ${st.careRecipient} est créé.`, 15000);
      await tap('Fermer');
    });
    await step('aine-se-connecte', async () => {
      const r = await fetch(`${cfg.SUPABASE_URL}/auth/v1/token?grant_type=password`, { method: 'POST',
        headers: { apikey: cfg.SUPABASE_PUBLISHABLE_KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: st.elderEmail, password: st.elderPassword }) });
      if (r.status !== 200) throw new Error('le compte Aîné ne se connecte pas : HTTP ' + r.status);
      return 'session Aîné ouverte par l\'API';
    });
    await step('sos-numero', async () => {
      await chooseCareRecipient(st.careRecipient);
      await fill('Mon téléphone', '06 00 00 00 00');
      await tap('Enregistrer mon numéro'); await see('Ton numéro est enregistré.');
    });
    await step('carnets-du-mois', async () => {
      await tap('Carnets du mois'); await page.waitForTimeout(2500); await cleanText();
      const snap = await page.locator('body').ariaSnapshot();
      if (/n'ont pas pu|erreur/i.test(snap)) throw new Error('erreur : ' + snap.replace(/\s+/g, ' ').slice(0, 200));
      await back().catch(() => {});
    });
    await step('deconnexion-nouveau', async () => { await open(); await tap('Se déconnecter'); await see('Connexion'); });
    await step('membre-ouvre-invitation', async () => {
      await open(); await login(cfg.E2E_MEMBER_EMAIL, cfg.E2E_MEMBER_PASSWORD);
      await page.goto(st.invite);
      await page.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 30000 });
      await page.waitForTimeout(2500);
      await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
      await see(`t'invite à rejoindre le cercle de ${st.careRecipient}`, 20000);
    });
    await step('membre-rejoint', async () => {
      await tap('Rejoindre le cercle');
      await see(`Tu fais maintenant partie du cercle de ${st.careRecipient}`);
    });
    await step('lien-deja-servi', async () => {
      await page.goto(st.invite);
      await page.waitForTimeout(3000);
      await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
      await page.waitForTimeout(1500);
      const snap = await page.locator('body').ariaSnapshot();
      if (!/déjà partie de ce cercle|déjà servi/.test(snap)) throw new Error('le lien réutilisé ne dit ni « déjà partie » ni « déjà servi »');
    });
    await step('membre-voit-le-proche', async () => {
      await open(); await chooseCareRecipient(st.careRecipient);
      await see(cfg.E2E_MEMBER_NAME); await see('Membre');
      await tap('Se déconnecter'); await see('Connexion');
    });
  }

  await browser.close();
  const prev = fs.existsSync(path.join(__dirname, 'results-ecriture.json')) && PHASE !== 'inscription'
    ? JSON.parse(fs.readFileSync(path.join(__dirname, 'results-ecriture.json'), 'utf8')).results : [];
  fs.writeFileSync(path.join(__dirname, 'results-ecriture.json'), JSON.stringify({ prefix, results: [...prev, ...results], consoleErrors }, null, 2));
  console.log(`\n${results.filter((r) => r.status === 'OK').length}/${results.length} OK, erreurs JS : ${consoleErrors.length}`);
})();

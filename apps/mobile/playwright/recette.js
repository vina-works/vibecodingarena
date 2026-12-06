// Recette de bout en bout de l'app mobile (build web) contre le Supabase de config/e2e.json.
// Mode d'emploi : README.md de ce dossier.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const cfg = JSON.parse(fs.readFileSync(process.argv[2] || path.join(__dirname, '../../../config/e2e.json'), 'utf8'));
const DEFAULT_ALLOWED_HOSTS = ['127.0.0.1', 'localhost', '::1', '[::1]'];
const ALLOWED_HOSTS = new Set([
  ...DEFAULT_ALLOWED_HOSTS,
  ...(process.env.E2E_ALLOWED_HOSTS || '')
    .split(',')
    .map((h) => h.trim().toLowerCase())
    .filter(Boolean),
]);

function parseAllowedUrl(rawUrl) {
  let parsed;
  try {
    parsed = new URL(String(rawUrl));
  } catch {
    throw new Error(`URL de l'application invalide : ${rawUrl}`);
  }
  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
    throw new Error(`Protocole d'URL non autorisé : ${parsed.protocol}`);
  }
  const host = parsed.hostname.toLowerCase();
  if (!ALLOWED_HOSTS.has(host)) {
    throw new Error(`Hôte d'URL non autorisé : ${host}`);
  }
  return parsed.href;
}

async function safeGoto(targetPage, rawUrl) {
  const safeUrl = parseAllowedUrl(rawUrl);
  return targetPage.goto(safeUrl);
}

const APP = process.env.APP_URL || 'http://127.0.0.1:3000/';
const OUT = path.resolve(__dirname, 'shots');
fs.rmSync(OUT, { recursive: true, force: true });
fs.mkdirSync(OUT);

function safeOutPath(file) {
  const name = path.basename(String(file));
  if (!name || name !== file || name.includes('..')) {
    throw new Error(`Nom de fichier de sortie invalide : ${file}`);
  }
  const resolved = path.resolve(OUT, name);
  if (!resolved.startsWith(OUT + path.sep)) {
    throw new Error(`Chemin de sortie hors dossier : ${file}`);
  }
  return resolved;
}
const P = cfg.E2E_CARE_RECIPIENT;
const V = cfg.E2E_EMPTY_CARE_RECIPIENT;
const prefix = 'e2e-' + new Date().toISOString().replace(/\D/g, '').slice(0, 14) + '-';

class Skip extends Error {}
const results = [];
let n = 0;
let page;

async function shot(name) {
  n += 1;
  const file = `${String(n).padStart(2, '0')}-${name}.png`;
  await page.screenshot({ path: safeOutPath(file) });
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
      fs.writeFileSync(safeOutPath(`${String(n + 1).padStart(2, '0')}-${name}.aria.txt`), aria);
    }
  }
  await page.waitForTimeout(400);
  const file = await shot(name);
  results.push({ name, status, note, file });
  console.log(`${status}  ${name}${note ? '  : ' + note : ''}`);
}

const role = (r, name, opts = {}) => page.getByRole(r, { name, ...opts });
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
  const b = page.getByRole('button', { name: t });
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
  await safeGoto(page, APP);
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
  const buttons = await page.getByRole('button', { name }).all();
  for (const btn of buttons) {
    const raw = (await btn.getAttribute('aria-label')) ?? (await btn.textContent()) ?? '';
    const label = raw.replace(/\s+/g, ' ').trim();
    if (label === name || label.startsWith(`${name} `)) {
      await btn.click({ force: true });
      await page.waitForTimeout(1500);
      return;
    }
  }
  await page.getByRole('button', { name }).first().click({ force: true });
  await page.waitForTimeout(1500);
}

(async () => {
  const browser = await chromium.launch({ channel: 'chrome' });
  const ctx = await browser.newContext({ viewport: { width: 375, height: 812 }, locale: 'fr-FR' });
  page = await ctx.newPage();
  page.setDefaultTimeout(10000);
  const consoleErrors = [];
  page.on('pageerror', (e) => consoleErrors.push(e.message));
  const before = await resetData();
  console.log('remise en état avant :', before.join(' | '));
  await open();

  // ---------- Connexion ----------
  await step('connexion-ecran', async () => { await see('Connexion'); await cleanText(); });
  await step('connexion-email-invalide', async () => {
    await fill('E-mail', 'pas-une-adresse'); await fill('Mot de passe', 'x'); await tap('Se connecter');
    await see('Adresse e-mail invalide.');
  });
  await step('connexion-mauvais-mot-de-passe', async () => {
    await fill('E-mail', cfg.E2E_PRINCIPAL_EMAIL); await fill('Mot de passe', 'mauvais-mot-de-passe'); await tap('Se connecter');
    await see('E-mail ou mot de passe incorrect.');
    const kept = await role('textbox', 'E-mail').first().inputValue().catch(() => '');
    const pw = await role('textbox', 'Mot de passe').first().inputValue().catch(() => '');
    const notes = [];
    if (kept !== cfg.E2E_PRINCIPAL_EMAIL) notes.push('e-mail non conservé');
    if (pw) notes.push('mot de passe gardé après l\'erreur (la grille veut qu\'il soit vidé)');
    if (notes.length) throw new Error(notes.join(', '));
  });
  await step('mot-de-passe-oublie-validation', async () => {
    await tap('Mot de passe oublié ?'); await see('Envoyer le lien');
    await fill('E-mail', 'pas-une-adresse'); await tap('Envoyer le lien');
    await see('Adresse e-mail invalide.');
    await tap('Retour à la connexion');
    await open();
  });
  await step('inscription-validation', async () => {
    await tap("Pas encore de compte ? S'inscrire"); await see('Créer un compte');
    // Après le changement de mode, l'arbre d'accessibilité est décalé : on vise les champs à l'écran.
    const typeAt = async (y, v) => { await page.mouse.click(187, y); await page.waitForTimeout(200); await page.keyboard.type(v, { delay: 10 }); };
    await typeAt(390, 'pas-une-adresse'); await typeAt(445, 'court');
    await tap("S'inscrire"); await see('Adresse e-mail invalide.');
  });
  await step('connexion-reussie', async () => {
    await open();
    await login(cfg.E2E_PRINCIPAL_EMAIL, cfg.E2E_PRINCIPAL_PASSWORD);
    await see(P); await see(V); await cleanText();
  });

  // ---------- Cercle ----------
  await step('creer-cercle-validation', async () => {
    // Sans proche choisi, le formulaire est en haut de l'écran. Envoyer un nom vide ne crée rien.
    await tap('Créer le cercle');
    await see('Écris le nom de ton proche.');
  });
  await step('onglets-sans-proche', async () => {
    await nav('Planning'); await see('Crée ou choisis d\'abord un proche');
  });
  await step('cercle-proche-choisi', async () => {
    await chooseCareRecipient(P);
    await see(`Le cercle de ${P}`, 15000);
    await see(cfg.E2E_PRINCIPAL_NAME); await see('Principal');
    await see(cfg.E2E_MEMBER_NAME); await see('Membre');
    await cleanText();
  });
  await step('cercle-ville-trop-courte', async () => {
    await fill('Ville de ton proche', 'L'); await tap('Enregistrer la ville');
    await see('La ville de ton proche fait entre 2 et 100 caractères.');
  });
  await step('cercle-ville-enregistree', async () => {
    await fill('Ville de ton proche', 'Lille'); await tap('Enregistrer la ville');
    await see('Ville enregistrée.');
  });
  await step('cercle-centre-interet-ajoute', async () => {
    await fill('Centre d\'intérêt à ajouter', prefix + 'jeux'); await tap('Ajouter');
    await see(prefix + 'jeux');
    await tap('Enregistrer les centres d\'intérêt'); await see('Centres d\'intérêt enregistrés.');
  });
  await step('cercle-centre-interet-retire', async () => {
    const box = await role('button', `Retirer ${prefix}jeux`).first().boundingBox();
    await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
    await page.waitForTimeout(600);
    if ((await page.locator('body').ariaSnapshot()).includes(`Retirer ${prefix}jeux`)) {
      throw new Error("la croix de l'étiquette ne retire pas le centre d'intérêt");
    }
    await tap('Enregistrer les centres d\'intérêt'); await see('Centres d\'intérêt enregistrés.');
  });
  await step('compte-aine-validation', async () => {
    await tap('Créer son compte Aîné');
    await see(`Compte Aîné de ${P}`);
    await fill('Mot de passe à lui transmettre', 'court'); await tap('Créer le compte');
    await see('Écris l\'adresse e-mail de ton proche.');
    await back();
    await see('Enregistrer la ville', 10000);
  });
  // ---------- Planning ----------
  await step('planning-proche-vide', async () => {
    await chooseCareRecipient(V); await nav('Planning');
    await see('Aucune tâche n\'est prévue pour ce proche.');
  });
  await step('planning-ajout-validation', async () => {
    await chooseCareRecipient(P); await nav('Planning');
    await tap('Ajouter une tâche'); await see('Titre');
    await tap('Ajouter'); await see('Donne un titre à la tâche.');
  });
  await step('planning-montant-invalide', async () => {
    await fill('Titre', prefix + 'taxi');
    await role('button', 'Type').or(text('Type', true)).first().click({ force: true });
    await page.waitForTimeout(500); await role('menuitem', 'Dépense').or(role('option', 'Dépense')).or(text('Dépense', true)).last().click({ force: true });
    await fill('Montant en euros', 'douze'); await tap('Ajouter');
    await see('Écris le montant en chiffres');
  });
  await step('planning-depense-ajoutee', async () => {
    await fill('Montant en euros', '12,50'); await tap('Ajouter');
    await see('Tâche ajoutée.'); await see(prefix + 'taxi');
  });
  await step('planning-rdv-ajoute', async () => {
    await tap('Ajouter une tâche');
    await fill('Titre', prefix + 'dentiste');
    await role('button', 'Type').or(text('Type', true)).first().click({ force: true });
    await role('menuitem', 'Rendez-vous').or(text('Rendez-vous', true)).last().click({ force: true });
    await tap('Ajouter'); await see('Tâche ajoutée.'); await see(prefix + 'dentiste');
  });
  await step('tache-detail', async () => {
    await clickNamed(prefix + 'dentiste');
    await see('Détail de la tâche'); await cleanText();
  });
  await step('tache-je-m-en-occupe', async () => {
    await tap('Je m\'en occupe'); await see('C\'est noté, tu t\'en occupes.');
  });
  await step('tache-fait', async () => {
    await tap('Fait'); await see('Marquer la tâche faite');
    await fill('Note (facultative)', 'fait en recette');
    await tap('Enregistrer'); await see('Tâche marquée faite.');
  });
  await step('depense-faite-payeur-b', async () => {
    await back();
    await see(prefix + 'taxi', 10000);
    await clickNamed(prefix + 'taxi'); await see('Détail de la tâche');
    await tap('Fait'); await see('Qui a payé ?');
    await role('button', 'Qui a payé ?').or(page.getByRole('button', { name: /Toi/ })).or(text('Toi', true)).first().click({ force: true });
    await page.waitForTimeout(600);
    await page.getByRole('menuitem', { name: cfg.E2E_MEMBER_NAME }).or(page.getByRole('option', { name: cfg.E2E_MEMBER_NAME })).or(text(cfg.E2E_MEMBER_NAME, true)).last().click({ force: true });
    await page.waitForTimeout(400);
    await tap('Enregistrer'); await see('Tâche marquée faite.');
    await see(cfg.E2E_MEMBER_NAME);
  });
  await step('vue-depenses', async () => {
    await back();
    await role('button', 'Dépenses').or(text('Dépenses', true)).first().click({ force: true });
    await see(prefix + 'taxi'); await see('12,50');
  });
  await step('vue-equite', async () => {
    await role('button', 'Équité').or(text('Équité', true)).first().click({ force: true });
    await see('Compteur d\'équité'); await cleanText();
  });

  // ---------- Dictée ----------
  await step('dictee-indisponible', async () => {
    await role('button', 'Planning').or(text('Planning', true)).first().click({ force: true }).catch(() => {});
    await tap('Dicter'); await see('Ajout par dictée');
    await role('button', 'Dicter').last().click({ force: true });
    await see('La dictée n\'est pas encore disponible sur ce téléphone.');
    await back();
  });

  // ---------- Activités ----------
  let noActivity = false;
  await step('activites-a-venir', async () => {
    await nav('Activités'); await see('Chercher une activité', 20000); await page.waitForTimeout(3000); await cleanText();
    noActivity = (await page.locator('body').ariaSnapshot()).includes("Aucune activité n'est prévue pour le moment");
    if (noActivity) return 'aucune activité publiée sur le distant : état vide affiché';
  });
  await step('activites-recherche-vide', async () => {
    if (noActivity) throw new Skip('aucune activité sur le distant');
    await fill('Chercher une activité', 'zzzz-introuvable');
    await see('Aucune activité ne correspond à ta recherche.');
    await fill('Chercher une activité', '');
  });
  await step('activites-passees', async () => {
    if (noActivity) throw new Skip('aucune activité sur le distant');
    if (!cfg.E2E_PAST_ACTIVITY) throw new Skip('E2E_PAST_ACTIVITY manque dans config/e2e.json');
    await role('button', 'Passées').or(text('Passées', true)).first().click({ force: true });
    await see(cfg.E2E_PAST_ACTIVITY, 20000);
  });
  await step('activites-proche-sans-criteres', async () => {
    if (noActivity) throw new Skip('aucune activité sur le distant');
    await chooseCareRecipient(V); await nav('Activités');
    await see('Renseigne la ville ou les centres d\'intérêt', 20000);
  });

  // ---------- Journal ----------
  await step('journal-proche', async () => {
    if (!cfg.E2E_JOURNAL_CONTENT) throw new Skip('E2E_JOURNAL_CONTENT manque dans config/e2e.json');
    await chooseCareRecipient(P); await nav('Activités'); await nav('Journal');
    await see(cfg.E2E_JOURNAL_CONTENT, 20000); await cleanText();
  });

  // ---------- Déconnexion ----------
  await step('deconnexion', async () => {
    await tap('Se déconnecter'); await see('Connexion'); await open();
  });

  // ---------- Compte B, membre ----------
  await step('membre-connexion', async () => {
    await login(cfg.E2E_MEMBER_EMAIL, cfg.E2E_MEMBER_PASSWORD);
    await see(P);
    if (await text(V, true).count()) throw new Error(`le membre voit ${V}`);
  });
  await step('membre-cercle-sans-compte-aine', async () => {
    await chooseCareRecipient(P); await see(`Le cercle de ${P}`);
    if (await role('button', 'Créer son compte Aîné').count()) throw new Error('le membre voit « Créer son compte Aîné »');
  });
  await step('membre-planning-sans-equite', async () => {
    await nav('Planning'); await see(prefix + 'dentiste');
    if (await text('Équité', true).count()) throw new Error('le membre voit « Équité »');
  });
  await step('membre-deconnexion', async () => { await tap('Se déconnecter'); await see('Connexion'); });

  const after = await resetData();
  console.log('nettoyage après :', after.join(' | '));
  fs.writeFileSync(path.join(__dirname, 'results.json'), JSON.stringify({ prefix, results, consoleErrors, before, after }, null, 2));
  console.log(`\n${results.filter((r) => r.status === 'OK').length}/${results.length} OK, erreurs JS : ${consoleErrors.length}`);
  await browser.close();
})().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});

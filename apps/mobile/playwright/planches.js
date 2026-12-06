// Assemble les captures de recette.js en planches légendées, une par zone de l'app.
const { chromium } = require('playwright');
const fs = require('fs'); const path = require('path');
const r = require('./results.json').results;
const sections = [
  ['1-connexion', 'Connexion et inscription', 1, 7],
  ['2-cercle', 'Cercle', 8, 14],
  ['3-planning', 'Planning', 15, 19],
  ['4-taches', 'Tâches, dépenses et équité', 20, 25],
  ['5-dictee-activites-journal', 'Dictée, activités, journal, déconnexion', 26, 32],
  ['6-membre', 'Compte membre (B)', 33, 36],
];
const label = { OK: 'OK', KO: 'Défaut', NV: 'Non vérifiable' };
const color = { OK: '#1b7f3b', KO: '#b3261e', NV: '#7a6a00' };
const SHOTS_DIR = path.resolve(__dirname, 'shots');
function safeShotPath(file) {
  const name = path.basename(String(file));
  if (!name || name !== file || name.includes('..')) {
    throw new Error(`Chemin de capture invalide : ${file}`);
  }
  const resolved = path.resolve(SHOTS_DIR, name);
  if (!resolved.startsWith(SHOTS_DIR + path.sep)) {
    throw new Error(`Chemin de capture hors dossier : ${file}`);
  }
  return resolved;
}
(async () => {
  const b = await chromium.launch({ channel: 'chrome' });
  const p = await b.newPage({ viewport: { width: 1640, height: 900 }, deviceScaleFactor: 1 });
  fs.mkdirSync(path.join(__dirname, 'planches'), { recursive: true });
  for (const [file, title, a, z] of sections) {
    const items = r.slice(a - 1, z);
    const cells = items.map((x, i) => `<figure><img src="data:image/png;base64,${fs.readFileSync(safeShotPath(x.file)).toString('base64')}"><figcaption><b>${a + i}. ${x.name.replace(/-/g, ' ')}</b><br><span style="color:${color[x.status]}">${label[x.status]}</span>${x.note ? ' : ' + x.note.replace(/</g, '&lt;') : ''}</figcaption></figure>`).join('');
    await p.setContent(`<html><body style="margin:0;padding:20px;font-family:Segoe UI,Arial;background:#f4f2f7"><h2 style="margin:0 0 16px">${title}</h2><div style="display:grid;grid-template-columns:repeat(4,375px);gap:24px">${cells}</div><style>figure{margin:0}img{width:375px;border:1px solid #ccc;border-radius:8px;display:block}figcaption{font-size:14px;margin-top:6px;line-height:1.3}</style></body></html>`);
    await p.waitForTimeout(300);
    await p.screenshot({ path: path.join(__dirname, 'planches', `${file}.png`), fullPage: true });
    console.log(file);
  }
  await b.close();
})();

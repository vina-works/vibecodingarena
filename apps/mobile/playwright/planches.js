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
const PNG_SIGNATURE = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
function escapeHtml(value) {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}
function readPngBase64(file) {
  const buf = fs.readFileSync(safeShotPath(file));
  if (buf.length < PNG_SIGNATURE.length || !buf.subarray(0, PNG_SIGNATURE.length).equals(PNG_SIGNATURE)) {
    throw new Error(`Fichier de capture non PNG : ${file}`);
  }
  return buf.toString('base64');
}
(async () => {
  const b = await chromium.launch({ channel: 'chrome' });
  const p = await b.newPage({ viewport: { width: 1640, height: 900 }, deviceScaleFactor: 1 });
  await p.route('**/*', (route) => route.abort());
  fs.mkdirSync(path.join(__dirname, 'planches'), { recursive: true });
  for (const [file, title, a, z] of sections) {
    const items = r.slice(a - 1, z);
    const cells = items.map((x, i) => {
      const imgData = readPngBase64(x.file);
      const itemName = escapeHtml(String(x.name || '').replace(/-/g, ' '));
      const itemColor = escapeHtml(color[x.status] || '#000');
      const itemLabel = escapeHtml(label[x.status] || '');
      const itemNote = x.note ? ' : ' + escapeHtml(x.note) : '';
      return `<figure><img src="data:image/png;base64,${imgData}"><figcaption><b>${a + i}. ${itemName}</b><br><span style="color:${itemColor}">${itemLabel}</span>${itemNote}</figcaption></figure>`;
    }).join('');
    await p.setContent(`<html><body style="margin:0;padding:20px;font-family:Segoe UI,Arial;background:#f4f2f7"><h2 style="margin:0 0 16px">${escapeHtml(title)}</h2><div style="display:grid;grid-template-columns:repeat(4,375px);gap:24px">${cells}</div><style>figure{margin:0}img{width:375px;border:1px solid #ccc;border-radius:8px;display:block}figcaption{font-size:14px;margin-top:6px;line-height:1.3}</style></body></html>`);
    await p.waitForTimeout(300);
    await p.screenshot({ path: path.join(__dirname, 'planches', `${file}.png`), fullPage: true });
    console.log(file);
  }
  await b.close();
})().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});

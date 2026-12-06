import { expect, test, type Page } from '@playwright/test';
import { button, escape, field, focus, login, pickTime, seedData, shot, text, type } from '../support/flutter';
import { rest, signIn } from '../support/supabase';

// Les scénarios s'enchaînent sur la même structure : l'ordre compte.
test.describe.configure({ mode: 'serial' });

/** Carte d'une activité dans « Mes activités ». */
const card = (page: Page, title: string) => page.getByRole('progressbar', { name: new RegExp(escape(title)) });

const tinyPng =
  'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

test.describe('Activités de la structure', () => {
  test('tableau de bord et filtres', async ({ page }) => {
    const s = seedData();
    await login(page, s.association.email, s.association.password);
    await expect(text(page, 'À venir : 2')).toBeVisible();
    await expect(text(page, 'Passées : 1')).toBeVisible();
    await expect(text(page, 'Annulées : 0')).toBeVisible();
    await expect(text(page, 'Inscrits cumulés : 3 (3 sur 30 places, 10 %)')).toBeVisible();
    await expect(text(page, '2 inscrits sur 10')).toBeVisible();
    await shot(page, '11-activites-tableau-de-bord');

    await page.getByRole('checkbox', { name: 'À venir (2)' }).click();
    await expect(card(page, s.activities.upcoming.title)).toBeVisible();
    await expect(card(page, s.activities.past.title)).toHaveCount(0);

    await page.getByRole('checkbox', { name: 'Passées (1)' }).click();
    await expect(card(page, s.activities.past.title)).toBeVisible();
    await expect(card(page, s.activities.upcoming.title)).toHaveCount(0);

    await page.getByRole('checkbox', { name: 'Annulées (0)' }).click();
    await expect(text(page, 'Aucune activité dans ce filtre.')).toBeVisible();
    await shot(page, '12-activites-filtre-vide');
  });

  test('publier une activité : erreurs puis publication', async ({ page }) => {
    const s = seedData();
    const title = `Atelier jardinage ${s.run}`;
    await login(page, s.association.email, s.association.password);
    await button(page, 'Publier une activité').click();
    await expect(page.getByRole('dialog').or(page.getByRole('alertdialog'))).toBeVisible();

    await type(field(page, 'Lieu'), 'Jardin partagé');
    await button(page, 'Publier').click();
    await expect(text(page, 'Le titre doit faire entre 2 et 120 caractères.')).toBeVisible();
    await shot(page, '13-publier-erreur');

    await type(field(page, "Titre de l'activité"), title);
    await type(field(page, 'Nombre de places'), '0');
    await button(page, 'Publier').click();
    await expect(text(page, 'Le nombre de places doit être compris entre 1 et 500.')).toBeVisible();

    await type(field(page, 'Nombre de places'), '15');
    await type(field(page, 'Description'), 'On plante les bulbes de printemps.');
    await page.getByRole('checkbox', { name: 'Plain-pied, sans marche' }).click();

    await page.getByRole('button', { name: /Thème/ }).click();
    await page.getByRole('menuitem', { name: 'Jeux' }).or(page.getByRole('button', { name: 'Jeux', exact: true })).last().click();

    // Sélecteur de date : on l'ouvre pour la capture, puis on garde la date proposée (demain).
    await page.getByRole('button', { name: /^Date : / }).click();
    await shot(page, '14-publier-calendrier');
    await page.keyboard.press('Escape');

    // Sélecteur d'heure : début à 10h30, fin à 12h00.
    await page.getByRole('button', { name: /^Début : / }).click();
    await shot(page, '14-publier-heure');
    await page.keyboard.press('Escape');
    await pickTime(page, 'Début', 10, 30, 'AM');
    await pickTime(page, 'Fin', 12, 0, 'PM');
    await expect(page.getByRole('button', { name: 'Début : 10h30' })).toBeVisible();
    await expect(page.getByRole('button', { name: 'Fin : 12h00' })).toBeVisible();

    await shot(page, '15-publier-formulaire');
    await button(page, 'Publier').click();
    await expect(text(page, 'Activité publiée.')).toBeVisible();
    await expect(card(page, title)).toBeVisible();
    await expect(card(page, title)).toHaveAccessibleName(/Jardin partagé/);
    await expect(card(page, title)).toHaveAccessibleName(/Jeux \| .* de 10h30 à 12h00/);
    await expect(page.getByRole('checkbox', { name: 'Toutes (4)' })).toBeVisible();
  });

  test('modifier une activité', async ({ page }) => {
    const s = seedData();
    const title = `Atelier jardinage ${s.run}`;
    await login(page, s.association.email, s.association.password);
    await card(page, title).getByRole('button', { name: "Modifier l'activité" }).click();
    await expect(text(page, "Modifier l'activité")).toBeVisible();
    await type(field(page, 'Nombre de places'), '20');
    await button(page, 'Enregistrer').click();
    await expect(text(page, 'Activité mise à jour.')).toBeVisible();
    await expect(card(page, title)).toHaveAccessibleName(/0 inscrits sur 20/);
  });

  test('inscrits : pointage venu, pas venu et mot aux familles', async ({ page }) => {
    const s = seedData();
    await login(page, s.association.email, s.association.password);
    await card(page, s.activities.upcoming.title).getByRole('button', { name: 'Inscrits et photos' }).click();
    await expect(page.getByRole('tab', { name: /Inscrits/ })).toBeVisible();
    await expect(text(page, s.registeredResident.name)).toBeVisible();
    await expect(text(page, s.resident.name)).toBeVisible();
    await expect(text(page, 'En attente de la réponse')).toBeVisible();
    await shot(page, '16-inscrits');

    await type(field(page, 'Mot aux familles (optionnel)'), 'Très en forme, a chanté deux solos.');
    await page.getByRole('button', { name: 'Venu', exact: true }).first().click();
    await expect(text(page, `: Venu.`)).toBeVisible();

    await page.getByRole('button', { name: 'Pas venu', exact: true }).last().click();
    await expect(text(page, `: Pas venu.`)).toBeVisible();
    await expect(text(page, 'Très en forme, a chanté deux solos.')).toBeVisible();
    await shot(page, '17-inscrits-pointage');
  });

  test('photos : lien encodé et fichier depuis le PC', async ({ page }) => {
    const s = seedData();
    await login(page, s.association.email, s.association.password);
    await card(page, s.activities.past.title).getByRole('button', { name: 'Inscrits et photos' }).click();
    await expect(text(page, 'Aucun inscrit pour le moment.')).toBeVisible();
    await page.getByRole('tab', { name: /Photos/ }).click();
    await expect(text(page, 'Aucune photo publiée.')).toBeVisible();

    await type(field(page, 'Ou coller une adresse URL'), 'pas une adresse');
    await button(page, 'Ajouter').click();
    await expect(text(page, 'Indique une adresse de photo valide')).toBeVisible();

    await type(field(page, 'Ou coller une adresse URL'), tinyPng);
    await button(page, 'Ajouter').click();
    await expect(text(page, 'Photo ajoutée pour les participants.')).toBeVisible();

    const chooser = page.waitForEvent('filechooser');
    await button(page, 'Choisir une image depuis le PC').click();
    await (await chooser).setFiles('fixtures/photo-atelier.png');
    await expect(text(page, 'Photo téléversée pour les participants.')).toBeVisible({ timeout: 20_000 });
    await expect(text(page, 'Photo 2')).toBeVisible();
    await shot(page, '18-photos');

    await button(page, 'Fermer').click();
    await expect(card(page, s.activities.past.title)).toHaveAccessibleName(/2 photo\(s\)/);
  });

  test('annuler puis supprimer une activité', async ({ page }) => {
    const s = seedData();
    const title = `Atelier jardinage ${s.run}`;
    await login(page, s.association.email, s.association.password);
    await card(page, title).getByRole('button', { name: "Annuler l'activité" }).click();
    await expect(text(page, 'Activité annulée.')).toBeVisible();
    await expect(page.getByRole('checkbox', { name: 'Annulées (1)' })).toBeVisible();
    await page.getByRole('checkbox', { name: 'Annulées (1)' }).click();
    await expect(card(page, title)).toBeVisible();
    await shot(page, '19-activite-annulee');

    await card(page, title).getByRole('button', { name: 'Supprimer' }).click();
    await expect(text(page, 'Activité supprimée.')).toBeVisible();
    await expect(card(page, title)).toHaveCount(0);
  });

  test('supprimer une activité qui a un inscrit : ses inscriptions partent avec elle', async ({ page }) => {
    const s = seedData();
    const { title, id } = s.activities.toDelete;
    const family = await signIn(s.family.email, s.family.password);
    const before = await rest(family, 'GET', `registrations?activity_id=eq.${id}&select=id`);
    expect(before.body).toHaveLength(1);

    await login(page, s.association.email, s.association.password);
    await expect(card(page, title)).toHaveAccessibleName(/1 inscrits sur 10/);
    // Aucune confirmation n'est demandée : un clic suffit (voir la recette).
    await card(page, title).getByRole('button', { name: 'Supprimer' }).click();
    await expect(text(page, 'Activité supprimée.')).toBeVisible();
    await expect(card(page, title)).toHaveCount(0);

    const after = await rest(family, 'GET', `registrations?activity_id=eq.${id}&select=id`);
    expect(after.body).toEqual([]);
  });

  test('importer un programme CSV', async ({ page }) => {
    const s = seedData();
    await login(page, s.association.email, s.association.password);
    await button(page, 'Importer CSV').click();
    await expect(text(page, 'Importer un programme CSV')).toBeVisible();

    await button(page, "Analyser l'aperçu").click();
    await expect(text(page, 'Colle ou choisis un fichier CSV non vide.')).toBeVisible();

    const chooser = page.waitForEvent('filechooser');
    await button(page, 'Choisir un fichier CSV').click();
    await (await chooser).setFiles('fixtures/programme.csv');
    await button(page, "Analyser l'aperçu").click();
    await expect(text(page, '2 activité(s) prête(s), 0 erreur(s)')).toBeVisible();

    // Une ligne fautive en plus : l'aperçu la signale sans bloquer les autres.
    await focus(field(page, 'Contenu CSV'));
    await page.keyboard.press('ControlOrMeta+End');
    await page.keyboard.type('\nLigne cassée;Jeux;demain;;;');
    await button(page, "Analyser l'aperçu").click();
    await expect(text(page, '2 activité(s) prête(s), 1 erreur(s)')).toBeVisible();
    await expect(text(page, 'date invalide (format attendu JJ/MM/AAAA HH:MM')).toBeVisible();
    await shot(page, '20-import-csv-apercu');

    await button(page, 'Importer (2)').click();
    await expect(text(page, '2 activité(s) importée(s).')).toBeVisible();
    await page.keyboard.press('Escape');
    await expect(card(page, 'Thé dansant')).toBeVisible();
    await expect(card(page, 'Atelier mémoire')).toBeVisible();
  });
});

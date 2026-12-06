import { expect, test } from '@playwright/test';
import { button, field, freshAccount, login, seedData, shot, text, type } from '../support/flutter';
import { must, rpc } from '../support/supabase';

test.describe('Journal EHPAD', () => {
  test("l'onglet n'existe que pour un EHPAD", async ({ page }) => {
    const s = seedData();
    await login(page, s.association.email, s.association.password);
    // L'onglet dépend du type de la structure : on attend qu'elle soit chargée.
    await expect(text(page, s.association.orgName)).toBeVisible();
    await expect(page.getByRole('button', { name: /Journal EHPAD/ })).toHaveCount(0);
  });

  test('EHPAD sans résident : état vide', async ({ page }) => {
    const me = await freshAccount('Ehpadvide');
    const orgName = `EHPAD Les Glycines ${me.name}`;
    await must(rpc(me.session, 'create_organization', { p_name: orgName, p_type: 'ehpad', p_address: '5 rue Haute, Arras' }), 'EHPAD');
    await login(page, me.email, me.password);
    await page.getByRole('button', { name: /Journal EHPAD/ }).click();
    await expect(text(page, 'Aucun résident rattaché à ton établissement pour le moment.')).toBeVisible();
    await shot(page, '21-journal-vide');
  });

  test('publier une nouvelle pour un résident', async ({ page }) => {
    const s = seedData();
    await login(page, s.ehpad.email, s.ehpad.password);
    await page.getByRole('button', { name: /Journal EHPAD/ }).click();
    await expect(text(page, `Journal EHPAD : ${s.ehpad.orgName}`)).toBeVisible();
    // Deux résidents, triés par nom : Jeanne d'abord.
    const picker = page.getByRole('button', { name: new RegExp(s.resident.name) });
    await expect(picker).toBeVisible();
    await expect(text(page, 'Aucune nouvelle publiée pour ce résident.')).toBeVisible();
    await shot(page, '22-journal-formulaire');

    await picker.click();
    await page.getByRole('menuitem', { name: s.registeredResident.name }).or(page.getByRole('button', { name: s.registeredResident.name, exact: true })).last().click();
    await expect(page.getByRole('button', { name: new RegExp(s.registeredResident.name) })).toBeVisible();
    await expect(text(page, 'Aucune nouvelle publiée pour ce résident.')).toBeVisible();

    await page.getByRole('button', { name: new RegExp(s.registeredResident.name) }).click();
    await page.getByRole('menuitem', { name: s.resident.name }).or(page.getByRole('button', { name: s.resident.name, exact: true })).last().click();
    await expect(page.getByRole('button', { name: new RegExp(s.resident.name) })).toBeVisible();

    await button(page, 'Publier dans le journal').click();
    await expect(text(page, 'Le message doit faire entre 1 et 2000 caractères.')).toBeVisible();

    await type(field(page, 'Nouvelle du jour'), 'Atelier jardinage ce matin, Jeanne a planté des tulipes.');
    await type(field(page, 'Humeur (optionnel)'), 'Joyeuse');
    await type(field(page, 'Repas (optionnel)'), 'Blanquette, a tout mangé');
    await button(page, 'Publier dans le journal').click();
    await expect(text(page, 'Nouvelle publiée dans le journal du résident.')).toBeVisible();
    await expect(text(page, 'Atelier jardinage ce matin, Jeanne a planté des tulipes.')).toBeVisible();
    await expect(text(page, 'Humeur : Joyeuse')).toBeVisible();
    await expect(text(page, 'Repas : Blanquette, a tout mangé')).toBeVisible();
    await shot(page, '23-journal-publie');
  });
});

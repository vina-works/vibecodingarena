import { expect, test } from '@playwright/test';
import { button, expectValue, field, freshAccount, login, seedData, shot, text, type } from '../support/flutter';

test.describe('Structure et équipe', () => {
  test('inscrire puis modifier sa structure', async ({ page }) => {
    const me = await freshAccount('Structure');
    await login(page, me.email, me.password);
    await expect(text(page, 'Renseigne ta structure')).toBeVisible();
    await shot(page, '06-inscrire-structure');

    await type(field(page, 'Nom de la structure'), 'A');
    await type(field(page, 'Adresse'), '1 place de la Mairie, Tourcoing');
    await button(page, 'Inscrire ma structure').click();
    await expect(text(page, 'Le nom de la structure doit faire entre 2 et 120 caractères.')).toBeVisible();
    await expect(field(page, 'Adresse')).toHaveValue('1 place de la Mairie, Tourcoing');
    await shot(page, '07-inscrire-structure-erreur');

    const orgName = `Mairie de Tourcoing ${me.name}`;
    await type(field(page, 'Nom de la structure'), orgName);
    await page.getByRole('button', { name: /Type de structure/ }).click();
    await page.getByRole('menuitem', { name: 'Mairie' }).or(page.getByRole('button', { name: 'Mairie', exact: true })).last().click();
    await button(page, 'Inscrire ma structure').click();

    await expect(text(page, `${orgName}`)).toBeVisible({ timeout: 15_000 });
    await expect(text(page, 'Mairie | 1 place de la Mairie, Tourcoing')).toBeVisible();
    await expect(text(page, 'Aucune activité publiée pour le moment.')).toBeVisible();
    await shot(page, '08-structure-vide');

    // Première publication depuis l'état vide : « Annuler » ne crée rien.
    await button(page, 'Publier ma première activité').click();
    await type(field(page, "Titre de l'activité"), 'Activité abandonnée');
    await button(page, 'Annuler').click();
    await expect(text(page, 'Aucune activité publiée pour le moment.')).toBeVisible();

    await button(page, 'Publier ma première activité').click();
    await type(field(page, "Titre de l'activité"), 'Permanence numérique');
    await type(field(page, 'Lieu'), 'Hôtel de ville');
    await button(page, 'Publier').click();
    await expect(text(page, 'Activité publiée.')).toBeVisible();
    await expect(page.getByRole('progressbar', { name: /Permanence numérique/ })).toBeVisible();
    await expect(text(page, 'Activité abandonnée')).toHaveCount(0);

    await button(page, 'Modifier ma structure').click();
    await expectValue(field(page, 'Nom de la structure'), orgName);
    await type(field(page, 'Adresse'), '2 rue Nationale, Tourcoing');
    await button(page, 'Enregistrer les modifications').click();
    await expect(text(page, 'Mairie | 2 rue Nationale, Tourcoing')).toBeVisible();

    // « Retour aux activités » quitte le formulaire sans rien enregistrer.
    await button(page, 'Modifier ma structure').click();
    await type(field(page, 'Adresse'), 'Adresse jamais enregistrée');
    await button(page, 'Retour aux activités').click();
    await expect(text(page, 'Mairie | 2 rue Nationale, Tourcoing')).toBeVisible();
    await expect(button(page, 'Publier une activité')).toBeVisible();
  });

  test("équipe : e-mail inconnu, collègue ajouté, compte d'une autre structure refusé", async ({ page }) => {
    const s = seedData();
    const me = await freshAccount('Equipe');
    const { rpc, must } = await import('../support/supabase');
    await must(rpc(me.session, 'create_organization', { p_name: `CCAS ${me.name}`, p_type: 'ccas', p_address: 'Hôtel de ville, Lille' }), 'Structure');
    await login(page, me.email, me.password);

    await button(page, 'Équipe').click();
    await expect(text(page, 'Équipe de la structure')).toBeVisible();
    await expect(text(page, me.name)).toBeVisible();

    await type(field(page, 'E-mail du collègue'), `inconnu-${s.run}@example.test`);
    await button(page, 'Ajouter').click();
    await expect(text(page, 'Aucun compte inscrit trouvé avec cet e-mail.')).toBeVisible();
    await shot(page, '09-equipe-erreur');

    await type(field(page, 'E-mail du collègue'), s.association.email);
    await button(page, 'Ajouter').click();
    await expect(text(page, 'Ce compte est déjà rattaché à une autre structure.')).toBeVisible();

    await type(field(page, 'E-mail du collègue'), s.colleague.email);
    await button(page, 'Ajouter').click();
    await expect(text(page, `${s.colleague.name} a rejoint l'équipe.`)).toBeVisible();
    await expect(text(page, s.colleague.email)).toBeVisible();
    await shot(page, '10-equipe-ajout');

    await button(page, 'Fermer').click();
    await expect(text(page, 'Équipe de la structure')).toBeHidden();
  });
});

import { expect, test } from '@playwright/test';
import { button, field, focus, freshAccount, login, openApp, seedData, shot, text, type } from '../support/flutter';
import { resolveRecoveryLink, waitForMail } from '../support/mailpit';

test.describe('Authentification', () => {
  test('écran de connexion et erreurs de saisie', async ({ page }) => {
    const s = seedData();
    await openApp(page);
    await expect(text(page, 'Connexion')).toBeVisible();
    await shot(page, '01-connexion');

    await type(field(page, 'E-mail'), 'pas-une-adresse');
    await type(field(page, 'Mot de passe'), 'quelconque1');
    await button(page, 'Se connecter').click();
    await expect(text(page, 'Adresse e-mail invalide.')).toBeVisible();
    // La saisie est conservée après une erreur de validation.
    await expect(field(page, 'E-mail')).toHaveValue('pas-une-adresse');

    await type(field(page, 'E-mail'), s.association.email);
    await type(field(page, 'Mot de passe'), 'mauvais-mot-de-passe');
    await button(page, 'Se connecter').click();
    await expect(text(page, 'E-mail ou mot de passe incorrect.')).toBeVisible();
    await shot(page, '02-connexion-erreur');
  });

  test('connexion au clavier seul (Tab, Entrée)', async ({ page }) => {
    const s = seedData();
    await openApp(page);
    await focus(field(page, 'E-mail'));
    await page.keyboard.type(s.association.email);
    await page.keyboard.press('Tab');
    await page.waitForTimeout(150);
    await page.keyboard.type(s.association.password);
    await page.keyboard.press('Enter');
    await expect(button(page, 'Se déconnecter')).toBeVisible({ timeout: 15_000 });
  });

  test("inscription : mot de passe trop court, puis compte créé et structure à inscrire", async ({ page }) => {
    const s = seedData();
    await openApp(page);
    await button(page, "Pas encore de compte ? S'inscrire").click();
    await expect(text(page, 'Créer un compte')).toBeVisible();

    await type(field(page, 'Pseudo'), `Lou Nouvelle ${s.run}`);
    await type(field(page, 'E-mail'), `recette-web-nouveau-${s.run}@example.test`);
    await type(field(page, 'Mot de passe'), 'court');
    await button(page, "S'inscrire").click();
    await expect(text(page, 'Le mot de passe doit faire au moins 8 caractères.')).toBeVisible();
    await expect(field(page, 'Pseudo')).toHaveValue(`Lou Nouvelle ${s.run}`);
    await shot(page, '03-inscription-erreur');

    await type(field(page, 'Mot de passe'), s.password);
    await button(page, "S'inscrire").click();
    await expect(text(page, 'Inscrire ma structure').first()).toBeVisible({ timeout: 15_000 });
    await expect(text(page, `Bienvenue Lou Nouvelle ${s.run}`)).toBeVisible();
  });

  test('mot de passe oublié : e-mail, lien, nouveau mot de passe', async ({ page }) => {
    const s = seedData();
    const email = s.outsider.email;
    await openApp(page);
    await button(page, 'Mot de passe oublié ?').click();
    await expect(text(page, 'Saisis ton adresse e-mail.')).toBeVisible();
    await type(field(page, 'E-mail'), email);
    await button(page, 'Envoyer le lien').click();
    await expect(text(page, 'Si un compte existe avec cette adresse')).toBeVisible();
    await shot(page, '04-mot-de-passe-oublie');

    const mail = await waitForMail(email);
    expect(mail.subject).toBe('Choisis un nouveau mot de passe');
    await page.goto(await resolveRecoveryLink(mail.html));
    await page.locator('flt-semantics-placeholder').evaluate((el: HTMLElement) => el.click());
    await expect(text(page, 'Nouveau mot de passe').first()).toBeVisible({ timeout: 15_000 });

    const next = `${s.password}-neuf`;
    await type(field(page, 'Nouveau mot de passe'), next);
    await type(field(page, 'Confirmation'), `${next}-autre`);
    await button(page, 'Enregistrer').click();
    await expect(text(page, 'Les deux mots de passe ne sont pas identiques.')).toBeVisible();
    await shot(page, '05-nouveau-mot-de-passe-erreur');

    await type(field(page, 'Nouveau mot de passe'), next);
    await type(field(page, 'Confirmation'), next);
    await button(page, 'Enregistrer').click();
    await expect(button(page, 'Se déconnecter')).toBeVisible({ timeout: 15_000 });

    // Le nouveau mot de passe ouvre bien la session.
    await button(page, 'Se déconnecter').click();
    await login(page, email, next);
  });

  test("bascules entre connexion, inscription et mot de passe oublié", async ({ page }) => {
    await openApp(page);
    await button(page, "Pas encore de compte ? S'inscrire").click();
    await expect(field(page, 'Pseudo')).toBeVisible();
    await button(page, "J'ai déjà un compte").click();
    await expect(field(page, 'Pseudo')).toHaveCount(0);
    await expect(button(page, 'Se connecter')).toBeVisible();

    await button(page, 'Mot de passe oublié ?').click();
    await expect(field(page, 'Mot de passe')).toHaveCount(0);
    await button(page, 'Retour à la connexion').click();
    await expect(field(page, 'Mot de passe')).toBeVisible();
  });

  test('nouveau mot de passe : « Annuler » ferme la session ouverte par le lien', async ({ page }) => {
    const me = await freshAccount('Annulation');
    await openApp(page);
    await button(page, 'Mot de passe oublié ?').click();
    await type(field(page, 'E-mail'), me.email);
    await button(page, 'Envoyer le lien').click();
    await expect(text(page, 'Si un compte existe avec cette adresse')).toBeVisible();

    const mail = await waitForMail(me.email);
    await page.goto(await resolveRecoveryLink(mail.html));
    await page.locator('flt-semantics-placeholder').evaluate((el: HTMLElement) => el.click());
    await expect(text(page, 'Nouveau mot de passe').first()).toBeVisible({ timeout: 15_000 });
    await button(page, 'Annuler').click();
    await expect(button(page, 'Se connecter')).toBeVisible();

    // L'ancien mot de passe marche toujours.
    await login(page, me.email, me.password);
  });

  test('déconnexion : retour à la connexion', async ({ page }) => {
    const s = seedData();
    await login(page, s.association.email, s.association.password);
    await button(page, 'Se déconnecter').click();
    await expect(button(page, 'Se connecter')).toBeVisible();
  });
});

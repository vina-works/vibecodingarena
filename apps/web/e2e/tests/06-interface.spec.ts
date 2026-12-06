import { expect, test, type Page } from '@playwright/test';
import { button, escape, expectButtonsInsideViewport, field, login, seedData, shot, text } from '../support/flutter';

const card = (page: Page, title: string) => page.getByRole('progressbar', { name: new RegExp(escape(title)) });

test.describe('Interface', () => {
  test('thèmes clair, sombre, contraste élevé et actualisation', async ({ page }) => {
    const s = seedData();
    await login(page, s.association.email, s.association.password);
    await page.getByRole('button', { name: 'Changer le thème' }).click();
    await expect(page.getByRole('menuitem')).toHaveCount(3);
    await shot(page, '26-theme-menu');
    await page.keyboard.press('Escape');

    // Chaque thème change vraiment le rendu : trois images différentes.
    const renders = [(await page.screenshot()).toString('base64')];
    for (const [label, file] of [['Thème sombre', '27-theme-sombre'], ['Contraste élevé', '27-theme-contraste'], ['Thème clair', '']]) {
      await page.getByRole('button', { name: 'Changer le thème' }).click();
      await page.getByRole('menuitem', { name: label }).click();
      await expect(page.getByRole('menuitem')).toHaveCount(0);
      if (file) await shot(page, file);
      else await page.waitForTimeout(400);
      renders.push((await page.screenshot()).toString('base64'));
    }
    expect(new Set(renders.slice(0, 3)).size, 'clair, sombre et contraste élevé doivent différer').toBe(3);

    await button(page, 'Actualiser les données').click();
    await expect(text(page, s.association.orgName)).toBeVisible();
  });

  for (const { width, height, name, rail } of [
    { width: 1280, height: 800, name: 'bureau', rail: true },
    { width: 900, height: 800, name: 'tablette', rail: true },
    { width: 375, height: 812, name: 'mobile', rail: false },
  ]) {
    test(`affichage ${name} (${width} px)`, async ({ page }) => {
      const s = seedData();
      await page.setViewportSize({ width, height });
      // Le compte de l'association a des activités : les cartes les plus chargées s'affichent.
      await login(page, s.association.email, s.association.password);
      await expect(text(page, s.association.orgName)).toBeVisible();
      if (rail) {
        await expect(page.getByRole('button', { name: /Espace partenaire/ })).toBeVisible();
      } else {
        await expect(page.getByRole('tab', { name: 'Structure' })).toBeVisible();
        await expect(page.getByRole('tab', { name: 'Notifications' })).toBeVisible();
      }
      // Le message de bienvenue disparaît sous 560 px pour laisser la place aux actions.
      await expect(text(page, 'Bienvenue')).toHaveCount(width >= 560 ? 1 : 0);
      await expectButtonsInsideViewport(page);
      await shot(page, `28-affichage-${name}`);

      // Les deux boîtes de dialogue les plus denses.
      await button(page, 'Publier une activité').click();
      await expect(field(page, "Titre de l'activité")).toBeVisible();
      await expectButtonsInsideViewport(page);
      await shot(page, `29-publier-${name}`);
      await button(page, 'Annuler').click();

      await card(page, s.activities.upcoming.title).getByRole('button', { name: 'Inscrits et photos' }).click();
      await expect(text(page, s.registeredResident.name)).toBeVisible();
      await expectButtonsInsideViewport(page);
      await shot(page, `30-inscrits-${name}`);
    });
  }
});

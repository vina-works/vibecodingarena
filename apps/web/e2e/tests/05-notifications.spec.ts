import { expect, test } from '@playwright/test';
import { button, freshAccount, login, seedData, shot, text } from '../support/flutter';

test.describe('Notifications', () => {
  test('liste, rappel simulé et badge', async ({ page }) => {
    const s = seedData();
    await login(page, s.association.email, s.association.password);
    // Le badge du menu compte les alertes en attente.
    const nav = page.getByRole('button', { name: /Notifications/ });
    await expect(nav).toHaveAccessibleName(/^\d+ Notifications/);
    await nav.click();
    await expect(text(page, 'Notifications et rappels')).toBeVisible();
    await shot(page, '24-notifications');

    await button(page, 'Simuler un rappel').click();
    await expect(text(page, 'Rappel (H-1)')).toBeVisible();
    await shot(page, '25-notifications-rappel');
    await button(page, 'Fermer').click();
    await expect(text(page, 'Rappel (H-1)')).toBeHidden();

    await page.getByRole('button', { name: 'Actualiser', exact: true }).click();
    await expect(text(page, 'Notifications et rappels')).toBeVisible();
  });

  test('compte sans alerte : message « tout est à jour »', async ({ page }) => {
    const me = await freshAccount('Sansalerte');
    await login(page, me.email, me.password);
    await page.getByRole('button', { name: /Notifications/ }).click();
    await expect(text(page, 'Aucune alerte en attente. Tout est à jour.')).toBeVisible();
  });
});

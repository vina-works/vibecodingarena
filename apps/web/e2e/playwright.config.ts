import { defineConfig, devices } from '@playwright/test';
import { APP_PORT, APP_URL } from './support/env';

export default defineConfig({
  testDir: './tests',
  // Les scénarios partagent les données d'un même lancement : un seul worker.
  workers: 1,
  fullyParallel: false,
  timeout: 60_000,
  expect: { timeout: 10_000 },
  reporter: [['list'], ['html', { open: 'never' }]],
  globalSetup: './support/global-setup.ts',
  use: {
    baseURL: APP_URL,
    locale: 'fr-FR',
    timezoneId: 'Europe/Paris',
    viewport: { width: 1280, height: 800 },
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
  },
  projects: [{ name: 'chromium', use: { ...devices['Desktop Chrome'], viewport: { width: 1280, height: 800 } } }],
  webServer: {
    command: 'node support/serve.mjs',
    port: APP_PORT,
    reuseExistingServer: true,
  },
});

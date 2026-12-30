import { defineConfig, devices } from '@playwright/test';

import { appPort, mockServerPort } from './tests/e2e/ports';

export default defineConfig({
  testDir: './tests/e2e/scenarios',
  fullyParallel: false,
  forbidOnly: !!process.env['CI'],
  retries: process.env['CI'] ? 2 : 0,
  workers: 1,
  reporter: 'list',
  use: {
    baseURL: `http://127.0.0.1:${String(appPort)}`,
    trace: 'retain-on-failure'
  },
  webServer: [
    {
      command: 'node tests/e2e/fixtures/mock-backend-server.js',
      env: { PORT: String(mockServerPort) },
      url: `http://127.0.0.1:${String(mockServerPort)}/api/health`,
      reuseExistingServer: false,
      timeout: 30_000
    },
    {
      command: `npx ng serve --host 127.0.0.1 --port ${String(appPort)}`,
      url: `http://127.0.0.1:${String(appPort)}`,
      reuseExistingServer: false,
      timeout: 120_000
    }
  ],
  projects: [
    {
      name: 'chromium',
      use: { ...devices['Desktop Chrome'] }
    },
    {
      name: 'firefox',
      use: { ...devices['Desktop Firefox'] }
    },
    {
      name: 'webkit',
      use: { ...devices['Desktop Safari'] }
    }
  ]
});

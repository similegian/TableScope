import { expect, type Page } from '@playwright/test';

import { mockServerPort } from '../ports';

export const mockServerUrl = `http://127.0.0.1:${String(mockServerPort)}`;
const mockControlUrl = `${mockServerUrl}/__control`;

export async function resetMockState(page: Page): Promise<void> {
  const response = await page.request.post(mockControlUrl, {
    data: {
      action: 'reset'
    }
  });

  expect(response.ok()).toBeTruthy();
}

export async function setMockOfflineOnce(page: Page, count = 1): Promise<void> {
  const response = await page.request.post(mockControlUrl, {
    data: {
      action: 'offline-once',
      count
    }
  });

  expect(response.ok()).toBeTruthy();
}

export async function restartMockDatabase(page: Page): Promise<void> {
  const response = await page.request.post(mockControlUrl, {
    data: {
      action: 'restart-database'
    }
  });

  expect(response.ok()).toBeTruthy();
}

export async function setMockDatabaseStopped(page: Page, stopped: boolean): Promise<void> {
  const response = await page.request.post(mockControlUrl, {
    data: {
      action: stopped ? 'stop-database' : 'start-database'
    }
  });

  expect(response.ok()).toBeTruthy();
}

export async function addServer(page: Page): Promise<void> {
  await page.goto('/servers');
  await page.getByRole('button', { name: 'Add server' }).click();
  await page.getByRole('textbox', { name: 'Name' }).fill('Local Mock');
  await page.getByRole('textbox', { name: 'Base URL' }).fill(mockServerUrl);
  await page.getByRole('textbox', { name: 'Description' }).fill('Fixture-backed mock backend');
  await page.getByRole('button', { name: 'Save server' }).click();
}

export async function connectAndReachMonitor(page: Page): Promise<void> {
  await addServer(page);
  await page.getByRole('button', { name: 'Connect' }).click();
  await page.waitForURL('**/monitor');
  await expect(page.getByRole('heading', { name: 'Reads' })).toBeVisible();
  await expect(page.locator('table.activity-table tbody tr')).toHaveCount(3);
}

export async function tableRowTexts(page: Page): Promise<string[]> {
  return page.locator('table.activity-table tbody tr .table-name-cell span:not([aria-hidden])').allTextContents();
}

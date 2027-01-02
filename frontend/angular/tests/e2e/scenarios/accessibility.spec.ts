import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';

import { connectAndReachMonitor, resetMockState } from './helpers';

// Automatic checks against WCAG 2.1 A and AA. They cannot find everything, but catch contrast, labels and roles
async function expectNoProblems(page: Page, screen: string): Promise<void> {
  const { violations } = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const problems = violations.map((violation) => `${violation.id}: ${violation.nodes.map((node) => node.target.join(' ')).join(', ')}`);
  expect(problems, screen).toEqual([]);
}

for (const theme of ['light', 'dark'] as const) {
  test(`every screen is accessible in ${theme} mode`, async ({ page }) => {
    await resetMockState(page);
    await connectAndReachMonitor(page);
    if (theme === 'dark') {
      await page.getByRole('button', { name: 'Use dark mode' }).click();
    }
    await expectNoProblems(page, 'monitor');

    await page.getByRole('checkbox', { name: 'Index activity' }).check();
    await page.getByRole('button', { name: 'Indexes of customer' }).click();
    await expect(page.getByRole('table', { name: 'Indexes of customer' })).toBeVisible();
    await expectNoProblems(page, 'index activity');
    // The header of the indexes has no background of its own, in either theme
    await expect(page.locator('.index-table thead th').first()).toHaveCSS('background-color', 'rgba(0, 0, 0, 0)');
    await page.setViewportSize({ width: 420, height: 800 });
    await expectNoProblems(page, 'narrow index activity');
    await page.setViewportSize({ width: 1280, height: 720 });

    await page.getByRole('button', { name: 'Thresholds' }).click();
    await page.locator('#threshold-panel').getByRole('spinbutton', { name: 'Limit' }).fill('20');
    await page.getByRole('button', { name: 'Add rule' }).click();
    await expectNoProblems(page, 'threshold rules');
    await page.keyboard.press('Escape');

    await page.getByRole('link', { name: 'Servers' }).click();
    await expectNoProblems(page, 'servers');
    await page.getByRole('button', { name: 'Remove', exact: true }).click();
    await expectNoProblems(page, 'remove server');
    await page.keyboard.press('Escape');

    // The form with a problem to report
    await page.getByRole('button', { name: 'Add server' }).click();
    await page.getByRole('textbox', { name: 'Name' }).fill('Local Mock');
    await page.getByRole('textbox', { name: 'Base URL' }).fill('http://127.0.0.1:9999');
    await page.getByRole('button', { name: 'Save server' }).click();
    await expect(page.getByRole('dialog')).toContainText('already exists');
    await expectNoProblems(page, 'add server');
    await page.keyboard.press('Escape');

    // The mock has one database, which would be opened straight away
    await page.route('**/api/databases', (route) => route.fulfill({ json: { databases: [
      { db_id: 'sports2000', label: 'Sports 2000' },
      { db_id: 'inventory', label: 'Inventory' }
    ] } }));
    await page.getByRole('link', { name: 'Databases' }).click();
    await expect(page.getByRole('button', { name: /Inventory/u })).toBeVisible();
    await expectNoProblems(page, 'databases');

    await page.route('**/api/databases', (route) => route.fulfill({ json: {
      databases: [{ db_id: 'inventory', label: 'Inventory' }],
      unavailable_db_ids: ['sports2000']
    } }));
    await page.getByRole('link', { name: 'Servers' }).click();
    await page.getByRole('link', { name: 'Databases' }).click();
    await expect(page.getByRole('button', { name: 'Try again' })).toBeVisible();
    await expectNoProblems(page, 'unavailable database');

    await page.route('**/api/databases', (route) => route.fulfill({ status: 500, json: { error: 'Internal server error' } }));
    await page.getByRole('button', { name: 'Try again' }).press('Enter');
    await expect(page.getByRole('alert')).toContainText('Failed to load databases');
    await expect(page.getByRole('button', { name: 'Try again' })).toBeFocused();
    await expectNoProblems(page, 'databases that could not be loaded');
  });
}

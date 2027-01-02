import { expect, test } from '@playwright/test';

import { addServer, connectAndReachMonitor, mockServerUrl, resetMockState, restartMockDatabase, setMockDatabaseStopped, setMockOfflineOnce, tableRowTexts } from './helpers';

test.beforeEach(async ({ page }) => {
  await resetMockState(page);
  await page.context().clearCookies();
  await page.addInitScript(() => {
    globalThis.localStorage.clear();
  });
});

test('happy path full load auto-connects selected server/database and renders stats', async ({ page }) => {
  await connectAndReachMonitor(page);

  await expect(page).toHaveURL(/\/monitor$/u);
  await expect(page.locator('.subtitle')).toContainText('Local Mock');
  await expect(page.locator('.subtitle')).toContainText('Sports 2000');
  await expect(page.getByText('customer', { exact: true })).toBeVisible();
  await expect(page.getByText('order', { exact: true })).toBeVisible();
  await expect(page.getByText('invoice', { exact: true })).toBeVisible();
  await expect(page.locator('.app-footer__count')).toContainText('Showing 1–3 of 3 tables');
});

test('explains an unreachable server at startup and returns to the last database once it is back', async ({ page }) => {
  await connectAndReachMonitor(page);
  const saved = await page.evaluate(() => Object.fromEntries(Object.entries(globalThis.localStorage)));

  // A new tab starts with the same saved data while the server is down
  const startupPage = await page.context().newPage();
  await startupPage.addInitScript((entries) => {
    for (const [key, value] of Object.entries(entries)) {
      globalThis.localStorage.setItem(key, String(value));
    }
  }, saved);
  await startupPage.route('**/api/health', (route) => route.abort());
  await startupPage.goto('/');

  await expect(startupPage.getByRole('alert')).toContainText('Could not connect to "Local Mock"');
  await expect(startupPage.locator('.header-status')).toHaveText('disconnected');

  await startupPage.unroute('**/api/health');
  await startupPage.getByRole('button', { name: 'Connect' }).click();
  await startupPage.waitForURL('**/monitor');
  await expect(startupPage.locator('table.activity-table tbody tr')).toHaveCount(3);
  await startupPage.close();
});

test('keeps a database that cannot be read at startup and returns to it once it is back', async ({ page }) => {
  await connectAndReachMonitor(page);
  const saved = await page.evaluate(() => Object.fromEntries(Object.entries(globalThis.localStorage)));
  await setMockDatabaseStopped(page, true);

  const startupPage = await page.context().newPage();
  await startupPage.addInitScript((entries) => {
    for (const [key, value] of Object.entries(entries)) {
      globalThis.localStorage.setItem(key, String(value));
    }
  }, saved);
  await startupPage.goto('/');
  await expect(startupPage.getByRole('alert')).toContainText('The database "sports2000" cannot be read now.');

  // Also by way of the list of servers
  await startupPage.getByRole('button', { name: 'Back to server selector' }).click();
  await startupPage.getByRole('button', { name: 'Connect' }).click();
  await expect(startupPage.getByRole('alert')).toContainText('The database "sports2000" cannot be read now.');

  // The button keeps the focus, so that it can be pressed again
  const answer = startupPage.waitForResponse('**/api/databases');
  await startupPage.getByRole('button', { name: 'Try again' }).press('Enter');
  await answer;
  await expect(startupPage.getByRole('button', { name: 'Try again' })).toBeFocused();

  await setMockDatabaseStopped(page, false);
  await startupPage.getByRole('button', { name: 'Try again' }).click();
  await startupPage.waitForURL('**/monitor');
  await expect(startupPage.locator('table.activity-table tbody tr')).toHaveCount(3);
  await startupPage.close();
});

test('manual server add persists entry and loads databases', async ({ page }) => {
  await page.goto('/servers');
  await page.getByRole('button', { name: 'Add server' }).click();
  await page.getByRole('textbox', { name: 'Name' }).fill('Local Mock');
  await page.getByRole('textbox', { name: 'Base URL' }).fill(mockServerUrl);
  await page.getByRole('textbox', { name: 'Description' }).fill('Fixture-backed mock backend');
  await page.getByRole('button', { name: 'Save server' }).click();

  await expect(page.getByRole('heading', { name: 'Local Mock' })).toBeVisible();
  await page.getByRole('button', { name: 'Connect' }).click();

  await page.waitForURL('**/monitor');
  await expect(page.locator('.subtitle')).toContainText('Sports 2000');
});

test('works without browser storage and warns that changes are not kept', async ({ page }) => {
  await page.addInitScript(() => {
    globalThis.Storage.prototype.setItem = () => {
      throw new DOMException('Storage is full', 'QuotaExceededError');
    };
  });
  await connectAndReachMonitor(page);

  const warning = page.getByRole('alert').filter({ hasText: 'Your browser is not saving changes' });
  await expect(warning).toBeVisible();
  await warning.getByRole('button', { name: 'Dismiss error message' }).click();
  await page.locator('.pin-button').first().click();
  await expect(page.locator('.activity-table__row--pinned')).toHaveCount(1);
  await expect(warning).not.toBeVisible();
});

test('session filter updates table data', async ({ page }) => {
  await connectAndReachMonitor(page);

  await page.getByRole('combobox', { name: 'Session selector' }).selectOption('101');

  const rows = page.locator('table.activity-table tbody tr');
  await expect(rows.first()).toContainText('77');
  await expect(rows.first()).toContainText('customer');
  await expect(rows).toHaveCount(3);
  await expect(rows.filter({ hasText: 'invoice' }).getByText('—')).toHaveCount(5);
});

test('reset baseline returns deltas to zero', async ({ page }) => {
  await connectAndReachMonitor(page);

  await expect(page.locator('table.activity-table tbody tr').first()).toContainText('109');
  await page.getByRole('button', { name: 'Reset' }).click();

  await expect(page.locator('table.activity-table tbody tr').first()).toContainText('—');
  await expect(page.locator('.summary-card__value').first()).toHaveText('0');
});

test('stale state appears on failed refresh and clears on recovery', async ({ page }) => {
  await connectAndReachMonitor(page);
  await setMockOfflineOnce(page);

  await page.getByRole('button', { name: '↻ Refresh' }).click();
  await expect(page.getByText('Data is stale')).toBeVisible();
  await expect(page.getByText('Stale data')).toBeVisible();

  await page.getByRole('button', { name: '↻ Refresh' }).click();
  await expect(page.getByText('Data is stale')).toHaveCount(0);
  await expect(page.getByText('Stale data')).toHaveCount(0);
});

test('activity after a database restart is shown, with a notice until the next reset', async ({ page }) => {
  await connectAndReachMonitor(page);
  await page.getByRole('button', { name: 'Reset' }).click();
  await restartMockDatabase(page);

  const notice = page.getByText('The database started counting again');
  await expect(notice).toHaveCount(0);
  await page.getByRole('button', { name: '↻ Refresh' }).click();
  await expect(notice).toBeVisible();
  await expect(page.locator('tr', { hasText: 'customer' }).locator('.metric-cell--reads')).toContainText('100');

  await page.getByRole('button', { name: 'Reset' }).click();
  await expect(notice).toHaveCount(0);
});

test('pinning keeps a table at the top after sorting', async ({ page }) => {
  await connectAndReachMonitor(page);

  await page.locator('tr', { hasText: 'order' }).getByRole('button', { name: 'Pin order' }).click();
  await page.getByRole('button', { name: /Table/u }).click();

  await expect(page.locator('table.activity-table tbody tr').first()).toContainText('order');
  await expect(page.locator('table.activity-table tbody tr').first()).toHaveClass(/activity-table__row--pinned/u);
});

test('threshold highlight applies critical severity class to matching row', async ({ page }) => {
  await connectAndReachMonitor(page);

  await page.getByRole('button', { name: 'Thresholds' }).click();
  
  // Clear any existing threshold rules first
  const deleteButtons = page.locator('.threshold-rule-item__actions button:has-text("Delete")');
  const deleteCount = await deleteButtons.count();
  
  // Delete elements sequentially with better error handling and timing
  for (let index = 0; index < deleteCount; index++) {
    // Wait for delete buttons to be visible and clickable
    await deleteButtons.first().waitFor({ state: 'visible' });
    await deleteButtons.first().click();
    
    // Wait for the deletion to complete with a timeout
    try {
      await page.waitForSelector('.threshold-rule-item__actions button:has-text("Delete")', { 
        state: 'detached', 
        timeout: 2000 
      });
    } catch {
      // If timeout, check if there are any remaining delete buttons
      const remainingButtons = page.locator('.threshold-rule-item__actions button:has-text("Delete")');
      const remainingCount = await remainingButtons.count();
      if (remainingCount === 0) {
        break; // No more buttons to delete
      }
    }
    
    // Small delay to ensure DOM updates are complete
    await page.waitForTimeout(100);
  }
  
  await page.locator('#threshold-panel').getByRole('combobox').nth(0).selectOption('total');
  await page.locator('#threshold-panel').getByRole('combobox').nth(1).selectOption('critical');
  await page.locator('#threshold-panel').getByRole('spinbutton', { name: 'Limit' }).fill('100');
  await page.getByRole('button', { name: 'Add rule' }).click();

  // Wait for the threshold to be applied and UI to update
  await expect.poll(async () => {
    const criticalRow = page.locator('tr.activity-table__row--critical').first();
    return await criticalRow.isVisible();
  }, { timeout: 3000 }).toBeTruthy();

  await expect(page.locator('tr.activity-table__row--critical').first()).toContainText('customer');
  await expect(page.locator('td.metric-cell--critical').first()).toBeVisible();
  await expect(page.locator('.app-footer__thresholds')).toContainText('1 critical');
});

test('dark mode keeps threshold row and cell highlights visually distinct', async ({ page }) => {
  await connectAndReachMonitor(page);

  await page.getByRole('button', { name: 'Use dark mode' }).click();
  await expect(page.locator('body')).toHaveClass(/theme-dark/u);

  await page.getByRole('button', { name: 'Thresholds' }).click();

  await page.locator('#threshold-panel').getByRole('combobox').nth(0).selectOption('total');
  await page.locator('#threshold-panel').getByRole('combobox').nth(1).selectOption('warning');
  await page.locator('#threshold-panel').getByRole('spinbutton', { name: 'Limit' }).fill('20');
  await page.getByRole('button', { name: 'Add rule' }).click();

  await page.locator('#threshold-panel').getByRole('combobox').nth(0).selectOption('total');
  await page.locator('#threshold-panel').getByRole('combobox').nth(1).selectOption('critical');
  await page.locator('#threshold-panel').getByRole('spinbutton', { name: 'Limit' }).fill('100');
  await page.getByRole('button', { name: 'Add rule' }).click();

  const warningRow = page.locator('tr.activity-table__row--warning', { hasText: 'order' });
  const criticalRow = page.locator('tr.activity-table__row--critical', { hasText: 'customer' });

  await expect(warningRow).toBeVisible();
  await expect(criticalRow).toBeVisible();

  await expect(warningRow.locator('td.metric-cell--reads').first()).toHaveCSS('color', 'rgb(108, 182, 255)');
  await expect(warningRow.locator('td.metric-cell--total.metric-cell--warning').first()).toHaveCSS('background-color', 'rgba(243, 206, 115, 0.08)');
  await expect(warningRow.locator('td.metric-cell--total.metric-cell--warning').first()).toHaveCSS('color', 'rgb(243, 206, 115)');

  await expect(criticalRow.locator('td.metric-cell--reads').first()).toHaveCSS('color', 'rgb(108, 182, 255)');
  await expect(criticalRow.locator('td.metric-cell--total.metric-cell--critical').first()).toHaveCSS('background-color', 'rgba(255, 154, 163, 0.08)');
  await expect(criticalRow.locator('td.metric-cell--total.metric-cell--critical').first()).toHaveCSS('color', 'rgb(255, 154, 163)');
});

test('dark mode keeps pinned rows visually distinct when threshold highlighting is active', async ({ page }) => {
  await connectAndReachMonitor(page);

  await page.getByRole('button', { name: 'Use dark mode' }).click();
  await expect(page.locator('body')).toHaveClass(/theme-dark/u);

  await page.getByRole('button', { name: 'Thresholds' }).click();
  await page.locator('#threshold-panel').getByRole('combobox').nth(0).selectOption('total');
  await page.locator('#threshold-panel').getByRole('combobox').nth(1).selectOption('warning');
  await page.locator('#threshold-panel').getByRole('spinbutton', { name: 'Limit' }).fill('80');
  await page.getByRole('button', { name: 'Add rule' }).click();

  // Close the threshold panel before trying to interact with the table
  await page.getByRole('button', { name: 'Close threshold rules' }).click();

  const orderRow = page.locator('tr.activity-table__row--warning', { hasText: 'order' });
  await orderRow.getByRole('button', { name: 'Pin order' }).click();

  const pinnedWarningRow = page.locator('tr.activity-table__row--pinned.activity-table__row--warning', { hasText: 'order' });
  await expect(pinnedWarningRow).toBeVisible();
  await expect(pinnedWarningRow).toHaveCSS('box-shadow', 'rgb(0, 212, 255) 4px 0px 0px 0px inset');
  await expect(pinnedWarningRow.locator('td.metric-cell--reads').first()).toHaveCSS('background-color', 'rgba(243, 206, 115, 0.08)');
  await expect(pinnedWarningRow.locator('td.metric-cell--total.metric-cell--warning').first()).toHaveCSS('background-color', 'rgba(243, 206, 115, 0.08)');
});

test('dark mode toggles body class and persists after reload', async ({ page }) => {
  await connectAndReachMonitor(page);

  await page.getByRole('button', { name: 'Use dark mode' }).click();
  await expect(page.locator('body')).toHaveClass(/theme-dark/u);

  const storedDarkPreference = await page.evaluate(() => globalThis.localStorage.getItem('tablescope.prefs'));
  expect(storedDarkPreference).toContain('"themeMode":"dark"');

  const startupPage = await page.context().newPage();
  await startupPage.goto('/servers');
  await startupPage.waitForLoadState('networkidle');

  await expect(startupPage.locator('body')).toHaveClass(/theme-dark/u);

  await startupPage.getByRole('button', { name: 'Use light mode' }).click();
  await expect(startupPage.locator('body')).toHaveClass(/theme-light/u);

  const storedLightPreference = await startupPage.evaluate(() => globalThis.localStorage.getItem('tablescope.prefs'));
  expect(storedLightPreference).toContain('"themeMode":"light"');

  await startupPage.close();
});

test('auto-refresh updates the last updated timestamp across cycles', async ({ page }) => {
  await connectAndReachMonitor(page);

  const timestamp = page.getByText('Last updated').first();
  const firstValue = await timestamp.textContent();

  await page.getByRole('combobox', { name: 'Auto-refresh interval' }).selectOption('3');
  await expect(page.getByText('Auto-refresh every 3s')).toBeVisible();
  await page.waitForTimeout(3500);
  const secondValue = await timestamp.textContent();
  await page.waitForTimeout(3500);
  const thirdValue = await timestamp.textContent();

  expect(secondValue).not.toBe(firstValue);
  expect(thirdValue).not.toBe(secondValue);
});

test('the footer changes the page and the page size', async ({ page }) => {
  const tables = Array.from({ length: 30 }, (_, index) => ({
    table_name: `table${String(index + 1).padStart(2, '0')}`, reads: 100 - index, creates: 0, updates: 0, deletes: 0
  }));
  await page.route('**/stats*', (route) => route.fulfill({ json: { timestamp: '2026-03-08T07:00:00Z', tables } }));
  await addServer(page);
  await page.getByRole('button', { name: 'Connect' }).click();
  const count = page.locator('.app-footer__count');
  await expect(count).toHaveText('Showing 1–30 of 30 tables');

  await page.getByRole('combobox', { name: 'Rows per page' }).selectOption('25');
  await expect(count).toHaveText('Showing 1–25 of 30 tables');
  await page.getByRole('button', { name: 'Next page' }).click();
  await expect(count).toHaveText('Showing 26–30 of 30 tables');
  expect(await tableRowTexts(page)).toEqual(['table26', 'table27', 'table28', 'table29', 'table30']);

  await page.getByRole('combobox', { name: 'Rows per page' }).selectOption('10');
  await expect(count).toHaveText('Showing 1–10 of 30 tables');
});

test('default table order is total descending before pinning', async ({ page }) => {
  await connectAndReachMonitor(page);

  await expect.poll(async () => tableRowTexts(page)).toEqual(['customer', 'order', 'invoice']);
});

test('the lines between table rows are continuous', async ({ page }) => {
  await connectAndReachMonitor(page);

  const cells = await page.locator('table.activity-table tbody tr').first().locator('th, td').all();
  expect(cells).toHaveLength(6);

  // Only real table cells share their borders. Any other display draws its own, slightly off the line of the row
  for (const cell of cells) {
    await expect(cell).toHaveCSS('display', 'table-cell');
  }
});

test('export triggers download with correct filename format and stale suffix handling', async ({ page }) => {
  await connectAndReachMonitor(page);

  // Set up download listener to capture the download
  const downloadPromise = page.waitForEvent('download');
  
  // Click the export button
  await page.getByRole('button', { name: '↓ Export' }).click();
  
  // Wait for download to start
  const download = await downloadPromise;
  
  // Verify the filename format when data is fresh
  const freshFilename = download.suggestedFilename();
  expect(freshFilename).toMatch(/^tablescope_local-mock_sports2000_since_reset_all-sessions_\d{4}-\d{2}-\d{2}t\d{2}-\d{2}-\d{2}-\d{3}z\.csv$/);
  
  // Verify the download contains CSV content
  const downloadPath = await download.path();
  const fs = await import('node:fs');
  const csvContent = fs.readFileSync(downloadPath, 'utf8');
  
  // Verify CSV structure has the required header
  expect(csvContent).toContain('Table,Reads,Creates,Updates,Deletes,Total,Threshold');
  
  // Verify it contains the expected table data
  expect(csvContent).toContain('customer');
  expect(csvContent).toContain('order');
  expect(csvContent).toContain('invoice');
});

test('export includes stale suffix when data is stale', async ({ page }) => {
  await connectAndReachMonitor(page);
  
  // Make data stale
  await setMockOfflineOnce(page);
  await page.getByRole('button', { name: '↻ Refresh' }).click();
  await expect(page.getByText('Data is stale')).toBeVisible();
  
  // Set up download listener to capture the download
  const downloadPromise = page.waitForEvent('download');
  
  // Click the export button
  await page.getByRole('button', { name: '↓ Export' }).click();
  
  // Wait for download to start
  const download = await downloadPromise;
  
  // Verify the filename includes _STALE suffix
  const staleFilename = download.suggestedFilename();
  expect(staleFilename).toMatch(/^tablescope_local-mock_sports2000_since_reset_all-sessions_\d{4}-\d{2}-\d{2}t\d{2}-\d{2}-\d{2}-\d{3}z_STALE\.csv$/);
  
  // Verify the download still contains CSV content despite being stale
  const downloadPath = await download.path();
  const fs = await import('node:fs');
  const csvContent = fs.readFileSync(downloadPath, 'utf8');
  
  // Verify CSV structure and data are still present
  expect(csvContent).toContain('Table,Reads,Creates,Updates,Deletes,Total,Threshold');
  expect(csvContent).toContain('customer');
});

test('export with session filter includes session in filename', async ({ page }) => {
  await connectAndReachMonitor(page);
  
  // Filter to a specific session
  await page.getByRole('combobox', { name: 'Session selector' }).selectOption('101');
  await expect(page.locator('table.activity-table tbody tr').first()).toContainText('77');
  
  // Set up download listener to capture the download
  const downloadPromise = page.waitForEvent('download');
  
  // Click the export button
  await page.getByRole('button', { name: '↓ Export' }).click();
  
  // Wait for download to start
  const download = await downloadPromise;
  
  // Verify the filename includes session identifier
  const sessionFilename = download.suggestedFilename();
  expect(sessionFilename).toMatch(/^tablescope_local-mock_sports2000_since_reset_session-101_\d{4}-\d{2}-\d{2}t\d{2}-\d{2}-\d{2}-\d{3}z\.csv$/);
  
  // Verify the download contains the numbers of session 101
  const downloadPath = await download.path();
  const fs = await import('node:fs');
  const csvContent = fs.readFileSync(downloadPath, 'utf8');
  
  expect(csvContent.split('\n').slice(1)).toEqual([
    'customer,70,2,5,0,77,None',
    'order,20,1,1,0,22,None',
    'invoice,0,0,0,0,0,None'
  ]);
});

test('threshold panel keyboard shortcuts work with autofocus', async ({ page }) => {
  await connectAndReachMonitor(page);

  // Open threshold panel
  await page.getByRole('button', { name: 'Thresholds' }).click();
  await expect(page.locator('#threshold-panel')).toBeVisible();

  const columnSelect = page.locator('#threshold-panel').getByRole('combobox').first();
  await expect(columnSelect).toBeFocused();

  // Test Escape key closes modal
  await page.keyboard.press('Escape');
  await expect(page.locator('#threshold-panel')).not.toBeVisible();

  // Reopen and verify Enter saves from focused modal controls
  await page.getByRole('button', { name: 'Thresholds' }).click();
  await expect(page.locator('#threshold-panel')).toBeVisible();
  await expect(columnSelect).toBeFocused();
  await page.locator('#threshold-panel').getByRole('spinbutton', { name: 'Limit' }).fill('50');
  await columnSelect.focus();
  await page.keyboard.press('Enter');
  await expect(page.locator('#threshold-panel').getByText('Warning · Total')).toBeVisible();

  // Close with Escape to clean up
  await page.keyboard.press('Escape');
  await expect(page.locator('#threshold-panel')).not.toBeVisible();
});

test('server selector modal keyboard shortcuts work with autofocus', async ({ page }) => {
  await page.goto('/servers');

  // Open add server modal
  await page.getByRole('button', { name: 'Add server' }).click();
  await expect(page.locator('.maintenance-modal-backdrop')).toBeVisible();
  await expect(page.locator('app-server-form-dialog')).toBeVisible();

  const nameInput = page.getByRole('textbox', { name: 'Name' });
  await expect(nameInput).toBeFocused();

  // Test Escape key closes modal
  await page.keyboard.press('Escape');
  await expect(page.locator('.maintenance-modal-backdrop')).not.toBeVisible();
  await expect(page.locator('app-server-form-dialog')).not.toBeVisible();

  // Reopen and test Enter key submits form from focused input
  await page.getByRole('button', { name: 'Add server' }).click();
  await expect(page.locator('.maintenance-modal-backdrop')).toBeVisible();
  await expect(page.locator('app-server-form-dialog')).toBeVisible();

  // Fill in form data
  await page.getByRole('textbox', { name: 'Name' }).fill('Test Server');
  await page.getByRole('textbox', { name: 'Base URL' }).fill('http://localhost:3001');
  await page.getByRole('textbox', { name: 'Description' }).fill('Test description');

  // Verify the submit button is enabled before submitting via keyboard
  const saveButton = page.locator('app-server-form-dialog button[type="submit"]');
  await expect(saveButton).toBeEnabled();

  await page.getByRole('textbox', { name: 'Base URL' }).focus();
  await page.keyboard.press('Enter');

  // Verify server was added and modal closed
  await expect(page.locator('.maintenance-modal-backdrop')).not.toBeVisible();
  await expect(page.locator('app-server-form-dialog')).not.toBeVisible();
  await expect(page.getByRole('heading', { name: 'Test Server' }).first()).toBeVisible();
});

test('enter presses the default button in the remove dialog', async ({ page, browserName }) => {
  await addServer(page);
  const server = page.getByRole('heading', { name: 'Local Mock' });
  const dialog = page.getByRole('dialog', { name: 'Remove server' });

  // Cancel is the default, so enter keeps the server
  await page.getByRole('button', { name: 'Remove', exact: true }).click();
  await expect(dialog.getByRole('button', { name: 'Cancel' })).toBeFocused();
  await page.keyboard.press('Enter');
  await expect(dialog).not.toBeVisible();
  await expect(server).toBeVisible();

  // Moving to Remove first is a deliberate choice
  await page.getByRole('button', { name: 'Remove', exact: true }).click();
  await expect(dialog.getByRole('button', { name: 'Cancel' })).toBeFocused();
  // Safari on a Mac skips buttons unless Option is held
  await page.keyboard.press(browserName === 'webkit' && process.platform === 'darwin' ? 'Alt+Tab' : 'Tab');
  await expect(dialog.getByRole('button', { name: 'Remove', exact: true })).toBeFocused();
  await page.keyboard.press('Enter');
  await expect(dialog).not.toBeVisible();
  await expect(server).not.toBeVisible();
});

test('dialogs keep the keyboard focus inside and give it back', async ({ page }) => {
  await connectAndReachMonitor(page);
  const thresholds = page.getByRole('button', { name: 'Thresholds' });
  await thresholds.click();
  const dialog = page.getByRole('dialog', { name: 'Threshold rules' });
  await expect(dialog.getByRole('combobox', { name: 'Column' })).toBeFocused();

  // More presses than the dialog has controls. Past the last one the browser takes the focus, never the page
  for (let press = 0; press < 12; press++) {
    await page.keyboard.press('Tab');
    expect(await page.evaluate(() => {
      const { activeElement } = globalThis.document;
      return activeElement === globalThis.document.body || activeElement?.closest('dialog') !== null;
    })).toBe(true);
  }

  await page.keyboard.press('Escape');
  await expect(dialog).not.toBeVisible();
  await expect(thresholds).toBeFocused();

  // Removing a server also removes the button that opened the dialog
  await page.getByRole('link', { name: 'Servers' }).click();
  await page.getByRole('button', { name: 'Remove', exact: true }).click();
  await page.getByRole('dialog', { name: 'Remove server' }).getByRole('button', { name: 'Remove', exact: true }).click();
  await expect(page.getByRole('button', { name: 'Add server' })).toBeFocused();
});

test('keyboard shortcuts do not interfere with form inputs', async ({ page }) => {
  await connectAndReachMonitor(page);

  // Open threshold panel
  await page.getByRole('button', { name: 'Thresholds' }).click();
  await expect(page.locator('#threshold-panel')).toBeVisible();

  // Focus on form input and type spaces (should not close modal)
  await page.locator('#threshold-panel').getByRole('spinbutton', { name: 'Limit' }).focus();
  await page.keyboard.type('50');
  await expect(page.locator('#threshold-panel')).toBeVisible();
  
  // Press Space while focused on input (should not close modal)
  await page.keyboard.press('Space');
  await expect(page.locator('#threshold-panel')).toBeVisible();
  
  // Press Enter while focused on input (should not close modal)
  await page.keyboard.press('Enter');
  await expect(page.locator('#threshold-panel')).toBeVisible();
});

test('enter on threshold close button closes modal without saving', async ({ page }) => {
  await connectAndReachMonitor(page);

  await page.getByRole('button', { name: 'Thresholds' }).click();
  await expect(page.locator('#threshold-panel')).toBeVisible();

  const thresholdRuleItems = page.locator('#threshold-panel .threshold-rule-item');
  const initialRuleCount = await thresholdRuleItems.count();

  // Make form saveable so accidental Enter-save would be observable
  await page.locator('#threshold-panel').getByRole('spinbutton', { name: 'Limit' }).fill('50');

  const closeButton = page.getByRole('button', { name: 'Close threshold rules' });
  await closeButton.focus();
  await page.keyboard.press('Enter');
  await expect(page.locator('#threshold-panel')).not.toBeVisible();

  await page.getByRole('button', { name: 'Thresholds' }).click();
  await expect(page.locator('#threshold-panel')).toBeVisible();
  await expect(thresholdRuleItems).toHaveCount(initialRuleCount);
});

test('index activity shows which indexes were read, and is remembered', async ({ page }) => {
  await connectAndReachMonitor(page);
  await expect(page.getByRole('button', { name: 'Indexes of customer' })).toHaveCount(0);

  const row = page.locator('table.activity-table tbody tr', { hasText: 'customer' }).first();
  const height = async (): Promise<number> => {
    const box = await row.boundingBox();
    return box?.height ?? 0;
  };
  const heightWithoutIndexes = await height();

  await page.getByRole('checkbox', { name: 'Index activity' }).check();
  await expect(page.getByRole('button', { name: 'Indexes of customer' })).toBeVisible();
  expect(await height()).toBe(heightWithoutIndexes);
  await page.getByRole('button', { name: 'Indexes of customer' }).press('Enter');
  // The toolbar with both toggles wraps, so that the page does not scroll sideways
  expect(await page.evaluate(() => globalThis.document.documentElement.scrollWidth - globalThis.innerWidth)).toBeLessThanOrEqual(0);

  const indexes = page.getByRole('table', { name: 'Indexes of customer' });
  await expect(indexes.getByRole('rowheader')).toHaveText([/Name/u, /CustNum/u, /Comments/u]);
  await expect(indexes.getByRole('row', { name: /Comments/u })).toContainText('not counted');

  // The mark is spelled out for the pointer and for the keyboard, and Escape closes the tooltip
  const mark = indexes.getByRole('button', { name: 'primary, unique' });
  const tooltip = indexes.locator('.index-mark__tooltip');
  await expect(tooltip).toBeHidden();
  await mark.hover();
  await expect(tooltip).toBeVisible();
  await tooltip.hover();
  await expect(tooltip).toBeVisible();
  await page.mouse.move(0, 0);
  await expect(tooltip).toBeHidden();
  await mark.focus();
  await expect(tooltip).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(tooltip).toBeHidden();

  await page.getByRole('checkbox', { name: 'Hide inactive' }).check();
  await expect(indexes.getByRole('rowheader')).toHaveCount(2);
  await expect(page.getByText('does not count 1 of the indexes')).toBeVisible();

  await page.getByRole('link', { name: 'Servers' }).click();
  await page.getByRole('button', { name: 'Connect' }).click();
  await expect(page.getByRole('checkbox', { name: 'Index activity' })).toBeChecked();
  await expect(indexes).toBeVisible();
});

test('the toolbar stays on one row on a wide screen', async ({ page }) => {
  await connectAndReachMonitor(page);
  await page.getByRole('checkbox', { name: 'Index activity' }).check();

  for (const width of [1101, 1280]) {
    await page.setViewportSize({ width, height: 800 });
    const search = await page.getByRole('searchbox').or(page.getByPlaceholder('Filter tables…')).first().boundingBox();
    const exportButton = await page.getByRole('button', { name: '↓ Export' }).boundingBox();
    expect(Math.abs((search?.y ?? 0) - (exportButton?.y ?? Number.MAX_SAFE_INTEGER))).toBeLessThan(4);
    const overflow = await page.evaluate(() => globalThis.document.documentElement.scrollWidth - globalThis.document.documentElement.clientWidth);
    expect(overflow).toBe(0);
  }
});

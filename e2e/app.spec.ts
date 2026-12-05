import { test, expect } from './fixtures';
import { readFileSync } from 'node:fs';
const legacy = JSON.parse(
  readFileSync(
    new URL('../tests/fixtures/legacy-v1.json', import.meta.url),
    'utf8',
  ),
);
import fs from 'node:fs/promises';
const origin = 'http://quest.local';
test('domain health updates at midnight and heals at 7 a.m. without duplicates after reload', async ({
  page,
}) => {
  await page.clock.install({ time: new Date('2026-11-25T04:58:00Z') });
  await page.addInitScript((data) => {
    if (!localStorage.getItem('quest-character-v2'))
      localStorage.setItem('quest-character-v1', JSON.stringify(data));
  }, legacy);
  await page.goto(origin + '/#/home');
  await page.getByRole('button', { name: 'Menu', exact: true }).click();
  await page.getByRole('link', { name: 'Domain Health', exact: true }).click();
  const shelter = page.getByRole('meter', {
    name: 'Financial health',
    exact: true,
  });
  const mental = page.getByRole('meter', {
    name: 'Mental health',
    exact: true,
  });
  await expect(shelter).toHaveAttribute('value', '100');
  await expect(mental).toHaveAttribute('value', '100');
  await page.clock.fastForward('02:00');
  await expect(shelter).toHaveAttribute('value', '97');
  await expect(mental).toHaveAttribute('value', '98');
  await page.getByRole('button', { name: 'Edit healing' }).click();
  await page.getByLabel('Financial healing (HP)', { exact: true }).fill('1');
  await page.getByRole('button', { name: 'Save healing' }).click();
  await page.clock.fastForward('07:00:00');
  await expect(shelter).toHaveAttribute('value', '98');
  await expect(mental).toHaveAttribute('value', '100');
  await page.reload();
  await expect(shelter).toHaveAttribute('value', '98');
  await page
    .getByRole('navigation')
    .getByRole('link', { name: 'Home', exact: true })
    .click();
  await expect(
    page.getByRole('button', { name: 'Financial health', exact: true }),
  ).toHaveAccessibleDescription('98 of 100 HP');
  await expect(
    page.getByText('Damage: −3 Financial', { exact: true }),
  ).toBeVisible();
});

test('validates and saves monthly costs and home HP independently', async ({
  page,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto(origin + '/#/home');
  await page
    .getByRole('button', { name: 'Financial health', exact: true })
    .click();
  await page
    .getByRole('navigation')
    .getByRole('link', { name: 'Life Stats' })
    .click();
  await page.getByRole('button', { name: 'Edit Monthly Cost Targets' }).click();
  const costs = page.getByRole('dialog', { name: 'Edit Monthly Cost Targets' });
  const subscriptions = costs.getByLabel('Subscriptions ($)', { exact: true });
  await subscriptions.fill('-2');
  await costs.getByRole('button', { name: 'Save stats' }).click();
  await expect(costs).toBeVisible();
  await subscriptions.fill('21.125');
  expect(
    await subscriptions.evaluate(
      (field: HTMLInputElement) => field.validity.stepMismatch,
    ),
  ).toBe(true);
  await subscriptions.fill('21.19');
  await costs.getByLabel('Utilities ($)', { exact: true }).fill('125.50');
  await costs.getByRole('button', { name: 'Save stats' }).click();
  await page.getByRole('button', { name: 'Edit Home' }).click();
  const home = page.getByRole('dialog', { name: 'Edit Home' });
  const stock = home.getByLabel('Stock (total HP)', { exact: true });
  await stock.fill('-1');
  await home.getByRole('button', { name: 'Save stats' }).click();
  await expect(home).toBeVisible();
  await stock.fill('9.5');
  expect(
    await stock.evaluate(
      (field: HTMLInputElement) => field.validity.stepMismatch,
    ),
  ).toBe(true);
  await stock.fill('150');
  await home.getByRole('button', { name: 'Save stats' }).click();
  await page.reload();
  await expect(
    page
      .getByRole('region', { name: 'Monthly Cost Targets' })
      .getByText('$21.19', { exact: true }),
  ).toBeVisible();
  await expect(
    page
      .getByRole('region', { name: 'Monthly Cost Targets' })
      .getByText('$125.50', { exact: true }),
  ).toBeVisible();
  await expect(
    page
      .getByRole('region', { name: 'Home', exact: true })
      .getByText('150 HP total', { exact: true }),
  ).toBeVisible();
});

test('About saves optional names and a photo independently', async ({
  page,
}) => {
  await page.goto(origin + '/#/about');
  await expect(page.getByRole('textbox')).toHaveCount(2);
  await expect(page.getByRole('button', { name: 'Export backup' })).toHaveCount(
    0,
  );
  const save = page.getByRole('button', { name: 'Save profile' });
  await save.click();
  await expect(page.getByRole('status')).toHaveText('Profile saved.');

  const image = await page.evaluate(() => {
    const canvas = document.createElement('canvas');
    canvas.width = 20;
    canvas.height = 30;
    return canvas.toDataURL('image/png');
  });
  await page.getByLabel('Full-body photo (optional)').setInputFiles({
    name: 'portrait.png',
    mimeType: 'image/png',
    buffer: Buffer.from(image.split(',')[1], 'base64'),
  });
  await save.click();
  await expect(
    page.getByRole('button', { name: 'Remove current photo' }),
  ).toBeVisible();
  await page.getByRole('link', { name: 'Home', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'Adventurer' })).toBeVisible();
  await expect(page.locator('img.character-icon')).toHaveAttribute(
    'src',
    image,
  );
});

test('resizes large portrait uploads and rejects files over 10 MB', async ({
  page,
}) => {
  await page.goto(origin + '/#/about');
  const photo = await page.evaluate(() => {
    const canvas = document.createElement('canvas');
    canvas.width = 1200;
    canvas.height = 1800;
    const ctx = canvas.getContext('2d')!;
    const pixels = ctx.createImageData(canvas.width, canvas.height);
    let seed = 12345;
    for (let i = 0; i < pixels.data.length; i += 4) {
      seed ^= seed << 13;
      seed ^= seed >>> 17;
      seed ^= seed << 5;
      pixels.data[i] = seed & 255;
      pixels.data[i + 1] = (seed >>> 8) & 255;
      pixels.data[i + 2] = (seed >>> 16) & 255;
      pixels.data[i + 3] = 255;
    }
    ctx.putImageData(pixels, 0, 0);
    return canvas.toDataURL('image/png').split(',')[1];
  });
  const buffer = Buffer.from(photo, 'base64');
  expect(buffer.length).toBeGreaterThan(5 * 1024 * 1024);
  expect(buffer.length).toBeLessThanOrEqual(10 * 1024 * 1024);
  const picker = page.getByLabel('Full-body photo (optional)');
  await picker.setInputFiles({
    name: 'large.png',
    mimeType: 'image/png',
    buffer,
  });
  await page.getByRole('button', { name: 'Save profile' }).click();
  await expect(
    page.getByRole('button', { name: 'Remove current photo' }),
  ).toBeVisible();
  await picker.setInputFiles({
    name: 'too-large.png',
    mimeType: 'image/png',
    buffer: Buffer.alloc(10 * 1024 * 1024 + 1),
  });
  await page.getByRole('button', { name: 'Save profile' }).click();
  await expect(page.getByRole('alert')).toContainText('up to 10 MB');
  await page.reload();
  await page
    .getByRole('button', { name: 'Physical health', exact: true })
    .click();
  await page
    .getByRole('navigation')
    .getByRole('link', { name: 'Phys. Stats' })
    .click();
  const portrait = page.getByRole('img', {
    name: 'Full-body character portrait',
  });
  await expect(portrait).toHaveAttribute('src', /^data:image\/jpeg;base64,/);
  const dimensions = await portrait.evaluate(
    async (element: HTMLImageElement) => {
      await element.decode();
      return [element.naturalWidth, element.naturalHeight];
    },
  );
  expect(dimensions).toEqual([853, 1280]);
});

test('saves mental stats and a log with one sentiment per entry', async ({
  page,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto(origin + '/#/home');
  await page
    .getByRole('button', { name: 'Mental health', exact: true })
    .click();
  await page
    .getByRole('navigation')
    .getByRole('link', { name: 'Mntl. Stats', exact: true })
    .click();
  await page.getByRole('button', { name: 'Log', exact: true }).click();
  const form = page.getByRole('dialog', { name: 'Log a mental status' });
  await expect(form.getByLabel('Title', { exact: true })).toHaveCSS(
    'font-size',
    '16px',
  );
  await expect(form.getByLabel('Description')).toHaveCSS('font-size', '16px');
  await expect(form.getByRole('radio')).toHaveCount(3);
  await expect(form.getByRole('radio', { name: 'Neutral' })).toBeChecked();
  await form.getByRole('radio', { name: 'Positive' }).check();
  await expect(form.getByRole('radio', { name: 'Neutral' })).not.toBeChecked();
  await form.getByLabel('Title', { exact: true }).fill('Reading session');
  await form.getByLabel('Description').fill('Finished a chapter.');
  await form.getByRole('button', { name: 'Save log' }).click();
  await page
    .getByRole('button', { name: 'Edit Activity Weekly Average', exact: true })
    .click();
  const editor = page.getByRole('dialog', {
    name: 'Edit Activity Weekly Average',
  });
  await expect(editor.getByLabel('Focus*', { exact: true })).toHaveCount(0);
  await editor.getByLabel('Reading Hours', { exact: true }).fill('1.5 h');
  await editor.getByRole('button', { name: 'Save stats' }).click();
  await page
    .getByRole('button', { name: 'Edit Mental Stats', exact: true })
    .click();
  const mental = page.getByRole('dialog', {
    name: 'Edit Mental Stats',
    exact: true,
  });
  await mental.getByLabel('Focus*', { exact: true }).fill('80%');
  await mental.getByRole('button', { name: 'Save stats' }).click();
  await page.reload();
  await expect(
    page.getByRole('region', { name: 'Stats', exact: true }).getByText('1.5 h'),
  ).toBeVisible();
  await expect(
    page.getByRole('region', { name: 'Stats', exact: true }).getByText('80%'),
  ).toBeVisible();
  const log = page.getByRole('region', { name: 'Log', exact: true });
  await expect(log.getByRole('listitem')).toContainText('Reading session');
  await expect(log.getByRole('listitem')).toContainText('positive');
  await expect(log.getByRole('listitem')).toContainText('Finished a chapter.');
});

test('logs a portrait status and saves physical stats across reloads', async ({
  page,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.clock.setFixedTime(new Date('2026-11-24T15:00:00Z'));
  await page.goto(origin + '/#/home');
  await page
    .getByRole('button', { name: 'Physical health', exact: true })
    .click();
  await page
    .getByRole('navigation')
    .getByRole('link', { name: 'Phys. Stats' })
    .click();
  await expect(
    page.getByRole('heading', { name: 'Phys. Stats' }),
  ).toBeVisible();
  const portrait = page.getByRole('region', { name: 'Body status portrait' });
  await expect(portrait.getByRole('button')).toHaveText([
    'Head',
    'Torso',
    'Right arm',
    'Left arm',
    'Right leg',
    'Left leg',
  ]);
  await portrait
    .getByRole('button', { name: 'Right arm', exact: true })
    .click();
  const dialog = page.getByRole('dialog', { name: 'Right arm status' });
  await dialog.getByLabel('Status message').fill('Sore after practice.');
  await dialog.getByRole('button', { name: 'Log status' }).click();
  await page.getByRole('button', { name: 'Edit General' }).click();
  const general = page.getByRole('dialog', { name: 'Edit General' });
  await general.getByLabel('Height', { exact: true }).fill('175 cm');
  await general.getByLabel('Weight', { exact: true }).fill('72 kg');
  await expect(
    general.getByLabel('Strength (arms)', { exact: true }),
  ).toHaveCount(0);
  await general.getByRole('button', { name: 'Save stats' }).click();
  await page.getByRole('button', { name: 'Edit Physical Stats' }).click();
  const editor = page.getByRole('dialog', { name: 'Edit Physical Stats' });
  await expect(editor.getByLabel('Height', { exact: true })).toHaveCount(0);
  await editor.getByLabel('Strength (arms)', { exact: true }).fill('8 reps');
  await editor.getByRole('button', { name: 'Save stats' }).click();
  await page.reload();
  const stats = page.getByRole('region', { name: 'Stats', exact: true });
  await expect(stats.getByText('8 reps')).toBeVisible();
  const units = stats.getByRole('switch', { name: 'Metric units' });
  await expect(units).toHaveText('Imperial');
  await expect(stats.getByText('5 ft 8.9 in')).toBeVisible();
  await expect(stats.getByText('158.7 lb')).toBeVisible();
  await units.click();
  await expect(units).toHaveText('Metric');
  await expect(stats.getByText('175 cm')).toBeVisible();
  await expect(stats.getByText('72 kg')).toBeVisible();
  await page.reload();
  await expect(units).toHaveAttribute('aria-checked', 'true');
  const log = page.getByRole('region', { name: 'Status log' });
  await expect(log.getByRole('listitem')).toContainText('Right arm');
  await expect(log.getByRole('listitem')).toContainText('Sore after practice.');
  await expect(log.locator('time')).toHaveAttribute(
    'datetime',
    '2026-11-24T15:00:00.000Z',
  );
});

test('opens the Stats shortcut with one press and dismisses it', async ({
  page,
}) => {
  await page.goto(origin + '/#/home');
  const mental = page.getByRole('button', { name: 'Mental health' });
  const shortcut = page.getByRole('link', { name: 'Mntl. Stats' });
  await mental.click();
  await expect(mental).toHaveAttribute('aria-expanded', 'true');
  await expect(shortcut).toBeVisible();
  await expect(page.getByRole('meter')).toHaveCount(0);
  await shortcut.press('Escape');
  await expect(mental).toBeFocused();
  await expect(shortcut).toHaveCount(0);
  await mental.press('Enter');
  await shortcut.click();
  await expect(page).toHaveURL(/#\/mental$/);
});

test.describe('touch navigation', () => {
  test.use({
    hasTouch: true,
    isMobile: true,
    viewport: { width: 390, height: 844 },
  });

  test('opens the About tray on tap', async ({ page }) => {
    await page.goto(origin + '/#/home');
    const menu = page.getByRole('button', { name: 'Menu', exact: true });
    const about = page.getByRole('link', { name: 'About', exact: true });
    await expect(about).toBeHidden();
    await menu.tap();
    await expect(menu).toHaveAttribute('aria-expanded', 'true');
    await expect(page).toHaveURL(/#\/home$/);
    await about.tap();
    await expect(page).toHaveURL(/#\/about$/);
    await expect(menu).toHaveAttribute('aria-expanded', 'false');
  });

  test('filters the vertical loadout, quick-adds a habit, and edits and completes by swiping', async ({
    page,
  }) => {
    await page.setViewportSize({ width: 390, height: 440 });
    await page.clock.setFixedTime(new Date('2026-11-24T15:00:00Z'));
    await page.addInitScript(
      (data) =>
        localStorage.setItem('quest-character-v1', JSON.stringify(data)),
      legacy,
    );
    await page.goto(origin + '/#/home');
    const today = page.getByRole('region', { name: 'Quest loadout' });
    const rows = today.getByRole('article');
    await expect(rows).toHaveCount(3);
    await expect(rows.first()).toContainText('Finish the bathroom trim');
    await expect(
      today
        .getByRole('region', { name: 'Today', exact: true })
        .getByRole('heading'),
    ).toHaveText('Today · 2');
    await expect(rows.first()).toContainText('Damage: 0 Financial');
    await expect(today.getByText(/overdue/i)).toHaveCount(0);
    await expect(today.locator('time')).toHaveCount(0);
    await expect(
      today
        .getByRole('region', { name: 'Upcoming', exact: true })
        .getByRole('heading'),
    ).toHaveText('Upcoming · 1');
    expect(
      await rows.first().evaluate((row) => {
        const list = row.parentElement!.parentElement!;
        return list.scrollHeight > list.clientHeight;
      }),
    ).toBe(true);
    await page.setViewportSize({ width: 390, height: 520 });
    const questsFilter = today.getByRole('button', {
      name: 'Quests',
      exact: true,
    });
    const habitsFilter = today.getByRole('button', {
      name: 'Habits',
      exact: true,
    });
    await expect(questsFilter).toHaveAttribute('aria-pressed', 'false');
    await expect(habitsFilter).toHaveAttribute('aria-pressed', 'false');
    await habitsFilter.tap();
    await expect(rows).toHaveCount(0);
    await today.getByRole('button', { name: 'Add task' }).tap();
    await page.getByText('Due date', { exact: true }).click();
    await expect(page.getByLabel('Deadline', { exact: true })).toHaveValue(
      '2026-11-24',
    );
    await expect(page.getByLabel('Title', { exact: true })).toHaveCSS(
      'font-size',
      '16px',
    );
    await page.getByLabel('Title', { exact: true }).fill('Take a walk');
    await page.getByRole('radio', { name: 'Habit', exact: true }).check();
    await page.getByRole('button', { name: 'Create Habit' }).click();
    await expect(rows).toHaveCount(1);
    await expect(
      rows
        .filter({ hasText: 'Take a walk' })
        .getByRole('img', { name: 'Habit' }),
    ).toBeVisible();
    await questsFilter.click();
    await expect(rows).toHaveCount(3);
    await questsFilter.click();
    await expect(rows).toHaveCount(4);
    const quest = today.getByRole('button', {
      name: /Complete Finish the (bathroom|hallway) trim/,
    });
    const box = await quest.boundingBox();
    if (!box) throw new Error('Quest row not visible');
    const client = await page.context().newCDPSession(page);
    const y = Math.round(box.y + box.height / 2);
    async function swipe(fraction: number) {
      const startX = Math.round(box!.x + (fraction < 0 ? box!.width - 24 : 24));
      await client.send('Input.dispatchTouchEvent', {
        type: 'touchStart',
        touchPoints: [{ x: startX, y }],
      });
      for (const step of [0.2, 0.4, 0.6, 0.8, 1]) {
        const x = Math.round(startX + box!.width * fraction * step);
        await client.send('Input.dispatchTouchEvent', {
          type: 'touchMove',
          touchPoints: [{ x, y }],
        });
      }
      await client.send('Input.dispatchTouchEvent', {
        type: 'touchEnd',
        touchPoints: [],
      });
    }
    await swipe(0.4);
    await expect(quest).toHaveCSS('transform', 'none');
    await expect(rows).toHaveCount(4);
    await expect(page.getByRole('dialog')).toHaveCount(0);
    await swipe(-0.3);
    await expect(quest).toHaveCSS('transform', 'none');
    await expect(page.getByRole('dialog')).toHaveCount(0);
    await swipe(-0.45);
    const edit = page.getByRole('dialog', { name: 'Edit quest' });
    await expect(edit.getByLabel('Title', { exact: true })).toHaveValue(
      'Finish the bathroom trim',
    );
    await edit
      .getByLabel('Title', { exact: true })
      .fill('Finish the hallway trim');
    await edit.getByRole('button', { name: 'Save changes' }).click();
    await expect(edit).toHaveCount(0);
    await expect(quest).toHaveText(/Finish the hallway trim/);
    await swipe(0.7);
    const reward = page.getByRole('dialog', { name: 'Quest complete' });
    await expect(
      reward.getByRole('progressbar', { name: 'General experience' }),
    ).toBeVisible();
    await reward.getByRole('button', { name: 'Done', exact: true }).click();
    await expect(rows).toHaveCount(3);
    await expect(page).toHaveURL(/#\/home$/);
    await today
      .getByRole('button', { name: 'Complete Take a walk', exact: true })
      .press('Enter');
    await page.getByRole('button', { name: 'Confirm completion' }).click();
    const habitReward = page.getByRole('dialog', {
      name: 'Habit complete',
      exact: true,
    });
    await habitReward
      .getByRole('button', { name: 'Done', exact: true })
      .click();
    const upcoming = today.getByRole('region', {
      name: 'Upcoming',
      exact: true,
    });
    await expect(
      upcoming.getByRole('button', {
        name: 'Complete Take a walk',
        exact: true,
      }),
    ).toHaveCount(1);
    await page.reload();
    await expect(
      upcoming.getByRole('button', {
        name: 'Complete Take a walk',
        exact: true,
      }),
    ).toHaveCount(1);
    const walk = await page.evaluate(() =>
      JSON.parse(localStorage.getItem('quest-character-v2')!).quests.filter(
        (quest: { title: string }) => quest.title === 'Take a walk',
      ),
    );
    expect(walk).toHaveLength(2);
    expect(walk[0].completedAt).toEqual(expect.any(Number));
    expect(walk[1].deadline).toBe(new Date('2026-11-26T04:59:00Z').getTime());
    expect(walk[1].completedAt).toBeUndefined();
  });
});

test('fresh profile, class, skill, quests, XP, counts and reload', async ({
  page,
}) => {
  await page.goto(origin + '/#/home');
  await expect(
    page.getByRole('heading', { name: 'Adventurer', exact: true }),
  ).toBeVisible();
  await expect(
    page.getByRole('region', { name: 'Quest loadout' }).getByRole('article'),
  ).toHaveCount(0);
  await page.getByRole('button', { name: 'Menu', exact: true }).click();
  await page.getByRole('link', { name: 'About', exact: true }).click();
  await page.getByLabel('First name').fill('Taylor');
  await page.getByLabel('Last name').fill('Quest');
  await page.getByRole('button', { name: 'Save profile' }).click();
  await page.getByRole('button', { name: 'Menu', exact: true }).click();
  await page.getByRole('link', { name: 'Classes', exact: true }).click();
  await page.getByRole('button', { name: '+ New class', exact: true }).click();
  await page.getByLabel('Class name').fill('Writer');
  await page
    .getByRole('combobox', { name: 'Category', exact: true })
    .selectOption('artistic');
  await page.getByRole('button', { name: 'Create Class', exact: true }).click();
  await page.getByLabel('New skill for Writer').fill('Stories');
  await page.getByRole('button', { name: '+ Add skill', exact: true }).click();
  await page.locator('#portrait-quest-badge').click();
  await page.getByRole('button', { name: '+ New quest', exact: true }).click();
  await page.getByLabel('Title', { exact: true }).fill('Write a scene');
  await page.getByText('Class and skill', { exact: true }).click();
  await page
    .getByRole('combobox', { name: 'Skill', exact: true })
    .selectOption({ label: 'Stories' });
  await page.getByText('Due date', { exact: true }).click();
  await page.getByLabel('Deadline', { exact: true }).fill('2027-05-01');
  await page.getByText('Size, reward, and damage', { exact: true }).click();
  await page.getByRole('checkbox', { name: 'Mental health' }).uncheck();
  await page.getByRole('button', { name: 'Create Quest', exact: true }).click();
  await expect(page.locator('#portrait-quest-count')).toHaveText('1');
  await page.getByRole('button', { name: '+ New quest', exact: true }).click();
  await page.getByLabel('Title', { exact: true }).fill('Read a story');
  await page.getByRole('button', { name: 'Create Quest', exact: true }).click();
  await page
    .getByRole('button', { name: 'Edit Read a story', exact: true })
    .click();
  const editQuest = page.getByRole('dialog', {
    name: 'Edit quest',
    exact: true,
  });
  await expect(editQuest.getByLabel('Title', { exact: true })).toHaveValue(
    'Read a story',
  );
  await editQuest
    .getByLabel('Title', { exact: true })
    .fill('Read another story');
  await editQuest
    .getByRole('button', { name: 'Save changes', exact: true })
    .click();
  await expect(page.locator('#portrait-quest-count')).toHaveText('2');
  await page.reload();
  await expect(
    page.getByRole('heading', { name: 'Write a scene' }),
  ).toBeVisible();
  const completeScene = page.getByRole('button', {
    name: 'Complete Write a scene',
    exact: true,
  });
  await completeScene.click();
  await expect(
    page.getByRole('button', { name: 'Cancel', exact: true }),
  ).toBeFocused();
  await page.getByRole('button', { name: 'Cancel', exact: true }).click();
  await expect(completeScene).toBeFocused();
  await expect(page.locator('#portrait-quest-count')).toHaveText('2');
  await completeScene.click();
  await page.getByRole('button', { name: 'Confirm completion' }).click();
  const reward = page.getByRole('dialog', { name: 'Quest complete' });
  await expect(reward.getByText('Stories · +100 XP')).toBeVisible();
  await expect(reward.getByText('Level 1 → 2')).toBeVisible();
  await expect(
    reward.getByRole('progressbar', { name: 'Stories experience' }),
  ).toHaveAttribute('aria-valuemax', '150');
  await reward.getByRole('button', { name: 'Done', exact: true }).click();
  await expect(page.locator('#portrait-quest-count')).toHaveText('1');
  await expect(
    page.getByRole('button', { name: 'Complete Read another story' }),
  ).toBeFocused();
  await page
    .getByRole('button', { name: 'Complete Read another story' })
    .click();
  await page.getByRole('button', { name: 'Confirm completion' }).click();
  await page.getByRole('button', { name: 'Done', exact: true }).click();
  await expect(page.locator('#portrait-quest-count')).toHaveText('0');
  await page.reload();
  const completedLog = page.getByRole('region', { name: /Completed quests/ });
  await expect(completedLog.getByRole('listitem')).toHaveCount(2);
  await expect(
    completedLog.getByText('Write a scene', { exact: true }),
  ).toBeVisible();
  await expect(
    completedLog.getByText('Read another story', { exact: true }),
  ).toBeVisible();
  await expect(page.getByRole('button', { name: /^Complete / })).toHaveCount(0);
  const saved = await page.evaluate(() =>
    JSON.parse(localStorage.getItem('quest-character-v2')!),
  );
  expect(
    saved.classes[0].skills.find((s: { name: string }) => s.name === 'Stories')
      .xp,
  ).toBe(100);
  expect(saved.classes[0].xp).toBe(200);
  await page.getByRole('button', { name: 'Menu', exact: true }).click();
  await page.getByRole('link', { name: 'Classes', exact: true }).click();
  await page.getByRole('button', { name: 'Edit class Writer' }).click();
  await page.getByLabel('Class name').fill('Author');
  await page.getByLabel('Class level').fill('4');
  await page.getByRole('button', { name: 'Save class' }).click();
  await page.getByRole('button', { name: 'Edit skill Stories' }).click();
  await page.getByLabel('Skill name').fill('Fiction');
  await page.getByLabel('Skill level').fill('3');
  await page.getByRole('button', { name: 'Save skill' }).click();
  await page.reload();
  const author = page.getByRole('article').filter({
    has: page.getByRole('heading', { name: 'Author', exact: true }),
  });
  await expect(author.getByText('Level 4', { exact: true })).toBeVisible();
  await expect(author.getByText('Level 3', { exact: true })).toBeVisible();
  await expect(
    author.getByRole('progressbar', { name: 'Fiction experience' }),
  ).toHaveAttribute('aria-valuemax', '225');
  await page.getByRole('link', { name: 'Home', exact: true }).click();
  await expect(
    page.getByRole('heading', { name: 'Taylor Quest', exact: true }),
  ).toBeVisible();
  await page.reload();
  await expect(
    page.getByRole('region', { name: 'Quest loadout' }).getByRole('article'),
  ).toHaveCount(0);
});
test('migrates legacy saves and displays the quest loadout on desktop and mobile', async ({
  page,
}) => {
  await page.addInitScript(
    (data) => localStorage.setItem('quest-character-v1', JSON.stringify(data)),
    legacy,
  );
  await page.goto(origin + '/#/home');
  await expect(
    page.getByRole('region', { name: 'Quest loadout' }).getByRole('article'),
  ).toHaveCount(3);
  const migration = await page.evaluate(() => ({
    old: localStorage.getItem('quest-character-v1'),
    backup: localStorage.getItem('quest-character-v1-backup'),
    current: JSON.parse(localStorage.getItem('quest-character-v2')!),
  }));
  expect(migration.old).toBe(migration.backup);
  expect(migration.current.classes[0].skills[0].xp).toBe(640);
  expect(typeof migration.current.quests[0].classId).toBe('string');
  await expect(
    page.getByRole('heading', { name: 'Character details' }),
  ).toHaveCount(0);
  await expect(
    page.getByRole('heading', { name: 'Your next quests' }),
  ).toHaveCount(0);
  await expect(page.locator('main .topline, main .footer')).toHaveCount(0);
  await fs.mkdir('artifacts', { recursive: true });
  await page.screenshot({
    path: 'artifacts/quest-desktop.png',
    fullPage: true,
  });
  await expect(page.locator('#portrait-quest-badge')).toHaveCount(0);
  for (const width of [375, 320]) {
    await page.setViewportSize({ width, height: 812 });
    await expect(
      page.getByRole('button', { name: 'Add task', exact: true }),
    ).toBeVisible();
    expect(
      await page.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    ).toBe(true);
  }
  await page.setViewportSize({ width: 375, height: 812 });
  await page.screenshot({ path: 'artifacts/quest-mobile.png', fullPage: true });
  await expect(
    page
      .getByRole('navigation', { name: 'Main navigation' })
      .getByRole('link', { name: /quest/i }),
  ).toHaveCount(0);
  await page.getByRole('button', { name: 'Menu', exact: true }).press('Enter');
  await page.getByRole('link', { name: 'Quest Log', exact: true }).focus();
  await page.keyboard.press('Enter');
  await expect(
    page.getByRole('heading', { name: 'Your quests', exact: true }),
  ).toBeVisible();
  await page.getByRole('button', { name: '+ New quest' }).click();
  await expect(page.getByRole('dialog')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(page.getByRole('dialog')).not.toBeVisible();
  await expect(page.getByRole('button', { name: '+ New quest' })).toBeFocused();
});
test('hash navigation, history, reload and a repository subpath', async ({
  page,
}) => {
  await page.goto(origin + '/quest_huad/#/quests');
  await expect(
    page.getByRole('heading', { name: 'Your quests', exact: true }),
  ).toBeVisible();
  await page.getByRole('button', { name: 'Menu', exact: true }).click();
  await page.getByRole('link', { name: 'About', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'About you' })).toBeFocused();
  await page.goBack();
  await expect(
    page.getByRole('heading', { name: 'Your quests', exact: true }),
  ).toBeVisible();
  await page.goForward();
  await page.reload();
  await expect(page.getByRole('heading', { name: 'About you' })).toBeVisible();
  await page.goto(origin + '/quest_huad/#/missing');
  await expect(
    page.getByRole('heading', { name: 'Adventurer', exact: true }),
  ).toBeVisible();
});
test('explicit backup import recovers malformed data and supports export', async ({
  page,
}) => {
  await page.addInitScript(() => {
    if (!sessionStorage.getItem('seeded')) {
      localStorage.setItem('quest-character-v2', 'malformed original');
      sessionStorage.setItem('seeded', 'yes');
    }
  });
  await page.goto(origin + '/#/backups');
  await expect(page.getByRole('alert')).toContainText(
    'Automatic saving is paused',
  );
  await page.getByLabel('Import backup').setInputFiles({
    name: 'legacy.json',
    mimeType: 'application/json',
    buffer: Buffer.from(JSON.stringify(legacy)),
  });
  await page
    .getByRole('dialog')
    .getByRole('button', { name: 'Import backup', exact: true })
    .click();
  await expect(page.locator('#portrait-quest-count')).toHaveText('3');
  await expect(page.getByRole('alert')).not.toBeVisible();
  expect(
    await page.evaluate(() =>
      Object.keys(localStorage)
        .filter((k) => k.includes('before-import'))
        .map((k) => localStorage.getItem(k)),
    ),
  ).toContain('malformed original');
  const downloaded = page.waitForEvent('download');
  await page
    .getByRole('button', { name: 'Export backup', exact: true })
    .click();
  const download = await downloaded;
  expect(
    JSON.parse(await fs.readFile((await download.path())!, 'utf8')).version,
  ).toBe(2);
  await page.reload();
  await expect(page.locator('#portrait-quest-count')).toHaveText('3');
});
test('storage-denied sessions remain usable and clearly report the limitation', async ({
  page,
}) => {
  await page.addInitScript(() =>
    Object.defineProperty(window, 'localStorage', {
      get() {
        throw new Error('Storage denied');
      },
    }),
  );
  await page.goto(origin + '/#/home');
  await expect(
    page.getByRole('heading', { name: 'Adventurer', exact: true }),
  ).toBeVisible();
  await expect(page.getByRole('alert')).toContainText('Storage denied');
  await page.getByRole('button', { name: 'Menu', exact: true }).click();
  await page.getByRole('link', { name: 'About', exact: true }).click();
  await page.getByLabel('First name').fill('Session only');
  await page.getByRole('button', { name: 'Save profile' }).click();
  await page.getByRole('link', { name: 'Home', exact: true }).click();
  await expect(
    page.getByRole('heading', { name: 'Session only', exact: true }),
  ).toBeVisible();
});

test('quota failures preserve in-memory progress and allow backup export', async ({
  page,
}) => {
  await page.addInitScript(() => {
    Storage.prototype.setItem = function () {
      throw new DOMException('Storage full', 'QuotaExceededError');
    };
  });
  await page.goto(origin + '/#/about');
  await page.getByLabel('First name').fill('Unsaved progress');
  await page.getByRole('button', { name: 'Save profile' }).click();
  await expect(page.getByRole('alert')).toContainText(
    'Browser storage is unavailable',
  );
  await page.getByRole('link', { name: 'Manage backups' }).click();
  const pending = page.waitForEvent('download');
  await page
    .getByRole('button', { name: 'Export backup', exact: true })
    .click();
  const download = await pending;
  const backup = JSON.parse(
    await fs.readFile((await download.path())!, 'utf8'),
  );
  expect(backup.profile.firstName).toBe('Unsaved progress');
  expect(
    await page.evaluate(() => localStorage.getItem('quest-character-v2')),
  ).toBeNull();
});

test('prices shopping items by unit, averages matching packages, and saves manual estimates', async ({
  page,
}) => {
  await page.clock.setFixedTime(new Date('2026-12-05T15:00:00Z'));
  await page.route('https://api.bls.gov/**', async (route) => {
    expect(route.request().url()).toContain('APU0000708111');
    await route.fulfill({
      json: {
        status: 'REQUEST_SUCCEEDED',
        Results: {
          series: [{ data: [{ year: '2026', period: 'M10', value: '3.49' }] }],
        },
      },
    });
  });
  await page.route(
    'https://prices.openfoodfacts.org/api/v1/**',
    async (route) => {
      const url = new URL(route.request().url());
      if (url.pathname.endsWith('/products')) {
        await route.fulfill({
          json: {
            items:
              url.searchParams.get('product_name__like') === 'Cheerios'
                ? [
                    {
                      code: '0016000275263',
                      product_name: 'Cheerios',
                      quantity: '8.9 oz',
                    },
                    {
                      code: '0016000275157',
                      product_name: 'Multi Grain Cheerios',
                      quantity: '9 oz',
                    },
                  ]
                : [],
          },
        });
        return;
      }
      expect(url.searchParams.get('currency')).toBe('USD');
      expect(url.searchParams.get('location__osm_address_country_code')).toBe(
        'US',
      );
      const common = {
        date: '2026-11-20',
        currency: 'USD',
        price_per: null,
        duplicate_of: null,
      };
      await route.fulfill({
        json: {
          items: [
            { ...common, product_code: '0016000275263', price: 2.8 },
            { ...common, product_code: '0016000275263', price: 3.2 },
            {
              ...common,
              product_code: '0016000275263',
              price: 20,
              duplicate_of: 1,
            },
            {
              ...common,
              product_code: '0016000275263',
              price: 30,
              currency: 'CAD',
            },
            {
              ...common,
              product_code: '0016000275263',
              price: 30,
              price_per: 'KILOGRAM',
            },
            {
              ...common,
              product_code: '0016000275263',
              price: 30,
              date: '2024-11-20',
            },
            { ...common, product_code: '0016000275157', price: 5 },
          ],
        },
      });
    },
  );
  await page.goto(origin + '/#/home');
  await page.getByRole('link', { name: 'Shopping List' }).click();
  for (const name of ['Eggs', 'Cheerios', 'Paper clips']) {
    await page.getByLabel('Item to purchase').fill(name);
    await page.getByRole('button', { name: 'Add item' }).click();
  }
  await expect(page.getByText('$3.49', { exact: true })).toBeVisible();
  await expect(page.getByText('/ dozen', { exact: true })).toBeVisible();
  await expect(page.getByText('$3.00', { exact: true })).toBeVisible();
  await expect(page.getByText('Avg. of 2 prices · Nov 2026')).toBeVisible();
  await expect(page.getByText('No match found')).toBeVisible();
  await page.getByRole('button', { name: 'Set price for Paper clips' }).click();
  await page.getByLabel('Price (USD)').fill('12.50');
  await page.getByRole('button', { name: 'Save changes' }).click();
  await expect(page.getByText('$18.99', { exact: true })).toBeVisible();
  await page.reload();
  await expect(page.getByText('$18.99', { exact: true })).toBeVisible();
  await page.getByRole('checkbox', { name: 'Eggs' }).click();
  await expect(page.getByText('$15.50', { exact: true })).toBeVisible();
  await page.locator('summary').filter({ hasText: 'Purchased' }).click();
  await expect(page.getByRole('checkbox', { name: 'Eggs' })).toBeChecked();
});

test('keeps shopping items when prices are offline and retries without overwriting manual prices', async ({
  page,
}) => {
  const sources = 'https://prices.openfoodfacts.org/api/v1/**';
  let readyForPrice: (() => void) | undefined;
  const delayedPrice = new Promise<void>((resolve) => {
    readyForPrice = resolve;
  });
  let retryRequests = 0;

  await page.clock.setFixedTime(new Date('2026-12-05T15:00:00Z'));
  await page.route(sources, async (route) => {
    const url = new URL(route.request().url());
    if (url.pathname.endsWith('/products')) {
      const name = url.searchParams.get('product_name__like');
      if (name === 'Coffee filters') {
        retryRequests++;
        if (retryRequests === 1) {
          await route.abort('internetdisconnected');
          return;
        }
      }
      const code = name === 'Coffee filters' ? '11111111' : '22222222';
      await route.fulfill({
        json: { items: [{ code, product_name: name, quantity: '1 pack' }] },
      });
      return;
    }
    const code = url.searchParams.get('product_code__in');
    if (code === '22222222') await delayedPrice;
    await route.fulfill({
      json: {
        items: [
          {
            product_code: code,
            price: 4.25,
            date: '2026-11-20',
            currency: 'USD',
            price_per: null,
            duplicate_of: null,
          },
        ],
      },
    });
  });

  await page.goto(origin + '/#/shopping');
  const input = page.getByLabel('Item to purchase');
  const add = page.getByRole('button', { name: 'Add item' });
  await input.fill('Coffee filters');
  await add.click();
  await expect(page.getByText('Lookup unavailable')).toBeVisible();
  await expect(
    page.getByRole('checkbox', { name: 'Coffee filters' }),
  ).toBeVisible();
  await page
    .getByRole('button', { name: 'Find price for Coffee filters' })
    .click();
  await expect(page.getByText('$4.25', { exact: true }).first()).toBeVisible();
  await expect(page.getByText('1 reported price · Nov 2026')).toBeVisible();

  await input.fill('Cereal');
  await add.click();
  await expect(page.getByText('Finding price…')).toBeVisible();
  await page.getByRole('button', { name: 'Set price for Cereal' }).click();
  const price = page.getByLabel('Price (USD)');
  await price.fill('-2.41');
  await page.getByRole('button', { name: 'Save changes' }).click();
  await expect(page.getByRole('alert')).toContainText('nonnegative');
  await price.fill('0');
  await page.getByRole('button', { name: 'Save changes' }).click();
  const response = page.waitForResponse((res) =>
    res.url().includes('product_code__in=22222222'),
  );
  readyForPrice?.();
  await response;
  await expect(
    page.getByRole('button', { name: 'Edit price for Cereal' }),
  ).toHaveText('$0.00');
  await page.reload();
  await expect(
    page.getByRole('button', { name: 'Edit price for Cereal' }),
  ).toHaveText('$0.00');
  await expect(
    page.getByRole('button', { name: 'Edit price for Coffee filters' }),
  ).toHaveText('$4.25');
});

test('keeps shopping controls and large estimates within a narrow phone viewport', async ({
  page,
}) => {
  await page.setViewportSize({ width: 320, height: 600 });
  await page.route(
    'https://prices.openfoodfacts.org/api/v1/products?*',
    (route) => route.fulfill({ json: { items: [] } }),
  );
  await page.goto(origin + '/#/shopping');
  const name = 'LongShoppingItem'.repeat(5);
  await page.getByLabel('Item to purchase').fill(name);
  await page.getByRole('button', { name: 'Add item' }).click();
  await expect(page.getByText('No match found')).toBeVisible();
  await page.getByRole('button', { name: 'Set price for ' + name }).click();
  await page.getByLabel('Price (USD)').fill('999999999.99');
  await page.getByRole('button', { name: 'Save changes' }).click();
  const amount = page.getByRole('button', { name: 'Edit price for ' + name });
  await expect(amount).toHaveText('$999,999,999.99');
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(
    320,
  );
  expect(
    (await amount.boundingBox())!.x + (await amount.boundingBox())!.width,
  ).toBeLessThanOrEqual(320);
});

test('shopping rows swipe at 30 percent to purchase or edit and delete only after confirmation', async ({
  page,
}) => {
  await page.setViewportSize({ width: 390, height: 750 });
  await page.route(
    'https://prices.openfoodfacts.org/api/v1/products?*',
    (route) => route.fulfill({ json: { items: [] } }),
  );
  await page.goto(origin + '/#/shopping');
  await page.getByLabel('Item to purchase').fill('Paper clips');
  await page.getByRole('button', { name: 'Add item' }).click();
  await expect(page.getByText('No match found')).toBeVisible();
  const client = await page.context().newCDPSession(page);

  async function swipe(
    name: string,
    direction: 1 | -1,
    overThreshold: boolean,
  ) {
    const row = page
      .getByRole('listitem')
      .filter({ has: page.getByRole('checkbox', { name, exact: true }) });
    const box = (await row.boundingBox())!;
    const x = Math.round(direction === 1 ? box.x + 20 : box.x + box.width - 20);
    const y = Math.round(box.y + box.height / 2);
    const threshold = box.width * 0.3;
    const distance = overThreshold
      ? Math.ceil(threshold)
      : Math.ceil(threshold) - 1;
    await client.send('Input.dispatchTouchEvent', {
      type: 'touchStart',
      touchPoints: [{ x, y }],
    });
    for (const portion of [0.25, 0.5, 0.75, 1]) {
      await client.send('Input.dispatchTouchEvent', {
        type: 'touchMove',
        touchPoints: [{ x: x + direction * Math.round(distance * portion), y }],
      });
    }
    await client.send('Input.dispatchTouchEvent', {
      type: 'touchEnd',
      touchPoints: [],
    });
  }

  const editor = page.getByRole('dialog', { name: 'Edit shopping item' });
  await swipe('Paper clips', 1, false);
  await expect(
    page.getByRole('checkbox', { name: 'Paper clips' }),
  ).not.toBeChecked();
  await swipe('Paper clips', -1, false);
  await expect(editor).toHaveCount(0);
  await swipe('Paper clips', -1, true);
  await expect(editor).toBeVisible();
  await editor.getByLabel('Item name').fill('Desk lamp');
  await editor.getByLabel('Price (USD)').fill('20.50');
  await editor.getByRole('button', { name: 'Save changes' }).click();
  await expect(
    page.getByRole('button', { name: 'Edit price for Desk lamp' }),
  ).toHaveText('$20.50');

  await swipe('Desk lamp', 1, true);
  await expect(page.getByRole('checkbox', { name: 'Desk lamp' })).toBeHidden();
  await page.locator('summary').filter({ hasText: 'Purchased' }).click();
  await expect(page.getByRole('checkbox', { name: 'Desk lamp' })).toBeChecked();
  await swipe('Desk lamp', -1, true);
  await editor.getByRole('button', { name: 'Delete item' }).click();
  const confirmation = page.getByRole('dialog', {
    name: 'Delete shopping item?',
  });
  await confirmation.getByRole('button', { name: 'Keep item' }).click();
  await expect(editor).toBeVisible();
  await editor.getByRole('button', { name: 'Delete item' }).click();
  await confirmation.getByRole('button', { name: 'Delete item' }).click();
  await page.reload();
  await expect(page.getByRole('checkbox', { name: 'Desk lamp' })).toHaveCount(
    0,
  );
  await expect(
    page.locator('summary').filter({ hasText: 'Purchased' }),
  ).toHaveCount(0);
});

test('opens the Error Log from the menu and keeps recent failures until cleared', async ({
  page,
}) => {
  await page.clock.setFixedTime(new Date('2026-12-05T15:00:00Z'));
  await page.addInitScript(() => {
    if (localStorage.getItem('quest-error-log-v1') !== null) return;
    localStorage.setItem(
      'quest-error-log-v1',
      JSON.stringify([
        {
          id: 'older-error',
          at: Date.parse('2026-12-04T15:00:00Z'),
          source: 'Shopping price lookup',
          message: 'Fetch is aborted',
        },
      ]),
    );
  });
  await page.route('https://prices.openfoodfacts.org/api/v1/**', (route) =>
    route.fulfill({ status: 503 }),
  );
  await page.goto(origin + '/#/shopping');
  await page.getByLabel('Item to purchase').fill('Desk organizer');
  await page.getByRole('button', { name: 'Add item' }).click();
  await expect(page.getByText('Lookup unavailable')).toBeVisible();
  await page.evaluate(() => {
    const error = new Error(
      'Unexpected test error. ' + 'x'.repeat(700) + ' Full message ending.',
      {
        cause: new TypeError('Underlying test cause.'),
      },
    );
    window.dispatchEvent(
      new ErrorEvent('error', { message: error.message, error }),
    );
  });
  await page.getByRole('button', { name: 'Menu', exact: true }).click();
  await page.getByRole('link', { name: 'Error Log', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'Error Log' })).toBeVisible();
  const entries = page
    .getByRole('list', { name: 'Recent errors' })
    .getByRole('listitem');
  await expect(entries).toHaveCount(3);
  await expect(entries.first()).toContainText('Unexpected test error.');
  await expect(entries.nth(1)).toContainText(
    'Open Prices product search returned HTTP 503.',
  );
  await expect(entries.nth(1).locator('time')).toHaveAttribute(
    'datetime',
    '2026-12-05T15:00:00.000Z',
  );
  await page.reload();
  await expect(entries).toHaveCount(3);
  const toggle = entries
    .first()
    .getByText('Full error details', { exact: true });
  const full = entries.first().locator('pre');
  await expect(full).toBeHidden();
  await toggle.click();
  await expect(full).toBeVisible();
  await expect(full).toContainText('Full message ending.');
  await expect(full).toContainText('TypeError: Underlying test cause.');
  await toggle.press('Enter');
  await expect(full).toBeHidden();
  await entries.last().getByText('Full error details', { exact: true }).click();
  await expect(entries.last().locator('pre')).toHaveText('Fetch is aborted');

  await page.getByRole('button', { name: 'Clear log', exact: true }).click();
  const confirmation = page.getByRole('dialog', { name: 'Clear error log?' });
  await confirmation.getByRole('button', { name: 'Cancel' }).click();
  await expect(entries).toHaveCount(3);
  await page.getByRole('button', { name: 'Clear log', exact: true }).click();
  await confirmation.getByRole('button', { name: 'Clear log' }).click();
  await page.reload();
  await expect(
    page.getByText('No errors logged.', { exact: true }),
  ).toBeVisible();
});

test('slow price searches get a separate request window and timed-out items can be retried', async ({
  page,
}) => {
  await page.clock.install({ time: new Date('2026-12-05T15:00:00Z') });
  let searches = 0;
  let releaseSlowSearch: () => void = () => {};
  const slowSearch = new Promise<void>((resolve) => {
    releaseSlowSearch = resolve;
  });
  let releaseTimedOutSearch: () => void = () => {};
  const timedOutSearch = new Promise<void>((resolve) => {
    releaseTimedOutSearch = resolve;
  });
  await page.route(
    'https://prices.openfoodfacts.org/api/v1/**',
    async (route) => {
      const url = new URL(route.request().url());
      if (url.pathname.endsWith('/prices')) {
        await route.fulfill({
          json: {
            items: [
              {
                product_code: '0016000275263',
                currency: 'USD',
                date: '2026-11-20',
                price: 3.14,
                price_per: null,
                duplicate_of: null,
              },
            ],
          },
        });
        return;
      }
      const name = url.searchParams.get('product_name__like');
      if (name === 'Cheerios') {
        await slowSearch;
        await route.fulfill({
          json: {
            items: [
              {
                code: '0016000275263',
                product_name: 'Cheerios',
                quantity: '8.9 oz',
              },
            ],
          },
        });
        return;
      }
      if (++searches === 1) {
        await timedOutSearch;
        await route.abort().catch(() => {});
        return;
      }
      await route.fulfill({ json: { items: [] } });
    },
  );

  await page.goto(origin + '/#/shopping');
  const field = page.getByLabel('Item to purchase');
  const add = page.getByRole('button', { name: 'Add item' });
  try {
    await field.fill('Cheerios');
    await add.click();
    await expect(page.getByText('Finding price…')).toBeVisible();
    await page.clock.fastForward(19000);
    await expect(page.getByText('Finding price…')).toBeVisible();
    releaseSlowSearch();
    await expect(
      page.getByRole('button', { name: 'Edit price for Cheerios' }),
    ).toHaveText('$3.14');

    await field.fill('Desk organizer');
    await add.click();
    await expect(page.getByText('Finding price…')).toBeVisible();
    await page.clock.fastForward(26000);
    await expect(page.getByText('Lookup timed out')).toBeVisible();
    await expect(
      page.getByRole('checkbox', { name: 'Desk organizer' }),
    ).toBeVisible();
    releaseTimedOutSearch();
    await page
      .getByRole('button', { name: 'Find price for Desk organizer' })
      .click();
    await expect(page.getByText('No match found')).toBeVisible();

    await page.getByRole('button', { name: 'Menu', exact: true }).click();
    await page.getByRole('link', { name: 'Error Log', exact: true }).click();
    await page.getByText('Full error details', { exact: true }).click();
    const fullError = page
      .getByRole('list', { name: 'Recent errors' })
      .locator('pre');
    await expect(fullError).toContainText(
      'Open Prices product search timed out.',
    );
    await expect(fullError).toContainText(
      'GET https://prices.openfoodfacts.org/api/v1/products exceeded 25 seconds.',
    );
    await expect(fullError).toContainText('AbortError');
  } finally {
    releaseSlowSearch();
    releaseTimedOutSearch();
  }
});

test('mobile shopping uses the bundled razor catalog and staple data when price APIs are offline', async ({
  page,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.addInitScript(() => {
    if (localStorage.getItem('quest-character-v2')) return;
    localStorage.setItem(
      'quest-character-v2',
      JSON.stringify({
        version: 2,
        profile: {
          firstName: '',
          lastName: '',
          pronouns: '',
          location: '',
          bio: '',
        },
        classes: [],
        quests: [],
        shoppingItems: [
          { id: 'previous-razor', name: 'razor', purchased: false },
          {
            id: 'my-razor-price',
            name: 'Razor',
            purchased: true,
            price: { source: 'manual', cents: 999 },
          },
        ],
      }),
    );
  });
  let openPricesRequests = 0;
  let blsRequests = 0;
  await page.route('https://prices.openfoodfacts.org/**', async (route) => {
    openPricesRequests++;
    await route.abort('internetdisconnected');
  });
  await page.route('https://api.bls.gov/**', async (route) => {
    blsRequests++;
    await route.abort('internetdisconnected');
  });
  await page.goto(origin + '/quest_huad/#/shopping');
  const pending = page.getByRole('region', { name: /To buy/ });
  await expect(
    pending.getByRole('button', { name: 'Edit price for razor', exact: true }),
  ).toHaveText('$4.54');
  await expect(pending.getByText('/ 12-pack', { exact: true })).toBeVisible();

  const field = page.getByLabel('Item to purchase');
  const add = page.getByRole('button', { name: 'Add item' });
  for (const name of ['RAZORS', 'Eggs']) {
    await field.fill(name);
    await add.click();
  }
  await expect(
    pending.getByRole('button', { name: 'Edit price for RAZORS', exact: true }),
  ).toHaveText('$4.54');
  await expect(
    pending.getByRole('button', { name: 'Edit price for Eggs', exact: true }),
  ).toHaveText('$2.32');
  expect(openPricesRequests).toBe(0);
  expect(blsRequests).toBe(1);

  await pending
    .getByRole('button', { name: 'Edit price for razor', exact: true })
    .click();
  await page.getByText('Store prices used', { exact: true }).click();
  await expect(page.getByRole('link', { name: 'Walmart' })).toBeVisible();
  await expect(
    page.getByRole('link', { name: 'Lunds & Byerlys' }),
  ).toBeVisible();
  await page.keyboard.press('Escape');
  await page.reload();
  await expect(
    pending.getByRole('button', { name: 'Edit price for RAZORS', exact: true }),
  ).toHaveText('$4.54');
  await page.locator('summary').filter({ hasText: 'Purchased' }).click();
  await expect(
    page.getByRole('button', { name: 'Edit price for Razor', exact: true }),
  ).toHaveText('$9.99');
});

test('chooses a catalog or online shopping match with the selected package price', async ({
  page,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.clock.setFixedTime(new Date('2026-12-05T15:00:00Z'));
  let searches = 0;
  await page.route(
    'https://prices.openfoodfacts.org/api/v1/**',
    async (route) => {
      const url = new URL(route.request().url());
      if (url.pathname.endsWith('/products')) {
        searches++;
        await route.fulfill({
          json: {
            items: [
              {
                code: '0016000275263',
                product_name: 'Cheerios',
                quantity: '8.9 oz',
              },
              {
                code: '0016000275157',
                product_name: 'Multi Grain Cheerios',
                quantity: '9 oz',
              },
            ],
          },
        });
        return;
      }
      const base = {
        currency: 'USD',
        date: '2026-11-20',
        price_per: null,
        duplicate_of: null,
      };
      await route.fulfill({
        json: {
          items: [
            { ...base, product_code: '0016000275263', price: 3.14 },
            { ...base, product_code: '0016000275157', price: 4.75 },
          ],
        },
      });
    },
  );
  await page.goto(origin + '/#/shopping');
  const input = page.getByLabel('Item to purchase');
  const catalog = page.getByRole('region', { name: 'Catalog matches' });
  for (const [category, example] of [
    ['electronics', /Logitech M185 wireless mouse/],
    ['appliances', /Hamilton Beach countertop microwave/],
    ['furniture', /IKEA BILLY bookcase/],
  ] as const) {
    await input.fill(category);
    await expect(catalog.getByRole('listitem')).toHaveCount(5);
    await expect(catalog.getByRole('button', { name: example })).toBeVisible();
  }
  await input.fill('electric razor');
  await expect(page.getByText('No catalog matches')).toBeVisible();
  await input.fill('raozr');
  const razor = catalog.getByRole('button', {
    name: /BIC Sensitive disposable razors/,
  });
  await expect(razor).toContainText('$4.54');
  await input.press('ArrowDown');
  await expect(razor).toBeFocused();
  await razor.press('Escape');
  await expect(catalog).toHaveCount(0);
  await expect(input).toBeFocused();
  await input.fill('razor');
  await razor.click();
  await expect(
    page.getByRole('button', {
      name: 'Edit price for BIC Sensitive disposable razors',
    }),
  ).toHaveText('$4.54');
  expect(searches).toBe(0);

  await input.fill('Cheerios');
  await catalog.getByRole('button', { name: 'Search online' }).click();
  const online = page.getByRole('region', { name: 'Online matches' });
  await expect(online.getByRole('button', { name: /^Cheerios/ })).toContainText(
    '$3.14',
  );
  await online.getByRole('button', { name: /Multi Grain Cheerios/ }).click();
  await page.reload();
  await expect(
    page.getByRole('button', { name: 'Edit price for Multi Grain Cheerios' }),
  ).toHaveText('$4.75');
  await expect(page.getByText('/ 9 oz', { exact: true })).toBeVisible();
});

test('shopping budget uses local purchase months and the target saved from Life Stats', async ({
  page,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  const now = '2026-12-05T17:00:00.000Z';
  await page.clock.setFixedTime(new Date(now));
  await page.addInitScript(() => {
    if (localStorage.getItem('quest-character-v2')) return;
    localStorage.setItem(
      'quest-character-v2',
      JSON.stringify({
        version: 2,
        profile: {
          firstName: '',
          lastName: '',
          pronouns: '',
          location: '',
          bio: '',
        },
        classes: [],
        quests: [],
        shoppingItems: [
          {
            id: 'previous',
            name: 'November purchase',
            purchased: true,
            purchasedAt: Date.parse('2026-12-01T04:30:00Z'),
            price: { source: 'manual', cents: 9000 },
          },
          {
            id: 'current',
            name: 'December purchase',
            purchased: true,
            purchasedAt: Date.parse('2026-12-01T05:30:00Z'),
            price: { source: 'manual', cents: 2500 },
          },
          {
            id: 'legacy',
            name: 'Older purchase',
            purchased: true,
            price: { source: 'manual', cents: 6000 },
          },
          {
            id: 'planned',
            name: 'New purchase',
            purchased: false,
            price: { source: 'manual', cents: 3000 },
          },
        ],
      }),
    );
  });
  await page.goto(origin + '/#/shopping');
  const budget = page.getByRole('region', { name: 'Shopping budget' });
  const stats = budget.locator('dl > div');
  const coinPile = budget.locator('svg g[style*="translateY"]');
  await expect(stats.nth(0).locator('dd').first()).toHaveText('$30.00');
  await expect(stats.nth(1).locator('dd').first()).toHaveText('$25.00');
  await budget.getByRole('link', { name: 'Set target' }).click();
  await page.getByRole('button', { name: 'Edit Monthly Cost Targets' }).click();
  await page.getByLabel('Shopping Target ($)').fill('100');
  await page.getByRole('button', { name: 'Save stats' }).click();
  await page.getByRole('link', { name: 'Shopping List' }).click();
  await expect(stats.nth(2).locator('dd').first()).toHaveText('$100.00');
  await expect(budget.getByRole('status')).toHaveText(
    '$75.00Remaining this month',
  );
  await expect(coinPile).toHaveAttribute('style', /translateY\(6px\)/);

  await page
    .getByRole('checkbox', { name: 'New purchase', exact: true })
    .click();
  await expect(stats.nth(0).locator('dd').first()).toHaveText('$0.00');
  await expect(stats.nth(1).locator('dd').first()).toHaveText('$55.00');
  await expect(budget.getByRole('status')).toHaveText(
    '$45.00Remaining this month',
  );
  await page.reload();
  await expect(budget.getByRole('status')).toHaveText(
    '$45.00Remaining this month',
  );
  await page.locator('summary').filter({ hasText: 'Purchased' }).click();
  const row = page.getByRole('listitem').filter({
    has: page.getByRole('checkbox', { name: 'New purchase', exact: true }),
  });
  await expect(row.locator('time')).toHaveAttribute('datetime', now);
  await expect(page.getByText('Purchase time unknown')).toBeVisible();

  await page
    .getByRole('button', { name: 'Edit price for Older purchase' })
    .click();
  await page.getByLabel('Purchased at').fill('2026-12-03T12:30');
  await page.getByRole('button', { name: 'Save changes' }).click();
  await expect(stats.nth(1).locator('dd').first()).toHaveText('$115.00');
  await expect(budget.getByRole('status')).toHaveText('$15.00Over target');
  await expect(coinPile).toHaveAttribute('style', /translateY\(24px\)/);

  await page
    .getByRole('checkbox', { name: 'New purchase', exact: true })
    .click();
  await expect(stats.nth(0).locator('dd').first()).toHaveText('$30.00');
  await expect(stats.nth(1).locator('dd').first()).toHaveText('$85.00');
  await expect(budget.getByRole('status')).toHaveText(
    '$15.00Remaining this month',
  );
});

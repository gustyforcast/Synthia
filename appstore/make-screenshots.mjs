/* App Store screenshots.

   Serves the web app, pretends to be the iOS shell (window.SynthiaNative with
   platform 'ios', exactly what SynthiaViewController installs), and captures
   five screens at the two sizes App Store Connect requires:

     iPhone 6.9"  1320 x 2868  (440 x 956 points at 3x)
     iPad 13"     2064 x 2752  (1032 x 1376 points at 2x)

   Run from the repository root on a branch that has the iOS app
   (ios-prototype, or main once it is merged):

     node appstore/make-screenshots.mjs

   Needs playwright (a devDependency) and a Chromium build. These are renders
   of the bundled web app, which is everything the iOS app shows. They have no
   status bar. Simulator captures (see appstore/README.md) are the alternative
   if Apple ever questions them. */

import { createServer } from 'node:http';
import { readFile, mkdir } from 'node:fs/promises';
import { extname, join, normalize, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const HERE = resolve(fileURLToPath(import.meta.url), '..');
const ROOT = resolve(process.env.SYNTHIA_ROOT || join(HERE, '..'));
const OUT = resolve(process.env.SYNTHIA_SHOTS || join(HERE, 'screenshots'));
const PORT = Number(process.env.SHOTS_PORT || 8241);

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json; charset=utf-8',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
  '.mp3': 'audio/mpeg',
};

const DEVICES = [
  {
    dir: 'iphone-6.9', viewport: { width: 440, height: 956 }, scale: 3,
    ua: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148',
  },
  {
    dir: 'ipad-13', viewport: { width: 1032, height: 1376 }, scale: 2,
    ua: 'Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148',
  },
];

function serve() {
  const server = createServer(async (req, res) => {
    try {
      let path = decodeURIComponent(new URL(req.url, 'http://x').pathname);
      if (path.endsWith('/')) path += 'index.html';
      const target = join(ROOT, normalize(path).replace(/^(\.\.[/\\])+/, ''));
      if (!target.startsWith(ROOT)) return res.writeHead(403).end();
      const body = await readFile(target);
      res.writeHead(200, { 'Content-Type': MIME[extname(target)] || 'application/octet-stream' });
      res.end(body);
    } catch {
      res.writeHead(404).end();
    }
  });
  return new Promise((ok) => server.listen(PORT, '127.0.0.1', () => ok(server)));
}

const settle = (page, ms = 700) => page.waitForTimeout(ms);

async function shoot(browser, device) {
  const dir = join(OUT, device.dir);
  await mkdir(dir, { recursive: true });
  const ctx = await browser.newContext({
    viewport: device.viewport, deviceScaleFactor: device.scale,
    isMobile: true, hasTouch: true, userAgent: device.ua,
  });
  await ctx.addInitScript(() => {
    window.SynthiaNative = {
      platform: 'ios',
      listDevices: async () => [],
      connect: async () => {},
      disconnect: async () => {},
      showPairingUI: async () => {},
    };
  });
  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto(`http://127.0.0.1:${PORT}/`);
  await page.locator('text=/Tap to start/i').first().click();
  await settle(page);
  await page.locator('text=Start playing').click();
  // Let the "piano ready" toast clear so it isn't in every shot.
  await settle(page, 4500);
  const save = async (name) => {
    await page.screenshot({ path: join(dir, name), type: 'jpeg', quality: 90 });
    console.log(`  ${device.dir}/${name}`);
  };

  await page.locator('button:has-text("Both")').click();
  await settle(page);
  await save('1-play.jpg');

  await page.locator('button:has-text("Grand Piano")').first().click();
  await settle(page);
  await save('2-sounds.jpg');

  await page.locator('.sheet button:has-text("Pads"), [role=tab]:has-text("Pads")').first().click();
  await settle(page);
  await save('3-pad-kits.jpg');
  await page.keyboard.press('Escape');
  await settle(page);

  await page.locator('button:has-text("No keyboard")').first().click();
  await settle(page);
  await save('4-keyboard.jpg');
  await page.keyboard.press('Escape');
  await settle(page);

  await page.locator('#bash-btn').click();
  await settle(page, 1200);
  await save('5-bash-mode.jpg');

  await ctx.close();
  if (errors.length) throw new Error(`${device.dir}: page errors:\n${errors.join('\n')}`);
}

const server = await serve();
const browser = await chromium.launch({ args: ['--autoplay-policy=no-user-gesture-required'] });
try {
  for (const device of DEVICES) await shoot(browser, device);
} finally {
  await browser.close();
  server.close();
}

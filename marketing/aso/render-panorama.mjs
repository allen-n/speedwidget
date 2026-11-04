/* Renders panorama.html as ONE 17280x1800 image and slices it into six 2880x1800 Mac App Store
   screenshots, so every seam is pixel-continuous. Copies them to fastlane/screenshots/<locale>.
   Usage (from the speedwidget folder): DEPS_ROOT=/path/with/node_modules node marketing/aso/render-panorama.mjs [locale] */
import { createRequire } from 'node:module';
import { mkdirSync, readFileSync, copyFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const require = createRequire(process.env.DEPS_ROOT ? `${process.env.DEPS_ROOT}/package.json` : `${here}/package.json`);
const { chromium } = require('playwright');
const sharp = require('sharp');

const locale = process.argv[2] ?? 'en-US';
const OUT = `${here}/out/${locale}`;
const FASTLANE = resolve(here, '../../fastlane/screenshots', locale);
const PANEL = { w: 2880, h: 1800 };
const story = JSON.parse(readFileSync(`${here}/story.${locale}.json`, 'utf8'));
const COUNT = story.panels.length;
if (COUNT !== 6) throw new Error(`story has ${COUNT} panels, expected 6`);
mkdirSync(OUT, { recursive: true });
mkdirSync(FASTLANE, { recursive: true });

const browser = await chromium.launch({ args: ['--allow-file-access-from-files'] });
const page = await browser.newPage({ viewport: { width: PANEL.w * COUNT, height: PANEL.h }, deviceScaleFactor: 1 });
await page.addInitScript((s) => { window.__STORY = s; }, story);
page.on('pageerror', (e) => { throw new Error(`page error: ${e.message}`); });
await page.goto(`file://${here}/panorama.html`);
await page.waitForFunction('window.__done === true || window.__error', { timeout: 120000 });
const err = await page.evaluate(() => window.__error);
if (err) throw new Error(err);
const full = await page.screenshot({ type: 'png' });
await browser.close();

const pano = sharp(full).removeAlpha();
await pano.clone().png().toFile(`${OUT}/panorama.png`);
for (let i = 0; i < COUNT; i++) {
  const n = String(i + 1).padStart(2, '0');
  const file = `${OUT}/${n}.png`;
  await pano.clone().extract({ left: i * PANEL.w, top: 0, width: PANEL.w, height: PANEL.h }).png().toFile(file);
  const meta = await sharp(file).metadata();
  if (meta.width !== PANEL.w || meta.height !== PANEL.h || meta.hasAlpha || meta.channels !== 3) {
    throw new Error(`${n}.png: ${meta.width}x${meta.height} alpha=${meta.hasAlpha} channels=${meta.channels}`);
  }
  copyFileSync(file, `${FASTLANE}/${n}_speedwidget.png`);
}
await pano.clone().resize({ height: 360 }).jpeg({ quality: 88 }).toFile(`${OUT}/contact.jpg`);
console.log(`rendered ${COUNT} panels -> ${OUT}, copied to ${FASTLANE}`);

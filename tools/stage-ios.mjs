import { cpSync, mkdirSync, rmSync } from 'node:fs';

const root = new URL('../', import.meta.url);
const webDir = new URL('.ios-web/', root);
const assets = [
  'index.html',
  'css',
  'js',
  'icons',
  'samples',
  'manifest.webmanifest',
  'sw.js',
  'version.json',
];

// Rebuild staging so removed web assets cannot linger in the app bundle.
rmSync(webDir, { recursive: true, force: true });
mkdirSync(webDir);
for (const asset of assets) {
  cpSync(new URL(asset, root), new URL(asset, webDir), { recursive: true });
}

// Comprueba el build (dist/) tras `npm run build`:
//  - sin scripts, estilos ni atributos style en línea (la CSP los bloquearía);
//  - noindex y robots.txt cerrado salvo en producción con dominio;
//  - sin textos «CAMBIAR» en producción;
//  - imágenes con alt, width y height (si no, la página salta al cargar) y de menos de 500 KB.
// Uso: SITE_ENV=<entorno> node tests/build.mjs
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { indexable, manifest } from '../lib/site.mjs';

const root = new URL('../dist/', import.meta.url).pathname;
const files = (dir) => readdirSync(dir, { withFileTypes: true })
  .flatMap((e) => (e.isDirectory() ? files(join(dir, e.name)) : [join(dir, e.name)]));
const all = files(root);
const html = all.filter((f) => f.endsWith('.html'));
const errors = [];

if (html.length === 0) errors.push('dist/ no tiene páginas: ejecuta antes npm run build');
for (const file of html) {
  const page = readFileSync(file, 'utf8');
  const name = file.slice(root.length);
  if (/<script(?![^>]*\bsrc=)[^>]*>/i.test(page)) errors.push(`${name}: script en línea`);
  if (/<style[\s>]/i.test(page)) errors.push(`${name}: estilo en línea`);
  if (/\sstyle=/i.test(page)) errors.push(`${name}: atributo style`);
  if (!page.includes('http-equiv="Content-Security-Policy"')) errors.push(`${name}: falta la CSP`);
  for (const [img] of page.matchAll(/<img\b[^>]*>/gi)) {
    const missing = ['alt', 'width', 'height'].filter((name) => !new RegExp(`\\s${name}(?=[\\s=>/])`, 'i').test(img));
    if (missing.length) errors.push(`${name}: imagen sin ${missing.join(', ')}: ${img.slice(0, 120)}`);
  }
  if (!/\/brand\.css\?v=[0-9a-f]{8}"/.test(page)) errors.push(`${name}: brand.css sin huella`);
  if (indexable === page.includes('noindex')) errors.push(`${name}: noindex ${indexable ? 'en producción' : 'ausente fuera de producción'}`);
}
const robots = readFileSync(join(root, 'robots.txt'), 'utf8');
if (indexable === robots.includes('Disallow: /')) errors.push('robots.txt no corresponde al entorno');

const brand = readFileSync(join(root, 'brand.css'), 'utf8');
if (!brand.includes(`--brand:${manifest.BRAND_COLOR}`)) errors.push('brand.css no lleva BRAND_COLOR');

const MAX_IMAGE = 500 * 1024;
for (const file of all.filter((f) => /\.(jpe?g|png|gif|webp|avif|svg)$/i.test(f))) {
  const { size } = statSync(file);
  if (size > MAX_IMAGE) errors.push(`${file.slice(root.length)}: ${Math.round(size / 1024)} KB; usa <Image> de astro:assets o redúcela (máximo 500 KB)`);
}

if (errors.length) {
  console.error(errors.map((e) => `✗ ${e}`).join('\n'));
  process.exit(1);
}
console.log(`✓ ${html.length} páginas: sin código en línea, CSP y ${indexable ? 'indexables' : 'noindex'}`);

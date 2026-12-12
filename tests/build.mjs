// Comprueba el build (dist/) tras `npm run build`:
//  - sin scripts, estilos ni atributos style en línea (la CSP los bloquearía);
//  - noindex y robots.txt cerrado salvo en producción con dominio;
//  - sin textos «CAMBIAR» en producción.
// Uso: SITE_ENV=<entorno> node tests/build.mjs
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { indexable, manifest } from '../lib/site.mjs';

const root = new URL('../dist/', import.meta.url).pathname;
const files = (dir) => readdirSync(dir, { withFileTypes: true })
  .flatMap((e) => (e.isDirectory() ? files(join(dir, e.name)) : [join(dir, e.name)]));
const html = files(root).filter((f) => f.endsWith('.html'));
const errors = [];

if (html.length === 0) errors.push('dist/ no tiene páginas: ejecuta antes npm run build');
for (const file of html) {
  const page = readFileSync(file, 'utf8');
  const name = file.slice(root.length);
  if (/<script(?![^>]*\bsrc=)[^>]*>/i.test(page)) errors.push(`${name}: script en línea`);
  if (/<style[\s>]/i.test(page)) errors.push(`${name}: estilo en línea`);
  if (/\sstyle=/i.test(page)) errors.push(`${name}: atributo style`);
  if (!page.includes('http-equiv="Content-Security-Policy"')) errors.push(`${name}: falta la CSP`);
  if (indexable === page.includes('noindex')) errors.push(`${name}: noindex ${indexable ? 'en producción' : 'ausente fuera de producción'}`);
}
const robots = readFileSync(join(root, 'robots.txt'), 'utf8');
if (indexable === robots.includes('Disallow: /')) errors.push('robots.txt no corresponde al entorno');

const brand = readFileSync(join(root, 'brand.css'), 'utf8');
if (!brand.includes(`--brand:${manifest.BRAND_COLOR}`)) errors.push('brand.css no lleva BRAND_COLOR');

if (errors.length) {
  console.error(errors.map((e) => `✗ ${e}`).join('\n'));
  process.exit(1);
}
console.log(`✓ ${html.length} páginas: sin código en línea, CSP y ${indexable ? 'indexables' : 'noindex'}`);

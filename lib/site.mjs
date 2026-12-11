// Lo que el build sabe del sitio: el manifiesto y si esta copia es la de
// producción. Solo producción se deja indexar (y exige DOMAIN); vistas previas
// y local llevan noindex y robots.txt cerrado.
import { loadManifest } from './manifest.mjs';

export const manifest = loadManifest();
export const siteEnv = process.env.SITE_ENV || 'development';
export const indexable = siteEnv === 'production';

if (indexable && manifest.DOMAIN === '') {
  throw new Error('foundry.conf: producción necesita DOMAIN (el dominio del cliente).');
}

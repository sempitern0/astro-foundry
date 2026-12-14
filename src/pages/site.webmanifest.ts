import type { APIRoute } from 'astro';
import { business } from '../content.mjs';
import { manifest } from '../../lib/site.mjs';

export const GET: APIRoute = () => new Response(JSON.stringify({
  name: business.name,
  lang: 'es',
  display: 'browser',
  theme_color: manifest.BRAND_COLOR,
  icons: [192, 512].map(size => ({
    src: `/icon-${size}.png`, sizes: `${size}x${size}`, type: 'image/png',
  })),
}), { headers: { 'Content-Type': 'application/manifest+json' } });

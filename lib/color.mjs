const channels = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));

function luminance(hex) {
  const [r, g, b] = channels(hex).map((v) => {
    const c = v / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/** Contraste WCAG entre dos colores #rrggbb (de 1 a 21). */
export function contrast(a, b) {
  const [dark, light] = [luminance(a), luminance(b)].sort((x, y) => x - y);
  return (light + 0.05) / (dark + 0.05);
}

// Blanco o casi negro: el que mejor se lee sobre el color.
export const textOn = (hex) => (contrast('#ffffff', hex) >= contrast('#101418', hex) ? '#ffffff' : '#101418');

// El color para enlaces: se oscurece lo justo para leerse (4,5:1, WCAG AA) sobre los
// fondos claros de global.css. SURFACE es el más oscuro de ellos (--alt).
const SURFACE = '#f3f5f8';
export function asText(hex) {
  let color = hex;
  for (let keep = 0.95; contrast(color, SURFACE) < 4.5; keep -= 0.05) {
    color = `#${channels(hex).map((v) => Math.round(v * keep).toString(16).padStart(2, '0')).join('')}`;
  }
  return color;
}

/** Contenido de /brand.css (src/pages/brand.css.ts). */
export const brandCss = (color) => `:root{--brand:${color};--on-brand:${textOn(color)};--brand-text:${asText(color)}}\n`;

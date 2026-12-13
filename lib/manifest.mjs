// Lee foundry.conf SIN ejecutarlo. Acepta solo líneas KEY=valor con valores
// literales: 'entre comillas simples' (con el escape '\'' de bash), "dobles"
// sin $, ` ni \, o texto simple. Cualquier otra cosa es un error: el manifiesto
// lo genera WordPress Factory y nunca debe poder colar código en el build.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

// Las reglas están en contract.json, que también lee WordPress Factory para
// validar un manifiesto antes de enviarlo.
const contract = JSON.parse(readFileSync(resolve(process.cwd(), 'contract.json'), 'utf8'));

const DEFAULTS = {
  CONTRACT: '', STACK: 'astro', SITE_NAME: '', SITE_TITLE: '', DOMAIN: '', TIMEZONE: 'Europe/Madrid', LANGUAGES: '1', BRAND_COLOR: '', FORM_ENDPOINT: '',
};

function parseValue(raw, line) {
  let out = '';
  let i = 0;
  while (i < raw.length) {
    const c = raw[i];
    if (c === "'") {
      const end = raw.indexOf("'", i + 1);
      if (end < 0) throw new Error(`foundry.conf:${line}: comilla simple sin cerrar`);
      out += raw.slice(i + 1, end);
      i = end + 1;
    } else if (c === '"') {
      const end = raw.indexOf('"', i + 1);
      if (end < 0) throw new Error(`foundry.conf:${line}: comilla doble sin cerrar`);
      const part = raw.slice(i + 1, end);
      if (/[$`\\]/.test(part)) throw new Error(`foundry.conf:${line}: usa comillas simples para $, \` o \\`);
      out += part;
      i = end + 1;
    } else if (c === '\\' && raw[i + 1] === "'") {
      out += "'";
      i += 2;
    } else if (/[A-Za-z0-9._\/%:@+,-]/.test(c)) {
      out += c;
      i += 1;
    } else if (/\s/.test(c)) {
      // Lo que sigue a un espacio solo puede ser un comentario.
      if (!/^\s*(#.*)?$/.test(raw.slice(i))) throw new Error(`foundry.conf:${line}: valor con espacios sin comillas`);
      break;
    } else {
      throw new Error(`foundry.conf:${line}: carácter no permitido «${c}»`);
    }
  }
  return out;
}

export function parseManifest(text) {
  const values = { ...DEFAULTS };
  const seen = new Set();
  text.split(/\r?\n/).forEach((source, index) => {
    const line = source.trim();
    if (line === '' || line.startsWith('#')) return;
    const match = /^([A-Z][A-Z0-9_]*)=(.*)$/.exec(line);
    if (!match) throw new Error(`foundry.conf:${index + 1}: se esperaba CLAVE=valor`);
    const key = match[1];
    if (!Object.hasOwn(contract.fields, key) || seen.has(key)) {
      throw new Error(`foundry.conf:${index + 1}: campo desconocido o repetido: ${key}`);
    }
    seen.add(key);
    values[key] = parseValue(match[2], index + 1);
  });
  return values;
}

export function validateManifest(values) {
  const errors = [];
  if (values.STACK !== contract.stack) errors.push(`STACK es '${values.STACK}': este repositorio es la plantilla Astro`);
  for (const [key, rule] of Object.entries(contract.fields)) {
    const value = values[key] ?? '';
    if (value.trim() === '') {
      if (rule.required) errors.push(`${key} es obligatorio`);
    } else if ((rule.pattern && !new RegExp(rule.pattern).test(value)) || (rule.maxLength && value.length > rule.maxLength)) {
      errors.push(`${key} '${value}' no es válido`);
    }
  }
  if (values.FORM_ENDPOINT !== '') {
    let url;
    try { url = new URL(values.FORM_ENDPOINT); } catch { url = null; }
    if (!url || url.protocol !== 'https:' || url.username || url.password) {
      errors.push('FORM_ENDPOINT debe ser una dirección https:// sin usuario ni contraseña');
    }
  }
  if (errors.length) throw new Error(`foundry.conf: ${errors.join('; ')}`);
  return Object.freeze({ ...values, BRAND_COLOR: values.BRAND_COLOR || '#1f4e79', FORM_ORIGIN: values.FORM_ENDPOINT ? new URL(values.FORM_ENDPOINT).origin : '' });
}

// Relativo a la raíz del proyecto (donde se ejecutan npm y astro): el build
// empaqueta este módulo en otra carpeta.
export function loadManifest(path = resolve(process.cwd(), 'foundry.conf')) {
  return validateManifest(parseManifest(readFileSync(path, 'utf8')));
}

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { asText, contrast, textOn } from '../lib/color.mjs';
import { parseManifest, validateManifest } from '../lib/manifest.mjs';

const valid = "STACK='astro'\nSITE_NAME='pepe-bar'\nSITE_TITLE='Pepe'\\''s \"Bar\" $(id)'\nDOMAIN='pepe.es'\n";

test('lee los valores tal y como los escribe WordPress Factory, sin ejecutar nada', () => {
  const m = validateManifest(parseManifest(valid));
  assert.equal(m.SITE_TITLE, 'Pepe\'s "Bar" $(id)');
  assert.equal(m.DOMAIN, 'pepe.es');
  assert.equal(m.TIMEZONE, 'Europe/Madrid');
  assert.equal(m.FORM_ORIGIN, '');
});

test('rechaza campos repetidos y ajenos al contrato', () => {
  for (const extra of ["STACK='astro'", "PATH='local'"]) {
    assert.throws(() => parseManifest(valid + extra), /desconocido o repetido/);
  }
});

test('acepta comentarios y valores simples', () => {
  const m = parseManifest("# hola\nTIMEZONE=Atlantic/Canary # isla\nLANGUAGES=\"2\"\n");
  assert.equal(m.TIMEZONE, 'Atlantic/Canary');
  assert.equal(m.LANGUAGES, '2');
});

test('rechaza todo lo que bash interpretaría', () => {
  for (const line of ['SITE_TITLE=$(id)', 'SITE_TITLE=`id`', 'SITE_TITLE="$HOME"', 'SITE_TITLE=a;b', 'SITE_TITLE=a b', "SITE_TITLE='abc", 'rm -rf /']) {
    assert.throws(() => parseManifest(line), /foundry\.conf/, line);
  }
});

test('valida el nombre, el dominio, la pila y el formulario', () => {
  const bad = (extra) => () => validateManifest(parseManifest(
    valid.split('\n').filter(line => !line.startsWith(extra.split('=')[0] + '=')).join('\n') + extra
  ));
  assert.throws(bad("STACK='wordpress'"), /plantilla Astro/);
  assert.throws(bad("SITE_NAME='Mal Nombre'"), /SITE_NAME/);
  assert.throws(bad("DOMAIN='https://pepe.es'"), /DOMAIN/);
  assert.throws(bad("FORM_ENDPOINT='http://formularios.example/x'"), /FORM_ENDPOINT/);
  assert.throws(bad("FORM_ENDPOINT='https://u:p@formularios.example/x'"), /FORM_ENDPOINT/);
  const m = validateManifest(parseManifest(valid + "FORM_ENDPOINT='https://formularios.example/f/abc'"));
  assert.equal(m.FORM_ORIGIN, 'https://formularios.example');
});

test('aplica el contrato con WordPress Factory', () => {
  const bad = (extra) => () => validateManifest(parseManifest(
    valid.split('\n').filter(line => !line.startsWith(extra.split('=')[0] + '=')).join('\n') + extra
  ));
  assert.throws(bad("CONTRACT='2'"), /CONTRACT/);
  assert.throws(bad("BRAND_COLOR='red;}body{display:none'"), /BRAND_COLOR/);
  assert.throws(bad("SITE_TITLE=' '"), /SITE_TITLE es obligatorio/);
  assert.equal(validateManifest(parseManifest(valid + "CONTRACT='1'\nBRAND_COLOR='#E8B04A'")).BRAND_COLOR, '#E8B04A');
  assert.equal(validateManifest(parseManifest(valid)).BRAND_COLOR, '#1f4e79');
});

test('el texto de los botones contrasta con el color del cliente', () => {
  assert.equal(textOn('#1f4e79'), '#ffffff');
  assert.equal(textOn('#e8b04a'), '#101418');
});

test('los enlaces se leen con cualquier color del cliente', () => {
  assert.equal(asText('#1f4e79'), '#1f4e79');
  for (const color of ['#ffffff', '#ffe600', '#e8b04a', '#7fd1ff', '#ff0000', '#000000']) {
    assert.ok(contrast(asText(color), '#f3f5f8') >= 4.5, color);
  }
});

// bin/deploy carga el manifiesto con bash: no debe ejecutar nada.
test('bash rechaza un manifiesto con código y acepta uno de la fábrica', () => {
  const dir = mkdtempSync(join(tmpdir(), 'foundry-'));
  mkdirSync(join(dir, 'bin/lib'), { recursive: true });
  cpSync('bin/lib/foundry.sh', join(dir, 'bin/lib/foundry.sh'));
  const load = (text) => {
    writeFileSync(join(dir, 'foundry.conf'), text);
    return spawnSync('bash', ['-c', 'source bin/lib/foundry.sh; load_foundry; printf %s "$SITE_TITLE"'], { cwd: dir, encoding: 'utf8' });
  };
  assert.equal(load(valid).stdout, 'Pepe\'s "Bar" $(id)');
  for (const line of ["PATH='local'", "STACK='astro'", 'X="$(touch pwned)"', 'X=`touch pwned`', 'touch pwned', "CONTRACT='2'"]) {
    assert.equal(load(`${valid}${line}\n`).status, 1, line);
  }
  assert.equal(existsSync(join(dir, 'pwned')), false);
  rmSync(dir, { recursive: true });
});

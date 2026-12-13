# shellcheck shell=bash
# shellcheck disable=SC2034 # SITE_* las usan los scripts que cargan este fichero
# Manifiesto del sitio (foundry.conf) para los scripts de bash. El build lo lee
# con lib/manifest.mjs; las reglas son las mismas.

FOUNDRY_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FOUNDRY_CONF="${FOUNDRY_ROOT}/foundry.conf"

foundry_die() {
  printf '\033[1;31mxx %s\033[0m\n' "$*" >&2
  exit 1
}

# foundry_literal <fichero>: solo líneas CLAVE=valor con valores literales. Se carga
# con `source`: sin esto, un $(…) se ejecutaría antes de validar nada.
foundry_literal() {
  local sq="'" line n=0 value
  value="((${sq}[^${sq}]*${sq}|\\\\${sq})+|\"[^\"\$\`\\\\]*\"|[A-Za-z0-9._/%:@+,-]*)"
  local key seen=" "
  while IFS= read -r line || [[ -n "${line}" ]]; do
    n=$((n + 1))
    [[ "${line}" =~ ^[[:space:]]*(#.*)?$ || "${line}" =~ ^[A-Z][A-Z0-9_]*=${value}([[:space:]]+#.*|[[:space:]]*)$ ]] ||
      foundry_die "foundry.conf: línea ${n} no válida: solo se admite CLAVE='valor', sin código"
    [[ "${line}" =~ ^[A-Z] ]] || continue
    key=${line%%=*}
    [[ "${seen}" != *" ${key} "* ]] || foundry_die "foundry.conf: campo repetido no válido: ${key}"
    seen+="${key} "
    case "${key}" in
      CONTRACT|STACK|SITE_NAME|SITE_TITLE|DOMAIN|BRAND_COLOR|TIMEZONE|LANGUAGES|FORM_ENDPOINT) ;;
      *) foundry_die "foundry.conf: campo no válido: ${key}" ;;
    esac
  done <"$1"
}

# load_foundry: carga y valida foundry.conf. Deja STACK, SITE_NAME, SITE_SLUG
# (carpeta en el servidor), SITE_TITLE, DOMAIN y FORM_ENDPOINT.
load_foundry() {
  [[ -f "${FOUNDRY_CONF}" ]] || foundry_die "No existe ${FOUNDRY_CONF}"
  CONTRACT="" STACK="" SITE_NAME="" SITE_TITLE="" DOMAIN="" TIMEZONE="Europe/Madrid" LANGUAGES="1" FORM_ENDPOINT=""
  foundry_literal "${FOUNDRY_CONF}"
  # shellcheck source=/dev/null
  source "${FOUNDRY_CONF}"

  [[ -z "${CONTRACT}" || "${CONTRACT}" == 1 ]] ||
    foundry_die "foundry.conf: CONTRACT '${CONTRACT}' no válido: esta plantilla entiende la versión 1"

  [[ "${STACK}" == "astro" ]] || foundry_die "foundry.conf: STACK es '${STACK}': este repositorio es la plantilla Astro"
  [[ "${SITE_NAME}" =~ ^[a-z][a-z0-9-]{0,30}[a-z0-9]$ ]] ||
    foundry_die "foundry.conf: SITE_NAME '${SITE_NAME}' no válido (minúsculas, números y guiones, empezando por letra, máx. 32)"
  SITE_SLUG="${SITE_NAME//-/_}"
  [[ -z "${DOMAIN}" || "${DOMAIN}" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?\.[a-z]{2,}$ ]] ||
    foundry_die "foundry.conf: DOMAIN '${DOMAIN}' no válido (p. ej. cliente.com, sin https://)"
  [[ -z "${FORM_ENDPOINT}" || "${FORM_ENDPOINT}" =~ ^https://[^[:space:]@]+$ ]] ||
    foundry_die "foundry.conf: FORM_ENDPOINT debe empezar por https://"
}

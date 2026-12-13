# shellcheck shell=bash
# shellcheck disable=SC2034,SC2153 # variables usadas por los scripts que cargan este fichero
# Funciones compartidas por bin/deploy, bin/rollback, bin/preview y
# bin/server-init. Es el
# mismo despliegue que wordpress-foundry (releases atómicas por rsync), sin PHP
# ni base de datos: cada plantilla es el repositorio de un cliente y no depende
# de la otra.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=bin/lib/foundry.sh
source "${ROOT}/bin/lib/foundry.sh"

say()  { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m!! %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[1;31mxx %s\033[0m\n' "$*" >&2; exit 1; }

# load_config <entorno|ruta.conf>
# Carga foundry.conf y después deploy/<entorno>.conf (o el fichero indicado).
# ENVIRONMENT queda con el nombre del entorno: solo "production" se indexa.
load_config() {
  local target="${1:-}"
  [[ -n "${target}" ]] || die "Indica el entorno, p. ej.: $(basename "$0") production"

  local conf
  if [[ -f "${target}" ]]; then
    conf="${target}"
  else
    [[ "${target}" =~ ^[a-z][a-z0-9-]*$ ]] || die "Entorno no válido: ${target}"
    conf="${ROOT}/deploy/${target}.conf"
  fi
  [[ -f "${conf}" ]] || die "No existe ${conf}"

  load_foundry
  DEPLOY_PATH="/srv/www/${SITE_SLUG}" SITE_URL="${DOMAIN:+https://${DOMAIN}}"
  DEPLOY_PORT="22" KEEP_RELEASES="5" SSH_OPTS="" ENVIRONMENT="$(basename "${conf}" .conf)"
  # shellcheck source=/dev/null
  source "${conf}"

  [[ -n "${SITE_URL}" ]] || die "Falta la URL: pon DOMAIN en foundry.conf (o SITE_URL en ${conf})"
  local var
  for var in DEPLOY_HOST DEPLOY_USER DEPLOY_PATH SITE_URL; do
    [[ -n "${!var:-}" ]] || die "${conf}: falta ${var}"
    [[ "${!var}" != *CHANGE_ME* ]] || die "${conf}: ${var} sigue con CHANGE_ME"
  done
  # El nombre forma parte de la ruta y de la dirección (deploy/preview.conf).
  [[ "${ENVIRONMENT}" != preview || "${PREVIEW_NAME:-}" =~ ^[a-z][a-z0-9-]{0,30}[a-z0-9]-[a-z0-9]{10}$ ]] ||
    die "PREVIEW_NAME no válido: créalo con bin/preview name"
  [[ "${DEPLOY_PATH}" =~ ^/[A-Za-z0-9._/-]+$ ]] || die "DEPLOY_PATH inválido: ${DEPLOY_PATH}"
  [[ "${KEEP_RELEASES}" =~ ^[0-9]+$ && "${KEEP_RELEASES}" -ge 2 ]] || die "KEEP_RELEASES debe ser >= 2"
  [[ "${ENVIRONMENT}" =~ ^[a-z][a-z0-9-]*$ ]] || die "ENVIRONMENT inválido: ${ENVIRONMENT}"

  SITE_URL="${SITE_URL%/}"
  # BatchMode: nunca pide contraseña ni acepta a ciegas una huella de host nueva.
  # shellcheck disable=SC2206 # SSH_OPTS se parte en palabras a propósito
  SSH=(ssh -p "${DEPLOY_PORT}" -o BatchMode=yes ${SSH_OPTS} "${DEPLOY_USER}@${DEPLOY_HOST}")
  RSYNC_RSH="ssh -p ${DEPLOY_PORT} -o BatchMode=yes ${SSH_OPTS}"
  export RSYNC_RSH
}

# remote <script> [args...]: ejecuta un script bash en el servidor. Los
# argumentos se escapan uno a uno para que lleguen intactos como $1, $2…
remote() {
  local script="$1"
  shift
  local args=""
  (($# == 0)) || args="$(printf '%q ' "$@")"
  "${SSH[@]}" "bash -s -- ${args}" <<<"set -euo pipefail
__main() {
${script}
}
__main \"\$@\" </dev/null"
}

# run_node <dir> <comando>: Node local si cumple package.json (>= 22.23) y, si
# no, la imagen NODE_IMAGE con Docker. Pasa SITE_ENV al build.
NODE_IMAGE="${NODE_IMAGE:-node:22-bookworm-slim}"
run_node() {
  local dir="$1" cmd="$2"
  if command -v node >/dev/null 2>&1 && node -e 'const [a,b]=process.versions.node.split(".").map(Number);process.exit(a>22||(a===22&&b>=23)?0:1)'; then
    (cd "${dir}" && bash -c "${cmd}")
  else
    command -v docker >/dev/null 2>&1 || die "Hace falta Node 22.23+ o Docker para el build"
    docker run --rm -v "${dir}:/w" -w /w -u "$(id -u):$(id -g)" -e HOME=/tmp -e SITE_ENV="${SITE_ENV:-}" \
      --entrypoint sh "${NODE_IMAGE}" -c "${cmd}"
  fi
}

# Script remoto: apunta current a releases/<id> de forma atómica.
# shellcheck disable=SC2016 # se expande en el servidor
REMOTE_SWITCH='
path="$1"; id="$2"
cd "$path"
[[ -d "releases/$id/public" ]] || { echo "No existe releases/$id/public" >&2; exit 1; }
ln -sfn "releases/$id" current.tmp
mv -Tf current.tmp current
'

# health_check <sha>: current/REVISION es <sha> y la portada responde 200.
health_check() {
  local expected="$1" failures=0 revision code
  # shellcheck disable=SC2016 # se expande en el servidor
  revision="$(remote 'cat "$1/current/REVISION" 2>/dev/null || true' "${DEPLOY_PATH}")"
  if [[ "${revision}" == "${expected}" ]]; then
    printf '  \033[32m✓\033[0m current/REVISION = %s\n' "${expected:0:7}"
  else
    printf '  \033[31m✗\033[0m current/REVISION = %s (esperado %s)\n' "${revision:-vacío}" "${expected:0:7}"
    failures=$((failures + 1))
  fi
  code="$(curl -sk -4 --max-time 30 -o /dev/null -w '%{http_code}' "${SITE_URL}/" || true)"
  if [[ "${code}" == 200 ]]; then
    printf '  \033[32m✓\033[0m / -> %s\n' "${code}"
  else
    printf '  \033[31m✗\033[0m / -> %s\n' "${code}"
    failures=$((failures + 1))
  fi
  ((failures == 0))
}

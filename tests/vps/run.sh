#!/usr/bin/env bash
#
# Prueba de punta a punta del despliegue contra un VPS falso (Debian 13 en Docker).
#
#   tests/vps/run.sh           levanta, prueba y lo desmonta todo
#   tests/vps/run.sh --keep    deja el VPS en marcha (https://localhost:8444)
#
# Requisitos: Docker, rsync, ssh y curl. El build usa NODE_IMAGE si no hay Node
# 22.23+. Se prueba lo commiteado: las releases extra se crean con git
# commit-tree, sin tocar ramas ni la copia de trabajo.

# shellcheck disable=SC2016 # los comandos entre comillas simples se expanden en el VPS
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "${HERE}/../.." && pwd)"
KEEP=false
[[ "${1:-}" != "--keep" ]] || KEEP=true

export FAKE_VPS_SSH_PORT="${FAKE_VPS_SSH_PORT:-2223}" FAKE_VPS_HTTPS_PORT="${FAKE_VPS_HTTPS_PORT:-8444}"
SITE_URL="https://localhost:${FAKE_VPS_HTTPS_PORT}"
DEPLOY_PATH=/srv/www/mi_sitio

# Para git commit-tree: en CI no hay identidad de git.
export GIT_AUTHOR_NAME="Prueba" GIT_AUTHOR_EMAIL="prueba@example.com"
export GIT_COMMITTER_NAME="${GIT_AUTHOR_NAME}" GIT_COMMITTER_EMAIL="${GIT_AUTHOR_EMAIL}"

WORK="$(mktemp -d)"
export FAKE_VPS_KEY="${WORK}/id_ed25519"
ssh-keygen -q -t ed25519 -N "" -C fake-vps -f "${FAKE_VPS_KEY}"
export FAKE_VPS_REPO="${WORK}/repo"
mkdir "${FAKE_VPS_REPO}"
git -C "${ROOT}" archive HEAD | tar -x -C "${FAKE_VPS_REPO}"
CONF="${WORK}/staging.conf"
cat >"${CONF}" <<CONF
DEPLOY_HOST="127.0.0.1"
DEPLOY_USER="deploy"
DEPLOY_PORT="${FAKE_VPS_SSH_PORT}"
DEPLOY_PATH="${DEPLOY_PATH}"
SITE_URL="${SITE_URL}"
KEEP_RELEASES="2"
SSH_OPTS="-i ${FAKE_VPS_KEY} -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
CONF

failures=0
pass() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
fail() {
  printf '  \033[31m✗\033[0m %s\n' "$1"
  failures=$((failures + 1))
}
expect() { # expect <descripción> <comando…>
  local desc="$1"
  shift
  if "$@"; then pass "${desc}"; else fail "${desc}"; fi
}
step() { printf '\n\033[1m%s\033[0m\n' "$*"; }
quiet() { # quiet <log> <comando…>: guarda la salida y la muestra solo si falla
  local out="${WORK}/$1.log"
  shift
  "$@" >"${out}" 2>&1
  local rc=$?
  ((rc == 0)) || { sed 's/^/    | /' "${out}" | tail -n 25; }
  return "${rc}"
}
compose() { docker compose -f "${HERE}/compose.yml" "$@"; }
remote() {
  ssh -p "${FAKE_VPS_SSH_PORT}" -i "${FAKE_VPS_KEY}" -o BatchMode=yes -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR deploy@127.0.0.1 "$1"
}
current_rev() { remote "cat ${DEPLOY_PATH}/current/REVISION"; }
releases() { remote "ls -1 ${DEPLOY_PATH}/releases | wc -l"; }
http_code() { curl -sk -4 -o /dev/null -w '%{http_code}' "$@"; }
page() { curl -sk -4 "${SITE_URL}$1"; }
headers() { curl -skI -4 "${SITE_URL}$1"; }

# make_commit <texto> <mensaje> [padre]: commit suelto con otro lema en src/content.mjs
make_commit() {
  local idx="${WORK}/index" blob tree
  GIT_INDEX_FILE="${idx}" git -C "${ROOT}" read-tree "${3:-HEAD}"
  blob="$(git -C "${ROOT}" show "${3:-HEAD}:src/content.mjs" | sed "s|^  tagline: '.*',$|  tagline: '$1',|" |
    git -C "${ROOT}" hash-object -w --stdin)"
  GIT_INDEX_FILE="${idx}" git -C "${ROOT}" update-index --add --cacheinfo "100644,${blob},src/content.mjs"
  tree="$(GIT_INDEX_FILE="${idx}" git -C "${ROOT}" write-tree)"
  git -C "${ROOT}" commit-tree "${tree}" -p "${3:-HEAD}" -m "$2"
}

teardown() {
  compose down -v --remove-orphans >/dev/null 2>&1
  rm -rf "${WORK:?}"
}
if [[ "${KEEP}" == true ]]; then trap 'rm -rf "${WORK:?}"' EXIT; else trap teardown EXIT; fi
git_status_before="$(git -C "${ROOT}" status --porcelain)"

step "Arrancando el VPS falso"
compose down -v --remove-orphans >/dev/null 2>&1
quiet up compose up -d --build || exit 1
for _ in $(seq 1 60); do
  grep -q '\[fake-vps\] Listo' < <(compose logs vps 2>/dev/null) && break
  sleep 1
done
grep -q '\[fake-vps\] Listo' < <(compose logs vps) || { compose logs vps | tail -n 30; exit 1; }
for _ in $(seq 1 20); do remote true 2>/dev/null && break; sleep 1; done
expect "provisionado con deploy/server/provision-site.sh" remote true

step "Primer despliegue"
expect "bin/server-init" quiet init "${ROOT}/bin/server-init" "${CONF}"
expect "bin/deploy HEAD" quiet deploy1 "${ROOT}/bin/deploy" "${CONF}" HEAD
rev1="$(git -C "${ROOT}" rev-parse HEAD)"
expect "current/REVISION es HEAD" test "$(current_rev)" == "${rev1}"
expect "la portada responde 200" test "$(http_code "${SITE_URL}/")" == 200
expect "fuera de producción lleva noindex" grep -q 'noindex' < <(page /)
expect "robots.txt cerrado" grep -qx 'Disallow: /' < <(page /robots.txt)
expect "CSP estricta en la página" grep -q "script-src 'self'" < <(page /)
expect "REVISION no se sirve" test "$(http_code "${SITE_URL}/REVISION")" == 404
expect "páginas legales" test "$(http_code "${SITE_URL}/aviso-legal/")" == 200
expect "404 propia" grep -q 'Página no encontrada' < <(page /no-existe)
expect "X-Frame-Options DENY" grep -qi '^x-frame-options: DENY' < <(headers /)
expect "frame-ancestors 'none'" grep -qi "frame-ancestors 'none'" < <(headers /)
expect "HSTS también en /_astro/" grep -qi '^strict-transport-security' < <(headers "$(page / | grep -o '/_astro/[^"]*\.css' | head -n 1)")
expect "POST rechazado" test "$(http_code -X POST "${SITE_URL}/")" == 403
expect "ficheros ocultos denegados" test "$(http_code "${SITE_URL}/.env")" == 403

step "Nueva versión, limpieza y vuelta atrás"
rev2="$(make_commit 'Segunda versión de prueba' 'prueba 2')"
rev3="$(make_commit 'Tercera versión de prueba' 'prueba 3' "${rev2}")"
expect "bin/deploy versión 2" quiet deploy2 "${ROOT}/bin/deploy" "${CONF}" "${rev2}"
expect "bin/deploy versión 3" quiet deploy3 "${ROOT}/bin/deploy" "${CONF}" "${rev3}"
expect "se sirve la versión 3" grep -q 'Tercera versión de prueba' < <(page /)
expect "KEEP_RELEASES=2 conserva 2 releases" test "$(releases)" == 2
expect "bin/rollback" quiet rollback "${ROOT}/bin/rollback" "${CONF}"
expect "vuelve a la versión 2" test "$(current_rev)" == "${rev2}"
expect "y la sirve" grep -q 'Segunda versión de prueba' < <(page /)

step "Bloqueos"
expect "una ref vacía no despliega main" bash -c '! "$1" "$2" "" >/dev/null 2>&1' _ "${ROOT}/bin/deploy" "${CONF}"
remote "mkdir ${DEPLOY_PATH}/.deploy.lock"
expect "un despliegue en curso bloquea otro" bash -c '! "$1" "$2" HEAD >/dev/null 2>&1' _ "${ROOT}/bin/deploy" "${CONF}"
expect "y no cambia la web" test "$(current_rev)" == "${rev2}"
remote "rmdir ${DEPLOY_PATH}/.deploy.lock"
# En el repo de un cliente ya no queda relleno: entonces no hay nada que probar.
if git -C "${ROOT}" show HEAD:src/content.mjs | grep -q "['\"]CAMBIAR"; then
  expect "producción con textos CAMBIAR no compila" bash -c '! "$1" >"$2" 2>&1 && grep -q "textos «CAMBIAR»" "$2"' _ "${HERE}/build-production.sh" "${WORK}/prod.log"
fi

expect "la copia de trabajo no ha cambiado" test "$(git -C "${ROOT}" status --porcelain)" == "${git_status_before}"

echo
if ((failures)); then
  printf '\033[1;31m%d comprobaciones fallidas\033[0m\n' "${failures}"
  exit 1
fi
printf '\033[1;32mTodo correcto\033[0m\n'

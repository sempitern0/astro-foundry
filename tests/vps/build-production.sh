#!/usr/bin/env bash
# Build de producción de HEAD en una carpeta temporal (lo usa run.sh para
# comprobar que nunca se publica relleno). Sale con el código del build.
set -euo pipefail
# shellcheck source=bin/lib/common.sh
source "$(dirname "$0")/../../bin/lib/common.sh"
dir="$(mktemp -d)"
trap 'rm -rf "${dir:?}"' EXIT
git -C "${ROOT}" archive HEAD | tar -x -C "${dir}"
sed -i "s|^DOMAIN=.*|DOMAIN='ejemplo.es'|" "${dir}/foundry.conf"
SITE_ENV=production run_node "${dir}" 'npm ci --no-audit --no-fund --loglevel=error && npm run build'

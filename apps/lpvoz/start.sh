#!/usr/bin/env bash

set -Eeuo pipefail

LPVOZ_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MONOREPO_ROOT="$(cd "${LPVOZ_ROOT}/../.." && pwd)"

exec "${MONOREPO_ROOT}/start.sh" "$@"

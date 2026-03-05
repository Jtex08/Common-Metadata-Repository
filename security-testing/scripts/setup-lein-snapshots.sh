#!/usr/bin/env bash
set -euo pipefail

# Install local SNAPSHOT artifacts required by test modules that depend on in-repo libraries/apps.
# Usage:
#   security-testing/scripts/setup-lein-snapshots.sh

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

if ! command -v lein >/dev/null 2>&1; then
  echo "Leiningen not found. Installing to /usr/bin/lein ..."
  curl -fsSL https://raw.githubusercontent.com/technomancy/leiningen/stable/bin/lein -o /usr/bin/lein
  chmod +x /usr/bin/lein
  lein version >/dev/null
fi

modules=(
  site-templates
  schema-validation-lib
  schemas
  common-lib
  oracle-lib
  redis-utils-lib
  transmit-lib
  elastic-utils-lib
  acl-lib
  common-app-lib
  message-queue-lib
  spatial-lib
  umm-lib
  umm-spec-lib
  mock-echo-app
)

echo "Installing local SNAPSHOT modules to ~/.m2 ..."
for module in "${modules[@]}"; do
  echo "==> $module"
  (cd "$module" && lein install)
done

echo "Done. Local SNAPSHOT dependencies are installed."

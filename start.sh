#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"
: "${RUNTIME_DIR:?RUNTIME_DIR must point to the OpenCode runtime}"
: "${OPENCODE_WEB_DIR:?OPENCODE_WEB_DIR must point to worker metadata}"
PORT="${PORT:-3000}"
export PORT OPENCODE_WEB_DIR

/usr/bin/time -p mkdir -p "$OPENCODE_WEB_DIR"
if [[ -f package.json ]]; then
  if [[ -f package-lock.json ]]; then
    /usr/bin/time -p npm ci --no-audit --no-fund
  else
    /usr/bin/time -p npm install --no-audit --no-fund
  fi
  /usr/bin/time -p npm run build --if-present
fi

STATIC_DIR="$PROJECT_DIR"
if [[ -f "$PROJECT_DIR/dist/index.html" ]]; then
  STATIC_DIR="$PROJECT_DIR/dist"
fi
[[ -f "$STATIC_DIR/index.html" ]] || { echo "No built static index.html in $STATIC_DIR" >&2; exit 1; }
PROJECT_DIR="$PROJECT_DIR" STATIC_DIR="$STATIC_DIR" /usr/bin/time -p node -e 'const fs=require("node:fs"); const path=require("node:path"); fs.writeFileSync(path.join(process.env.OPENCODE_WEB_DIR,"deployment-output.json"), JSON.stringify({project:process.env.PROJECT_DIR,directory:process.env.STATIC_DIR}))'

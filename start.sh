#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"
: "${RUNTIME_DIR:?RUNTIME_DIR must point to the OpenCode runtime}"
: "${OPENCODE_WEB_DIR:?OPENCODE_WEB_DIR must point to worker metadata}"
PORT="${PORT:-3000}"
STATIC_DIR="$PROJECT_DIR/dist"
export PORT

run() { /usr/bin/time -p "$@"; }
run mkdir -p "$STATIC_DIR" "$OPENCODE_WEB_DIR" /home/runner/work/_temp/omgithub-web
[[ -f "$PROJECT_DIR/index.html" ]] || { echo "Missing source index.html in $PROJECT_DIR" >&2; exit 1; }
[[ -f "$PROJECT_DIR/game.js" ]] || { echo "Missing source game.js in $PROJECT_DIR" >&2; exit 1; }
# This project is dependency-free static HTML/JavaScript; copying the app is its build step.
PROJECT_DIR="$PROJECT_DIR" STATIC_DIR="$STATIC_DIR" run node -e 'const fs=require("node:fs"); const src=fs.readFileSync(`${process.env.PROJECT_DIR}/index.html`,"utf8"); const built=src.replace(/<\\/html>\\s*<script src="game\\.js"><\\/script>\\s*$/i,"</html>\\n"); fs.writeFileSync(`${process.env.STATIC_DIR}/index.html`,built); fs.copyFileSync(`${process.env.PROJECT_DIR}/game.js`,`${process.env.STATIC_DIR}/game.js`);'
PROJECT_DIR="$PROJECT_DIR" STATIC_DIR="$STATIC_DIR" run node -e 'const fs=require("node:fs"); const path=require("node:path"); const output="/home/runner/work/_temp/omgithub-web/deployment-output.json"; fs.mkdirSync(path.dirname(output),{recursive:true}); fs.writeFileSync(output,JSON.stringify({project:process.env.PROJECT_DIR,directory:process.env.STATIC_DIR}));'
[[ "$(run node -p 'JSON.parse(require("node:fs").readFileSync("/home/runner/work/_temp/omgithub-web/deployment-output.json","utf8")).directory')" == "$STATIC_DIR" ]] || { echo 'Deployment metadata did not point to the built static directory.' >&2; exit 1; }
echo "Serving $STATIC_DIR on 0.0.0.0:$PORT"
run python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$STATIC_DIR"

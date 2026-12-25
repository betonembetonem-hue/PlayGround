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
if [[ -f "$PROJECT_DIR/package.json" ]]; then
  run npm install --no-audit --no-fund
  run npm run build --if-present
else
  echo 'No package.json; static project has no dependencies to install.'
fi
PROJECT_DIR="$PROJECT_DIR" STATIC_DIR="$STATIC_DIR" run node -e 'const fs=require("node:fs"); const src=fs.readFileSync(`${process.env.PROJECT_DIR}/index.html`,"utf8"); const duplicate="\n<script src=\"game.js\"></script>\n"; const i=src.lastIndexOf(duplicate); const built=i>=0&&i>src.lastIndexOf("</html>")?src.slice(0,i)+"\n":src; if(!built.includes("</html>")) throw Error("Source index.html is incomplete"); fs.writeFileSync(`${process.env.STATIC_DIR}/index.html`,built); fs.copyFileSync(`${process.env.PROJECT_DIR}/game.js`,`${process.env.STATIC_DIR}/game.js`);'
PROJECT_DIR="$PROJECT_DIR" STATIC_DIR="$STATIC_DIR" run node -e 'const fs=require("node:fs"); const path=require("node:path"); const output="/home/runner/work/_temp/omgithub-web/deployment-output.json"; fs.mkdirSync(path.dirname(output),{recursive:true}); fs.writeFileSync(output,JSON.stringify({project:process.env.PROJECT_DIR,directory:process.env.STATIC_DIR}));'
PROJECT_DIR="$PROJECT_DIR" STATIC_DIR="$STATIC_DIR" run node -e 'const fs=require("node:fs"); const path=require("node:path"); const out=JSON.parse(fs.readFileSync("/home/runner/work/_temp/omgithub-web/deployment-output.json","utf8")); if(out.project!==process.env.PROJECT_DIR||out.directory!==process.env.STATIC_DIR||!path.isAbsolute(out.directory)||!out.directory.startsWith(process.env.PROJECT_DIR+path.sep)) throw Error("Deployment metadata must point to this project’s built static directory"); if(!fs.existsSync(path.join(out.directory,"index.html"))||!fs.existsSync(path.join(out.directory,"game.js"))) throw Error("Built static app is incomplete");'
echo "Serving $STATIC_DIR on 0.0.0.0:$PORT"
run python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$STATIC_DIR"

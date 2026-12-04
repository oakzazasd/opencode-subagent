#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"

mkdir -p "$CONFIG/agents" "$CONFIG/custom-plugins/orchestrator"
cp "$ROOT"/agents/*.md "$CONFIG/agents/"
cp "$ROOT/custom-plugins/orchestrator/index.ts" "$CONFIG/custom-plugins/orchestrator/index.ts"
echo "Copied agents and plugin to $CONFIG"

CFG="$CONFIG/opencode.json"
if [ ! -f "$CFG" ]; then
  echo
  echo "No $CFG found."
  echo "Copy opencode.example.json there, fill in your provider API key, then rerun ./install.sh"
  exit 0
fi

cp "$CFG" "$CFG.bak.$(date +%Y%m%d%H%M%S)"

python3 - "$CFG" <<'PY'
import json, sys
path = sys.argv[1]
with open(path) as f:
    data = json.load(f)

data.setdefault("default_agent", "build")
plugins = data.setdefault("plugins", [])
pkg = "./custom-plugins/orchestrator"
entry = {"package": pkg, "options": {"enabled": True, "agent": "build"}}

def is_ours(e):
    return e == pkg or (isinstance(e, dict) and e.get("package") == pkg)

if not any(is_ours(e) for e in plugins):
    plugins.append(entry)

with open(path, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
print("Updated", path)
PY

echo
echo "Done. Next:"
echo "  opencode reload"
echo "  opencode debug agents"

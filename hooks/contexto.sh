#!/usr/bin/env bash
# SessionStart: entrega roteamento.md como contexto adicional. Falha silenciosa = sessão segue como Claude puro.
set -u
raiz="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
arq="$raiz/roteamento.md"
[ -r "$arq" ] || exit 0
python3 - "$arq" "$raiz" <<'PY' 2>/dev/null || exit 0
import json, sys
txt = open(sys.argv[1], encoding="utf-8").read().replace("{{RAIZ}}", sys.argv[2])
print(json.dumps({"hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": txt}},
                 ensure_ascii=False))
PY

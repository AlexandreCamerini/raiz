#!/usr/bin/env bash
# Teste dos hooks do raiz, sem Claude: bash tests/teste.sh  → "OK: N verificações" ou a 1ª falha.
set -u
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/rn.XXXXXX")"
export RAIZ_DADOS="$T/dados" CLAUDE_PLUGIN_ROOT="$AQUI"
n=0
ok()   { n=$((n+1)); }
falha(){ echo "FALHA: $*"; exit 1; }
gate() { (cd "$T/proj" && CLAUDE_PROJECT_DIR="$T/proj" bash "$AQUI/hooks/gate.sh" "$@"); }
hook() { echo '{"hook_event_name":"Stop"}' | gate 2>"$T/err"; }

# contexto: JSON válido, com o caminho substituído
out="$(bash "$AQUI/hooks/contexto.sh")"
printf '%s' "$out" | python3 -c '
import json,sys; d=json.load(sys.stdin)["hookSpecificOutput"]
assert d["hookEventName"]=="SessionStart"; t=d["additionalContext"]
assert "{{RAIZ}}" not in t and sys.argv[1] in t and "swiftui-pro" in t' "$AQUI" || falha "contexto.sh"; ok
CLAUDE_PLUGIN_ROOT="$T/inexistente" bash "$AQUI/hooks/contexto.sh"; [ $? -eq 0 ] || falha "contexto sem roteamento deve sair 0"; ok

mkdir -p "$T/proj" && echo 'x=1' > "$T/proj/a.py"
# sem gate registrado → libera
hook; [ $? -eq 0 ] || falha "sem gate deve liberar"; ok
# gate que passa
gate definir "test -f a.py" >/dev/null || falha "definir"; ok
[ "$(gate mostrar)" = "test -f a.py" ] || falha "mostrar"; ok
hook; [ $? -eq 0 ] || falha "gate verde deve liberar"; ok
# mesmo estado: não reexecuta (comando trocado no registro por um que falharia, mas o código não mudou)
sed -i '' 's/test -f a.py/false/' "$RAIZ_DADOS/gates.tsv" 2>/dev/null || sed -i 's/test -f a.py/false/' "$RAIZ_DADOS/gates.tsv"
hook; [ $? -eq 0 ] || falha "código igual não deve reexecutar"; ok
# código mudou e o comando falha → exit 2 com a saída
gate definir "echo QUEBROU; false" >/dev/null
echo 'x=2' > "$T/proj/a.py"
hook; rc=$?; [ $rc -eq 2 ] || falha "falha deve devolver 2 (veio $rc)"; ok
grep -q QUEBROU "$T/err" && grep -q "tentativa 1/3" "$T/err" || falha "stderr sem saída"; ok
# tentativas esgotadas → libera com aviso
hook; hook; out="$(hook)"; rc=$?
[ $rc -eq 0 ] && printf '%s' "$out" | grep -q "turno liberado" || falha "após 3 falhas deve liberar com aviso ($rc)"; ok
# saída de build ignorada
gate definir "mkdir -p build && date > build/x" >/dev/null
hook; [ $? -eq 0 ] || falha "build verde"; ok
gate definir "false" >/dev/null; gate definir "mkdir -p build && date > build/x" >/dev/null  # zera estado
hook >/dev/null; sed -i '' 's/mkdir -p build \&\& date > build\/x/false/' "$RAIZ_DADOS/gates.tsv" 2>/dev/null
date > "$T/proj/build/y"
hook; [ $? -eq 0 ] || falha "mudança só em build/ não deve reexecutar"; ok
# repo sem registro em outro diretório não herda o gate
mkdir -p "$T/outro"; (cd "$T/outro" && echo '{}' | CLAUDE_PROJECT_DIR="$T/outro" bash "$AQUI/hooks/gate.sh"); [ $? -eq 0 ] || falha "isolamento por projeto"; ok
# entrada inválida
gate definir "" 2>/dev/null; [ $? -eq 64 ] || falha "definir vazio deve recusar"; ok
gate definir $'a\tb' 2>/dev/null; [ $? -eq 64 ] || falha "tab deve recusar"; ok
python3 -c 'import json;json.load(open("'"$AQUI"'/hooks/hooks.json"));json.load(open("'"$AQUI"'/.claude-plugin/plugin.json"))' || falha "json"; ok
rm -rf "$T"
echo "OK: $n verificações"

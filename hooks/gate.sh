#!/usr/bin/env bash
# Gate determinístico do raiz.
#
#   gate.sh definir "<cmd>"   registra o comando de build/teste DESTE projeto (fora do repo, por caminho)
#   gate.sh mostrar           imprime o comando registrado para o projeto atual
#   gate.sh                   hook Stop: se o código mudou desde a última aprovação, roda o comando
#                               exit 0 → turno pode encerrar · exit 2 → falha volta ao modelo (stderr)
#
# Segurança: o comando mora em $DADOS, nunca no repositório, então um repo clonado não executa nada sozinho.
# Degradação: sem python3, sem comando registrado ou fora de um diretório válido → exit 0 (Claude puro).
set -u

MAX="${RAIZ_MAX_TENTATIVAS:-3}"
LINHAS=40
DADOS="${RAIZ_DADOS:-${XDG_STATE_HOME:-$HOME/.local/state}/raiz}"
REG="$DADOS/gates.tsv"

modo="${1:-hook}"
input=""
[ "$modo" = "hook" ] && input="$(cat 2>/dev/null || true)"
campo() { printf '%s' "$input" | python3 -c "import sys,json; print(json.load(sys.stdin).get('$1',''))" 2>/dev/null; }

dir="${CLAUDE_PROJECT_DIR:-}"
[ -n "$dir" ] || dir="$(campo cwd)"
[ -n "$dir" ] || dir="$PWD"
cd "$dir" 2>/dev/null || exit 0
dir="$(pwd -P)"
chave="$(printf '%s' "$dir" | shasum | cut -c1-16)"
estado="$DADOS/$chave"

comando() { [ -f "$REG" ] && awk -F'\t' -v d="$dir" '$1==d {c=$2} END {print c}' "$REG"; }

# Impressão digital do código: caminho+mtime+tamanho, ignorando saídas de build.
digital() {
  python3 - <<'PY' 2>/dev/null
import hashlib, os
IGN = {".git", "build", ".build", "DerivedData", "node_modules", ".venv", "__pycache__", ".swiftpm"}
h = hashlib.sha1()
for raiz, dirs, arqs in os.walk("."):
    dirs[:] = sorted(d for d in dirs if d not in IGN and not d.endswith((".xcresult", ".xcarchive")))
    for a in sorted(arqs):
        p = os.path.join(raiz, a)
        try: s = os.stat(p)
        except OSError: continue
        h.update(f"{p}\0{s.st_mtime_ns}\0{s.st_size}\n".encode())
print(h.hexdigest())
PY
}

case "$modo" in
  definir)
    cmd="${2:-}"
    [ -n "$cmd" ] || { echo "uso: gate.sh definir \"<comando>\"" >&2; exit 64; }
    case "$cmd" in *$'\t'*|*$'\n'*) echo "comando não pode ter tab nem quebra de linha" >&2; exit 64;; esac
    mkdir -p "$DADOS" || exit 1
    { [ -f "$REG" ] && awk -F'\t' -v d="$dir" '$1!=d' "$REG"; printf '%s\t%s\n' "$dir" "$cmd"; } > "$REG.tmp" && mv "$REG.tmp" "$REG"
    rm -f "$estado.ok" "$estado.tent"
    echo "gate registrado para $dir: $cmd"
    exit 0 ;;
  mostrar)
    c="$(comando)"; [ -n "$c" ] && echo "$c" || echo "nenhum gate registrado para $dir"
    exit 0 ;;
  hook) ;;
  *) echo "modo desconhecido: $modo" >&2; exit 64 ;;
esac

command -v python3 >/dev/null || exit 0
cmd="$(comando)"
[ -n "$cmd" ] || exit 0

fp="$(digital)"
[ -n "$fp" ] || exit 0
[ -f "$estado.ok" ] && [ "$(cat "$estado.ok")" = "$fp" ] && exit 0

tent=0; [ -f "$estado.tent" ] && tent="$(cat "$estado.tent" 2>/dev/null || echo 0)"
if [ "$tent" -ge "$MAX" ]; then
  # Já devolveu MAX falhas para o mesmo estado: libera o turno e avisa, para não prender a sessão em loop.
  printf '{"systemMessage": "raiz: gate falhou %s vezes seguidas; turno liberado sem prova. Comando: %s"}\n' "$MAX" "${cmd//\"/\\\"}"
  rm -f "$estado.tent"
  exit 0
fi

saida="$(bash -c "$cmd" 2>&1)"; rc=$?
if [ $rc -eq 0 ]; then
  digital > "$estado.ok"   # recalcula: o próprio build pode ter tocado arquivos fora das pastas ignoradas
  rm -f "$estado.tent"
  exit 0
fi
echo $((tent + 1)) > "$estado.tent"
{
  echo "raiz gate: \`$cmd\` falhou (rc=$rc, tentativa $((tent + 1))/$MAX). Corrija a causa e encerre de novo. Últimas linhas:"
  printf '%s\n' "$saida" | tail -n "$LINHAS"
} >&2
exit 2

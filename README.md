# raiz 0.1

Raiz mínimo: o Claude Code puro faz o trabalho, numa sessão só. O plugin acrescenta apenas:

| Peça | Onde | O que faz | Custo |
|---|---|---|---|
| Roteamento | `roteamento.md`, injetado pelo `SessionStart` | diz *quando* invocar `swiftui-pro`, `tdd`, `diagnosing-bugs`, `design-with-claude:*`… e o que não fazer (docs de processo, UI tests não pedidos, orquestradores em cadeia) | cerca de 1 k tokens, em cache |
| Gate | `hooks/gate.sh`, no `Stop` | roda o build/teste registrado quando o código mudou e devolve a falha (exit 2), com no máximo 3 tentativas | só quando o código muda |

Sem portas, sem spec/ux/ui/tokens obrigatórios.

## Usar
```
claude --plugin-dir ~/dev/raiz        # experimentar
bash ~/dev/raiz/tests/teste.sh        # testes dos hooks (sem Claude)
```
O gate é opt-in por projeto. O próprio Claude o registra com `gate.sh definir "<cmd>"` (o comando mora em `~/.local/state/raiz`, fora do repo).

## Critério de aceite
Braço D do `~/.raiz/avaliacao-raiz-vs-raizplus/testar3.py`, conforme o adendo v2 do PREREGISTRO.md.

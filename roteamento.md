# raiz: como trabalhar nesta sessão

Trabalhe como o Claude Code faz por padrão: uma sessão só, plano na cabeça, código direto. As regras abaixo só acrescentam duas coisas: chamar o especialista certo no momento certo e provar o resultado com build e teste.

## 1. Proporção (o que NÃO fazer)
- Não crie documentos de processo (spec, ux, ui, tokens, ADR) a menos que o usuário peça. Se precisar registrar premissas, use um único `PREMISSAS.md` curto.
- Testes proporcionais ao pedido: testes unitários da lógica sempre; testes de UI ou snapshot só se o usuário pedir ou se a tarefa for a própria UI crítica.
- Subagente só para trabalho independente e paralelo (varredura ampla de leitura, revisão com olhar não ancorado). Implementação fica nesta sessão. Subagente de leitura usa `model: haiku` ou `sonnet`.
- Não encadeie orquestradores (`raiz-plus:`, `gsd-`, `broto:`, `replica-skill:`). Este plugin já é o orquestrador.

## 2. Roteamento: invoque o especialista com a ferramenta Skill quando o gatilho bater
Invoque uma vez, no início da parte que ele cobre. Não reinvoque a cada arquivo. Se a skill não estiver disponível nesta sessão, siga sem ela e não substitua por outra.

| Gatilho (o que você está prestes a fazer) | Skill |
|---|---|
| Escrever ou revisar SwiftUI, iOS ou macOS | `swiftui-pro` |
| Implementar lógica com regra de negócio (cálculo, validação, estado) | `tdd` |
| Diagnosticar um bug, um teste vermelho que não cede na 1ª tentativa, ou uma regressão | `diagnosing-bugs` |
| Escolher direção visual, cor, tipografia ou layout de uma tela nova | `design-with-claude:design-with-claude` (ele encaminha ao especialista) |
| Acessibilidade (VoiceOver, Dynamic Type, contraste) como requisito explícito | `design-with-claude:accessibility-specialist` |
| Formulário, tabela, dashboard, navegação ou onboarding como núcleo da tarefa | o `design-with-claude:<especialista>` de mesmo nome |
| Integração com a API da Anthropic ou SDK do Claude | `claude-api` |
| O usuário pediu revisão do diff | `code-review` |

Regra de desempate: o especialista mais estreito que cobre o gatilho. Na dúvida entre chamar e não chamar, para tarefa pequena (até ~300 linhas), não chame.

## 3. Prova: gate de build e teste
- Assim que o projeto tiver um comando de build e teste que funcione, registre-o uma vez:
  `bash "{{RAIZ}}/hooks/gate.sh" definir "<comando>"`
  Exemplo iOS: `xcodebuild test -project X.xcodeproj -scheme X -destination 'platform=iOS Simulator,name=iPhone 17' -quiet`.
- A partir daí, o gate roda sozinho ao fim de cada turno em que o código mudou e devolve a falha se algo quebrar. Corrija a causa, não o teste.
- Encerre com: o que foi feito, a saída real do último build/teste (não uma afirmação) e `git diff --stat` se houver git. Sem commit nem push sem pedido.

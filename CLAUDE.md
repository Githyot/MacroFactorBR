# HeavyFactor

Siga também o [AGENTS.md](AGENTS.md) (regras do Expo).

## Regra do conector do Claude: tudo o que o app faz, o Claude faz

O app é "agent-native": cada ação que a pessoa faz na tela tem uma ferramenta equivalente no conector
(`supabase/functions/mcp/tools.ts`), para o Claude conseguir ler e mudar tudo pela conversa.

- **Toda função nova do app ganha a ferramenta correspondente no mesmo PR**, nos dois apps: Expo (`src/`) e
  iPhone em Swift (`apple/`, branch do iPhone). Vale para criar, editar, apagar e para configurações.
- O conector grava **só nos campos que o app sincroniza**. No iPhone, a lista está em
  `apple/HeavyFactor/Store/CloudState.swift` (`merged`): um campo novo precisa entrar ali e no conector.
  Campos fora da lista somem no próximo envio do iPhone.
- Respeite o formato de cada app (veja o cabeçalho de `tools.ts` e `isSwiftState`): datas sem
  milissegundos, `reps` inteiras, pratos (`savedMeals`) como objeto por id no iPhone e lista no Expo,
  receitas só no Expo, medidas em `cm` por local no iPhone e campos `*Cm` no Expo.
- Nunca grave direto na tabela `user_state` nem publique a função `mcp` pelo painel ou por outro conector:
  tudo sai deste repositório pela ação **Supabase** (`.github/workflows/supabase-deploy.yml`), senão o
  próximo deploy apaga a mudança.
- Mudou algo em `src/domain` ou `src/data`? Rode `npm run mcp:build`. Teste com `npm run mcp:test` e
  acrescente um teste para cada ferramenta nova (de preferência nos dois formatos).
- A função `mcp` roda com `verify_jwt = false` de propósito: o Claude chega sem a chave anon. O código
  valida o token do usuário (`auth.getUser`) e lê e grava com esse token, então a RLS limita cada conta aos
  próprios dados. Não troque por service role.
- O cabeçalho `WWW-Authenticate` tem que ser só ASCII (o gateway descarta o cabeçalho com acento e o Claude
  deixa de achar o login).

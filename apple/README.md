# HeavyFactor para iPhone (Swift)

App nativo de iPhone em SwiftUI, com o visual Liquid Glass do iOS 26 e integração com o Apple Saúde.
Faz a mesma conta de calorias e macros do app em TypeScript (mesmas fórmulas, mesma base TACO).

## O que tem

- **Painel**: anel de calorias, grade de proteína/carboidrato/gordura, gasto diário, peso de tendência (gráfico),
  passos do dia e proteína por refeição.
- **Diário**: faixa de dias em vidro, grade de macros do dia, refeições com alimentos, copiar refeição de ontem,
  marcar dia de treino (ciclo de carboidrato).
- **Adicionar**: código de barras ao vivo (VisionKit) → Open Food Facts; se o produto não existir, foto da tabela
  nutricional (Vision, OCR em português) → leitura automática por 100 g (formatos RDC 429/2020 e 360/2003);
  cadastro manual; busca na TACO com sinônimos regionais (aipim/mandioca/macaxeira).
- **Estratégia**: metas explicadas, objetivo (massa, definição, recomposição), proteína g/kg, ciclo de carboidrato
  e gasto adaptativo (calculado pelo que você comeu e pela tendência do peso).
- **Perfil**: dados do corpo, Apple Saúde, histórico de pesagens.

## Apple Saúde

- Lê peso (inclusive de balanças inteligentes), altura, % de gordura, sexo, data de nascimento e passos.
- Grava no Saúde as pesagens feitas no app (e apaga só as que o próprio app gravou).
- Fica de olho em pesagens novas, inclusive com o app fechado (entrega em segundo plano), e recalcula as metas:
  o peso do perfil segue o **peso de tendência** (média móvel), que ignora oscilações de água e sal.
- Na primeira abertura, "Preencher com o Apple Saúde" completa o perfil.

## Layout em grade

Toda tela usa as mesmas medidas (`UI/Theme.swift` › `Layout`): margem de 16 pt, espaço de 12 pt entre células,
`Grid`/`LazyVGrid` com colunas flexíveis. Textos encolhem em vez de cortar (`.fitting()`), e a grade de
estatísticas cai para uma coluna quando a letra está muito grande (`AdaptiveGrid`). Assim nada sai do quadro do
iPhone SE ao Pro Max.

## Estrutura

```
apple/
  project.yml              projeto do XcodeGen (gera o HeavyFactor.xcodeproj)
  HeavyFactor.xcodeproj    já gerado, é só abrir
  HeavyFactor/             app (SwiftUI): telas, Apple Saúde, câmera
  HeavyFactorCore/         pacote Swift só com lógica (metas, alimentos, rótulo, peso) + testes
```

A base TACO (`HeavyFactorCore/Sources/HeavyFactorCore/Resources/taco.json`) é gerada da base do app TypeScript:
`npx tsx scripts/export-taco-swift.ts` (na raiz do repositório).

## Rodar no seu iPhone

Precisa de um Mac com **Xcode 26** ou mais novo.

1. Abra `apple/HeavyFactor.xcodeproj`.
2. Em *Signing & Capabilities*, escolha seu time (uma conta Apple gratuita serve para instalar no seu próprio
   aparelho; o certificado gratuito vale 7 dias).
3. Ligue o iPhone no Mac, ative o Modo de Desenvolvedor no iPhone (Ajustes › Privacidade e Segurança) e aperte ▶︎.

Sem Mac: o GitHub Actions (fluxo "iPhone (Swift)") compila o app e gera um `.ipa` sem assinatura
(`HeavyFactor-unsigned-ipa`), que pode ser instalado com Sideloadly ou AltStore usando seu Apple ID.

Se mudar o `project.yml`, gere o projeto de novo: `brew install xcodegen && cd apple && xcodegen generate`.

## Testes

```
cd apple/HeavyFactorCore && swift test
```

Rodam no Mac e no Linux (a lógica não depende de UIKit nem de HealthKit).

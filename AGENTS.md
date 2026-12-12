# Foca — guia do projeto

Leia inteiro antes de mexer no código. Vale para qualquer IA ou pessoa que trabalhe aqui.

Foca grava a tela no macOS e edita o vídeo com zoom automático. Só macOS 15+, Swift 6 nativo,
SwiftUI + AppKit, **quase sem dependências externas**: frameworks da Apple, mais o Sentry (falhas e travamentos) e o
PostHog (dados de uso), que só ligam com o aceite da pessoa.

## Como trabalhar aqui (Ponytail)

O melhor código é o que não foi escrito. Resolva o problema inteiro com o mínimo de código novo.

**Antes de escrever:** leia a tarefa e o código que ela toca. Liste tudo que a mudança precisa
alcançar (quem chama, testes, `Info.plist`, `Makefile`) e o que ela pode quebrar para quem usa
(gravações no disco, `edits.json` antigos). Isso é o escopo; recurso a mais não é.

**Escolha a primeira opção que resolve por completo:**

1. Precisa existir? Pule recurso, opção e flexibilidade que ninguém pediu, e diga numa linha o que pulou.
2. Já existe no projeto (um tipo, helper, padrão)? Use do jeito que o código ao redor usa.
3. Tem no SDK da Apple? Use. Uma peça da casa (`Glass.swift`, `FocaError`) ganha da nativa.
4. Dependência externa é a última opção: só quando resolver sem ela não dá ou dá muito mais trabalho, e com o ok do dono.
5. Cabe numa linha que se entende de primeira? Uma linha.
6. Senão, o mínimo de código que funciona.

**Regras:**

- Preguiça na solução, nunca na mudança: termine tudo que a tarefa exige, inclusive quem chama e os testes que quebram.
- Nada de abstração, protocolo, wrapper, opção ou código "para depois" que ninguém pediu. Protocolo só com duas implementações reais.
- Apagar ganha de adicionar. Mantenha as camadas e convenções abaixo.
- Comentário só para o *porquê* que o código não mostra, em uma linha, em português.
- Bug: antes de editar, ache com `grep` todo uso da função e corrija a causa uma vez, no código compartilhado.
- Código movido ou juntado leva junto o tratamento de erro e as validações.
- Entre opções do mesmo tamanho, escolha a que acerta os casos de borda.
- Lógica nova não trivial (um `if` com regra, um laço, um parser, conta de tempo ou geometria) deixa um teste pequeno.
- Atalho com limite conhecido leva o comentário `// shortcut: <o limite>, <quando melhorar>`.
- Nunca corte: tratamento de erro que evita perder gravação, permissões, acessibilidade, nada que foi pedido.
- **Termine a resposta** com uma ou duas linhas: o que você pulou ou não conferiu, e o risco que a pessoa precisa saber.

## Camadas

```
Sources/Foca/
  Model/       dados e formato no disco: o que é uma gravação e suas edições
  Recording/   grava tela, áudio, câmera e eventos         → usa só Model
  Render/      monta o quadro final e exporta o vídeo      → usa só Model
  UI/          peças de interface que mais de uma janela usa → usa só SwiftUI/Foundation
  Editor/      janela do editor                            → usa Model, Render e UI
  App/         casca: barra de menus, biblioteca, ajustes, permissões, janelas → usa tudo
```

**A direção é uma só: de baixo para cima.** Uma camada nunca usa tipo de uma camada acima ou ao lado
fora do que está desenhado acima. Em particular:

- `Model` não importa SwiftUI/AppKit e não conhece nenhuma outra pasta.
- `Recording` e `Render` não se conhecem: só se encontram pelos arquivos do `Project` e pelos tipos de `Model`.
- `Render` não tem interface: recebe `Project` + `Edits` e devolve quadros ou um arquivo.
- `Editor` não conhece `App`. Quem abre o editor é o `App` (`FocaApp`, `AppModel`). O que os dois
  precisam em comum vai para `UI/`.

Isso é o que deixa uma parte sair ou ser trocada sem mexer nas outras: o motor de gravação pode
mudar inteiro sem tocar no editor, e o editor pode sumir sem tocar na gravação.

### O que mora em cada pasta

| Pasta | Coloque aqui | Não coloque |
|---|---|---|
| `Model/` | `struct`/`enum` `Codable, Equatable, Sendable`; layout da pasta `.foca` (`Project`, `Library`); `FocaError`; constantes de ajuste fino (`ZoomTuning`) | código de tela, `UserDefaults`, I/O de mídia |
| `Recording/` | ScreenCaptureKit, AVCapture, gravadores, eventos de mouse/teclado, porta de entrada única: `RecordingSession` e sua configuração (`CaptureTarget`, `CaptureSources`, `RecordingConfig`) | edição, renderização, views |
| `Render/` | Core Image, compositor, câmera/zoom, cursor, fundos, exportação | estado de janela, `@Observable` |
| `UI/` | peça visual ou formatação usada por mais de uma janela (`Glass.swift`, `Format`) | estado, peça que só uma janela usa (fica na pasta dela até a segunda precisar) |
| `Editor/` | views e modelo da janela do editor; operações de edição puras em `extension Edits` (`EditOperations.swift`) | gravação, lógica de render que o export também precisa |
| `App/` | `FocaApp`, `AppModel`, menu, biblioteca, ajustes (`SettingsKey`), permissões, atalho global, overlays | regra de edição ou render |
| `Tests/FocaTests/` | um arquivo por camada (`<Camada>Tests.swift`) | |
| `docs/` | pesquisa e referências; o manual da marca (`docs/marca.html`: a foca, as cores, os tipos e o jeito de falar) | código |
| `design/` | arte-fonte (SVG); o `Makefile` gera o `Foca.icon` dela | |
| `site/` | a página foca.rafaelcesar.com (`public/`, Cloudflare Pages) | código do app |

Regra de bolso: **se o export precisa, é `Render`; se é salvo no disco, é `Model`; se só a janela usa, fica na pasta da janela.**

## Nomes e arquivos

- **Identificadores em inglês; comentários, textos da interface, nomes de teste e commits em português.**
- **Todo texto de tela é traduzível; o texto em português é a chave** do `Localizable.xcstrings` (idioma de origem pt-BR). Peça de
  interface recebe `LocalizedStringKey` (ou `LocalizedStringResource` quando o texto também vai para tooltip, acessibilidade ou enum); fora de
  View, `String(localized: "…")`, com a interpolação dentro (`"Exportado · \(peso)"`), nunca texto montado em `String` e localizado depois,
  nem frases coladas (singular e plural são duas frases). Nome de arquivo, título dado pela pessoa, id, log e a saída do comando `foca` não
  traduzem. `make strings` atualiza o catálogo, e toda chave nova precisa de tradução nos 5 idiomas (en, zh-Hans, es, pt-BR, fr): o teste cobra.
- **Nomes no positivo, no código e na interface.** Um booleano diz o que existe, aparece ou acontece, e `true` é isso:
  `hasBackground`, `shown`, `isVisible`, a chave "Fundo"; nunca `removesBackground`, `hidden`, `noX`, `isNotX`, `disabled`,
  a chave "Sem fundo". Ler `!hasBackground` é fácil; `!removesBackground` obriga a desfazer duas negações. Vale para campo
  salvo no disco, função (`showBackground(_ shown:)`) e rótulo da tela. Exceções: o nome da Apple (`isMuted`) e uma opção
  nomeada pela ação que ela faz, quando é assim que a pessoa a procura ("Esconder quando parado", `hideWhenIdle`).
- **Um arquivo por conceito, com o nome do tipo principal** (`EditorModel.swift` → `EditorModel`). Tipos auxiliares que só ele usa ficam no mesmo arquivo como `private`.
- Arquivo novo quando o conceito é novo ou o arquivo passa de ~400 linhas. Pasta nova só para uma camada nova; não crie subpastas dentro das camadas.
- Sufixos que o projeto já usa:

| Sufixo / forma | Para quê | Exemplos |
|---|---|---|
| `…View` | tela ou peça SwiftUI | `LibraryView`, `EditorView` |
| `…Model` | estado `@MainActor @Observable` de uma janela | `AppModel`, `EditorModel` |
| `…Commands` | itens de menu SwiftUI | `EditorCommands`, `LibraryCommands` |
| `…Session`, `…Engine`, `…Recorder`, `…Writer`, `…Tracker` | trabalhador de vida longa da gravação | `RecordingSession`, `CaptureEngine` |
| `…Job` | tarefa assíncrona com progresso | `ExportJob` |
| `enum` sem `case` | namespace de funções puras | `Exporter`, `FrameRenderer`, `Library`, `Settings` |
| `…Operations.swift` | `extension` com funções puras sobre um tipo de `Model` | `EditOperations.swift` |
| prefixo da janela | peças grandes de uma janela | `EditorInspector`, `EditorTimeline` |

## Como as partes se conectam

- **Dados passam como valor.** Os contratos entre camadas são os tipos de `Model` (`Project`, `Edits`, `RecordingInfo`, `InputEvent`, `ZoomSegment`). Não passe `EditorModel` ou `AppModel` para baixo.
- **Arquivos brutos nunca mudam.** Tudo que a pessoa edita vai em `Edits`, salvo ao lado da gravação.
- **Campo novo em tipo `Codable` salvo no disco tem valor padrão** e continua lendo arquivos antigos. Gravação antiga que deixa de abrir é perda de dados.
- **Erros:** jogue `FocaError` com texto em português para a pessoa; não crie outro tipo de erro.
- **Preferências do app:** chave em `SettingsKey`, padrão em `Settings`, lidas só no `App`, que monta a configuração (`RecordingConfig`) e passa adiante. Estado visual de uma janela (painel aberto ou fechado) pode ficar em `@AppStorage` na própria view, com chave prefixada pela janela (`"editor.showInspector"`).
- **Concorrência:** estado de interface é `@MainActor`; trabalho pesado (captura, render) fora dele, com `Sendable` explícito. `@unchecked Sendable` só com um comentário dizendo o que protege o estado.
- **Todo rolável usa `.softScrollEdge()`** (`UI/Glass.swift`): some suave nas bordas, sem linha sob o cabeçalho e sem
  barra de rolagem. Mostrar a barra é exceção pedida pelo dono (`.scrollIndicators(.automatic)` depois, com o porquê).
- **O cursor muda com o que está sob o mouse, sempre pelos modificadores de `UI/Pointer.swift`:**
  - `.clickable()`: mão apontando no que se clica (botão, peça de escolha, seletor, slider).
  - `.grabbable(dragging:)`: mão aberta no que se pega e arrasta; segurando, fecha até soltar.
  - `.cursor(.resizeLeftRight)` / `.cursor(.resizeUpDown)`: divisórias e bordas que redimensionam.
  - `.cursor(.iBeam)`, `.cursor(.crosshair)`: texto e mira.

  Toda peça nova que se clica, arrasta ou redimensiona ganha um deles, e só na peça (nunca num painel ou fundo inteiro, que
  espalharia o cursor pelo vazio). Num bloco posto com `.offset`, o modificador vem antes do `.offset`. **Nunca** use
  `pointerStyle`, `NSCursor.set/push/pop`, `onHover` trocando cursor, `addCursorRect` ou áreas de rastreio por conta
  própria: dentro da janela do SwiftUI (macOS 27), cada movimento do mouse devolve o cursor à seta, e qualquer desses
  caminhos pisca ou nem aparece. O que funciona é o de `Pointer.swift`: a peça só deixa uma marca (`MarkView`), e uma
  camada de AppKit por janela (`CursorLayer`), por cima e fora do SwiftUI, junta as marcas e declara as áreas de cursor
  (a de cima vence; `CursorAreas`). Mudar esse mecanismo exige testar na Aurora, com o mouse de verdade, todos os casos:
  passar andando e parado, clicar, arrastar, rolar.
- **Dados de uso e de falhas:** só `App/Telemetry.swift` importa o Sentry e o PostHog, e nada liga sem o aceite da pessoa
  (`SettingsKey.sharesUsage`). As outras camadas avisam com `Usage.x.post(…)` (`Model/Usage.swift`), que só aceita número,
  sim/não e caso de enum: nunca texto da pessoa, caminho, título ou nome de arquivo. Todo alerta ou painel modal roda por
  `Usage.modal(alert.runModal)`, que pausa o detector de travamento enquanto a pessoa lê. Os dois projetos ficam na União Europeia
  (Sentry `foca-aurora/foca`, PostHog em `eu.posthog.com`), como a política de privacidade promete.
- **Lógica fora das views.** View chama funções; a regra fica em função pura testável (`extension Edits`, `enum` namespace).

## Adicionar ou remover uma funcionalidade

Adicionar, de baixo para cima, parando na primeira camada que não precisa mudar:

1. `Model`: o dado novo, com padrão e leitura de arquivos antigos.
2. `Recording` ou `Render`: quem produz ou consome esse dado.
3. `Editor`/`App`: o controle na tela, chamando uma função pura.
4. Teste da regra nova no `<Camada>Tests.swift`.

Remover: apague o arquivo ou o campo, rode `grep` pelo nome em `Sources` e `Tests`, e garanta que
gravações salvas com o campo antigo ainda abrem. Se remover algo exige mexer em várias camadas,
é sinal de que alguém está pulando a direção das dependências: corrija isso.

## Testes

- Swift Testing (`import Testing`, `@Test`), nomes em português descrevendo o comportamento: `dividirCriaDoisTrechosEncostados`.
- Teste a regra (funções puras de `Model`, `Editor`, `Render`), não a aparência.
- Testes com gravação real ou imagem da interface só rodam com variável de ambiente (`FOCA_SAMPLE`, `FOCA_SNAPSHOT`, `FOCA_UI_SNAPSHOTS`); o cabeçalho de cada arquivo explica como.

## Comandos

```bash
swift build          # compila
swift test           # roda os testes
make run             # monta a Aurora local (build/FocaDev.app) assinada, fecha a que estiver aberta e abre a nova
make release VERSION=x.y.z  # monta o Foca.dmg (o que a pessoa baixa) e o Foca.zip + SHA-256 (a atualização), universais
make publish VERSION=x.y.z  # sobe a versão montada como pré-lançamento: só o Foca no canal de teste a recebe; envia os símbolos (dSYM) ao Sentry
make promote VERSION=x.y.z  # libera a mesma versão para todo mundo e envia o código (o site publica o changelog)
make aurora          # testa e monta a Aurora para distribuir (FocaAurora.dmg, .zip e .json em build/aurora.noindex), do commit
make aurora-publish  # envia a Aurora montada para a Release `aurora`; o git push na main roda os dois sozinho; envia os símbolos ao Sentry
make icon            # regenera o ícone a partir de design/foca.svg
make strings         # atualiza o Localizable.xcstrings com os textos novos da interface (chave que sumiu fica stale)
make cli             # instala o comando `foca-aurora` (o da Aurora local) e a skill `foca` no Claude Code e no Codex
node site/idiomas.test.mjs                     # confere as traduções do site
git push (com mudança em site/)                              # publica foca.rafaelcesar.com (Cloudflare Pages, projeto foca)
```

**Dois apps no mesmo Mac.** O que se compila é a **Foca (Aurora)** (`app.foca.Foca.dev`, comando `foca-aurora`, gravações em
Filmes/Foca Aurora, permissões próprias); o **Foca** (`app.foca.Foca`, comando `foca`) é o que todo mundo instala, pelo
`Foca.dmg` do site. Teste recurso novo na Aurora; teste a instalação no Foca. A Aurora tem ícone próprio (`FocaDev.icon`, com o
fundo de `design/aurora.svg`), o degradê da aurora só nos pontos que já o usam (`Design.accent` e `Design.accentFill`, botão
principal em degradê) e a foca em degradê na barra de menus, para ninguém confundir os dois abertos. Fora desses pontos, a
Aurora usa o mesmo azul do sistema que o Foca (sem cor de destaque própria: o verde não combinava).

**Uma branch só: a `main`.** O commit vai direto na `main` local e não publica nada; quem publica é o push (a Aurora e o
site), que só sai com o "pode" do dono. O push na `main` atualiza a Aurora; o Foca estável só muda com uma versão lançada da
`main` (`make release`, `publish` e `promote`, abaixo), então tudo que entra na `main` vai na versão seguinte. Recurso que deve
ficar só na Aurora: uma condição que lê a chave `FocaUpdates` (`aurora`), criada quando o primeiro precisar. Correção no
estável com a `main` cheia de coisa pela metade: uma branch tirada da última versão (`git switch -c correcao-0.4.x v0.4.1`),
lançada dali e apagada depois; o `make promote` envia a branch, e não a `main`, então a correção e o changelog voltam à `main`
à mão.

**A Aurora é também um canal público.** Quem quiser instala o `FocaAurora.dmg` ao lado do Foca e recebe a `main` antes de virar
versão. Todo `git push` que leva à `main` mudança no app roda o `.githooks/pre-push`: `make aurora`
(testes, build universal ad-hoc, `FocaAurora.dmg`, `.zip` e `.json`) e `make aurora-publish` (a Release fixa `aurora-latest`
de `rafaelcesartec/foca`, com endereços que não mudam; na transição, também a `aurora` do antigo `foca-releases`). Falhou, o push é barrado; `git push --no-verify` envia sem publicar.
A Aurora instalada se atualiza pelo número do build (commits na `main`); o build local (`make run`, `build/FocaDev.app`) nunca
se atualiza. Quem decide é a chave `FocaUpdates` que o Makefile põe no app (`stable`, `aurora` ou nenhuma).

**Toda versão passa pelo canal de teste antes de sair.** O Foca instalado no Mac de quem desenvolve fica no canal de teste
(`defaults write app.foca.Foca testChannel -bool true`, uma vez) e recebe o que o `make publish` sobe; os outros só veem a
versão depois do `make promote`. O arquivo testado é o que sai: nada é compilado de novo. Entre o `publish` e o `promote`
não dê `git push`: o changelog iria para o site antes da versão. Versão de teste com defeito é apagada
(o `make publish` imprime os comandos) e a correção sai com o número seguinte. Duas travas seguram a estável: o
`make release` recusa app que ainda não saiu na Aurora (diferente da `origin/main`), e o `make promote` recusa versão com
menos de 24 horas no canal de teste (`SOAK`) ou com falha aberta no Sentry naquela versão. `FORCE=1` passa pelas duas, só
para correção urgente (a branch tirada de uma versão também precisa dele). As versões ficam nas Releases do
`rafaelcesartec/foca`; até a 0.4.1 se espalhar, cada uma sobe também no antigo `rafaelcesartec/foca-releases` (`OLD_REPO`).

`make release VERSION=x.y.z` vem junto com a versão nova no topo de `site/public/changelog/index.html` e as chaves
`changelog.vX-Y-Z.*` nos 5 `site/i18n/*.json` (New, Improved e Fixed, escritos para quem usa o app: sem commits, site, testes
nem o que só existe em outra branch).

Para editar gravações a pedido (cortes, legendas, modelos, exportação), use o comando `foca`: ver
`docs/comando-foca.md`.

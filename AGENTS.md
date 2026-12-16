# Foca — guia do projeto

Leia inteiro antes de mexer no código. Vale para qualquer IA ou pessoa que trabalhe aqui.

Foca grava a tela no macOS e edita o vídeo com zoom automático. Só macOS 15+, Swift 6 nativo,
SwiftUI + AppKit, **quase sem dependências externas**: frameworks da Apple, a libjxl (exportação local em JPEG XL), o Sentry (falhas e travamentos) e o
PostHog (dados de uso). Sentry e PostHog só ligam com o aceite da pessoa.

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
| `site/` | a página foca.rafaelcesar.com (`public/` e `worker/`, Cloudflare Workers) | código do app |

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
  (a de cima vence; `CursorAreas`). Mudar esse mecanismo exige testar no Foca Dev, com o mouse de verdade, todos os casos:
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
make run             # monta o Foca Dev (build/FocaDev.app) assinado, fecha o que estiver aberto e abre o novo
make release VERSION=x.y.z  # roda os testes, monta o Foca.dmg (o que a pessoa baixa) e o Foca.zip + SHA-256 (a atualização), universais, e sobe como pré-lançamento: só o Foca no canal de teste a recebe; envia os símbolos (dSYM) ao Sentry
make promote VERSION=x.y.z  # libera a mesma versão para todo mundo e envia o código (o site publica o changelog)
make icon            # regenera as camadas do ícone e o carimbo DEV a partir dos SVGs em design/
make strings         # atualiza o Localizable.xcstrings com os textos novos da interface (chave que sumiu fica stale)
make cli             # instala o comando `foca-dev` (o do Foca Dev) e a skill `foca-dev` no Claude Code e na `.agents` (Codex, Antigravity, Grok Build)
node site/idiomas.test.mjs                     # confere as traduções do site
git push (com mudança em site/)                              # publica foca.rafaelcesar.com (Cloudflare Workers, Worker foca)
```

**Dois apps no mesmo Mac.** O que se compila é o **Foca Dev** (`app.foca.Foca.dev`, comando `foca-dev`, gravações em
Filmes/Foca Dev, permissões próprias), o build de desenvolvimento, que nunca se atualiza; o **Foca** (`app.foca.Foca`, comando
`foca`) é o que todo mundo instala, pelo `Foca.dmg` do site. Só o Foca Dev leva o carimbo vermelho DEV sobre o ícone
nos temas claro e escuro. O Makefile aplica o carimbo em uma cópia local de `Foca.icon`.
São duas versões: a de **desenvolvimento** (o Foca Dev, compilado aqui) e a de **produção** (o Foca, que todo mundo instala).
Teste recurso novo no Foca Dev; teste a versão que vai sair no Foca, pelo canal de teste. A Aurora deixou de ser canal
(dezembro de 2026) e o nome ficou para o tema escuro, a noite polar; "estável" virou "produção".
**"Atualizar a versão de produção"** é lançar tudo da `main` que ainda não saiu: `make release` e `make promote` da versão seguinte.

**Uma branch só: a `main`.** O commit vai direto na `main` local e não publica nada; o push publica só o site e só sai com o
"pode" do dono. O Foca muda com uma versão lançada da `main` (`make release` e `make promote`, abaixo), então tudo que entra
na `main` vai na versão seguinte. Correção na produção com a `main` cheia de coisa pela metade: uma branch tirada da última
versão (`git switch -c correcao-0.4.x v0.4.1`), lançada dali e apagada depois; o `make promote` envia a branch, e não a
`main`, então a correção e o changelog voltam à `main` à mão.

**Toda versão passa pelo canal de teste antes de sair.** Quem liga "Receber as novidades antes" nos Ajustes (`testChannel`),
como o Foca instalado no Mac de quem desenvolve, recebe o que o `make release` sobe; os outros só veem a
versão depois da promoção automática ou do `make promote`. O arquivo testado é o que sai: nada é compilado de novo. O `release` esconde a versão
no changelog do site (`hidden` na `<section>`) e o `promote` a mostra, então o `git push` sai a qualquer hora. O
`make release` roda os testes e recusa mudança sem commit nos arquivos do app (`APP_FILES`), porque a tag tem de ser o app
montado; o `make promote` recusa versão com menos de uma semana no canal de teste (`SOAK`, o padrão do mercado) ou com falha aberta no Sentry
naquela versão, e `FORCE=1` passa por ela só para correção urgente. As versões ficam nas Releases do
`rafaelcesartec/foca`.

**Bloquear uma versão com defeito.** Adicione a tag `vX.Y.Z` e o motivo em `.github/blocked-releases.json` e envie a mudança
à `main`. A Release continua disponível no canal de teste. A fila pula essa versão e o `make promote` recusa
publicá-la mesmo com `FORCE=1`. Lance a correção com o número seguinte e inclua nas notas as novidades da versão pulada.

**Promoção automática no GitHub Actions.** O workflow `promote.yml` roda todo dia às 05h17 UTC (02h17 em Fortaleza).
Cada pré-lançamento conta 168 horas desde a própria publicação. Do sexto ao sétimo dia, o workflow consulta o Sentry
para cada versão. A cada execução diária, só a primeira versão da fila em ordem numérica acima da produção pode sair.
Ao completar o prazo, ela passa por nova consulta da versão e do build nos últimos 90 dias, incluindo ocorrências
resolvidas e ignoradas. Se houver ocorrência, a fila fica parada até a investigação. Para pular a versão, registre o bloqueio.
Falha na consulta impede a publicação. O segredo `SENTRY_FOCA_READ` precisa de `event:read`.
Execuções manuais e repetições só verificam. A automática junta a tag à `main`, publica o changelog e promove a mesma Release.
Sincronize a `main` local depois da promoção. Teste com `python3 -B .github/test_promote.py`.

`make release VERSION=x.y.z` exige a versão nova no topo da aba Lançados, em `site/public/roadmap/index.html`, e as chaves
`changelog.vX-Y-Z.*` nos 5 `site/i18n/*.json` (New, Improved e Fixed, escritos para quem usa o app: sem commits, site, testes
nem o que só existe em outra branch).

Para editar gravações a pedido (cortes, legendas, modelos, exportação), use o comando `foca`: ver
`docs/comando-foca.md`.

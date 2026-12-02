# Plano: fork do Foca só gravador

Status: planejamento, nada criado. Se sair do papel, vira um fork deste repositório; a `main` continua como está.

## A ideia

O Foca para de editar. Ele grava bem e entrega uma pasta pronta para uma IA editar com a ferramenta que a pessoa
quiser (Claude Code, Codex, Antigravity, com video-use, HyperFrames ou outra). O valor está nos arquivos separados:
juntar tudo num MP4 só limita a edição; entregar cada fonte crua, sincronizada e explicada deixa fazer qualquer coisa.

## O fluxo

1. **Antes de gravar, na barra de menus:** tela ou aplicativo, fontes (câmera, microfone, som do sistema) e os ajustes
   que mudam a matéria-prima, como o estilo do mouse.
2. **Grava.**
3. **Ao parar,** o Foca fecha a pasta: arquivos crus, as versões prontas e o guia.
4. **A pessoa abre a pasta no agente** e edita com as ferramentas que quiser.

## Regra para decidir o que é ajuste e o que é dado

- **Ajuste antes de gravar:** muda um arquivo gerado. Vai para os Ajustes do app.
- **Decisão de edição:** zoom, fundo, layout, posição da bolha. O Foca não aplica; calcula e entrega como sugestão em
  `plan.json`, e a IA usa ou ignora.

### Ajustes que passam para antes da gravação

Hoje moram em `CursorStyle` (`Model/Edits.swift`), editados por gravação. No fork viram preferência do app
(`SettingsKey` + `Settings`), lida no `App` e passada à gravação:

| Ajuste | Hoje em `CursorStyle` |
|---|---|
| Formato do cursor: do sistema, moderno, ponto | `shape` |
| Tamanho | `size` |
| Suavização | `smoothing` |
| Efeito no clique (tipo e cor) | `clickEffect`, `clickStyle`, `clickColor` |
| Esconder o mouse parado | `hideWhenIdle` |
| Mostrar o cursor | `visible` |

Outros candidatos: tirar o ruído do microfone (já gera `microphone-clean.m4a`), espelhar a câmera. Em aberto: o que
mais entra aqui.

## A pasta

Tudo começa no mesmo instante: o segundo 0 é o primeiro quadro de `screen.mov`.

| Arquivo | Hoje | No fork |
|---|---|---|
| `screen.mov` | tela sem cursor; no modo Janela, com transparência | igual, é a fonte da verdade e nunca muda |
| `screen-cursor.mov` | — | **novo**: a tela com o cursor no estilo dos Ajustes, já suavizado, feito ao parar |
| `camera.mov` | existe | igual |
| `microphone.m4a`, `microphone-clean.m4a` | existe | igual |
| `system.m4a` | trilha de áudio dentro de `screen.mov` | **arquivo separado**, para os quatro principais ficarem à vista |
| `events.json` | mouse, cliques, teclas, cursor de texto; posições 0…1 com origem em cima | igual |
| `cursors/` + `recording.json` | imagem e ponta (hotspot) de cada cursor | igual |
| `faces.json`, `still.json` | rosto na câmera, tela parada | igual |
| `transcript.json` | o Foca transcreve no Mac quando pedem | **feito ao parar**, palavra por palavra com tempo |
| `plan.json` | — | **novo**: as decisões do padrão Foca (abaixo) |
| `LEIA-ME.md` | — | **novo**: o guia da pasta para qualquer agente |

### `plan.json`: o padrão Foca como dado

O que hoje o `Render` calcula e não sai de lá. Tempos em segundos da gravação.

- **Zooms:** início, fim, ampliação e ponto de foco (a mesma regra do `foca zoom generate`: clique em controle, caret,
  seleção, clique triplo).
- **Cursor suavizado:** o caminho já passado pela suavização (`CursorTrack`), para quem quer desenhar o cursor por conta.
- **Desvio da bolha da câmera:** quando sai do canto e quando volta (`BubblePath` em `Render/CameraPath.swift`).
  Depende do layout (canto, tamanho e formato da bolha, tamanho do vídeo): o plano diz para qual layout foi calculado,
  e um comando recalcula para outro.
- **Trechos de só câmera e de tela parada:** da regra da câmera automática (`Model/Timeline.swift`, `still.json`).
- **Silêncios:** candidatos a corte, como o `foca cut-silences` acha.

### `LEIA-ME.md`: o que o guia precisa dizer

- Segundo 0 = primeiro quadro de `screen.mov`; as fontes estão sincronizadas.
- **Um corte vale para todas as fontes juntas:** o mesmo intervalo sai de tela, câmera, microfone e som do sistema.
- Posições de 0 a 1, origem em cima; fora disso é fora da área gravada (outro monitor).
- `screen.mov` não tem cursor: use `screen-cursor.mov`, ou desenhe com `events.json` + `cursors/` + `plan.json`.
- No modo Janela a tela tem transparência: precisa de um fundo por baixo.
- Como aplicar cada parte do `plan.json`.
- Vira também uma skill instalada no Claude Code e no Codex, como a do `foca` hoje (`AgentSetup`).

## Encaixe com as ferramentas

### video-use (browser-use)

Lido no README e no `SKILL.md`. Faz corte de fala (palavra de preenchimento, recomeço, silêncio), legenda, color grade,
overlays e autoavaliação; gera `edit/edl.json` e `edit/final.mp4`.

- **Pensa em takes independentes**, sem trilhas sincronizadas. A regra dele é "todo corte vale para áudio e vídeo do
  mesmo clipe". O `LEIA-ME.md` precisa estender isso: um intervalo da EDL vale para as quatro fontes.
- **Transcrição pela ElevenLabs Scribe, paga**, guardada em `transcripts/<nome>.json` e lida pelo `pack_transcripts.py`.
  Se o Foca escrever o `transcript.json` também nesse formato e nesse caminho, provavelmente o video-use pula a
  transcrição. Não está escrito que funciona: testar.
- Color grade, legenda e animação são opcionais e desligados por padrão (grade `none`). Bom para gravação de tela.
- Chama o HyperFrames para overlays (`hyperframes init` / `render`, WebM quando precisa de transparência). Pede Node 22+.

### HyperFrames

Monta a composição: tela (ou `screen-cursor.mov`), bolha da câmera, fundo, zooms do `plan.json` e as animações nos
trechos de só câmera.

### Um caminho possível

video-use decide os cortes (EDL) → HyperFrames monta as fontes com o `plan.json` e anima → MP4.

## O que o fork apaga e o que fica

- **Sai:** a janela do editor (`Editor/`), o chat com agentes, o export, e a parte do `foca` que edita `edits.json`.
- **Fica:** `Recording/` inteiro, `Model/`, e de `Render/` só o necessário para `screen-cursor.mov` e `plan.json`
  (caminho do cursor, sprite do cursor, câmera/zoom, desvio da bolha).
- Tamanho de hoje para referência: `Editor/` + `Render/` ≈ 17,6 mil linhas; `Recording/` + `Model/` ≈ 3,2 mil.

## Etapas, se for fazer

1. Fork; apagar `Editor/` e o que só ele usa; o app abre a pasta no Finder ao parar.
2. Ajustes do cursor no app (de `CursorStyle` para `SettingsKey`).
3. Ao parar: `system.m4a`, `screen-cursor.mov`, `transcript.json`, `plan.json`, `LEIA-ME.md`.
4. Skill da pasta para Claude Code e Codex.
5. Teste de ponta a ponta numa gravação real com video-use e HyperFrames.

## Riscos e perguntas em aberto

- **Tempo de render do HyperFrames** num vídeo longo com quatro fontes. Não medido; é o maior risco.
- **Tempo ao parar a gravação:** gerar `screen-cursor.mov` e transcrever leva de segundos a minutos. Talvez em segundo
  plano, com a pasta já usável.
- **Espaço:** `screen-cursor.mov` dobra o tamanho da tela.
- **Transcrição no Mac só no macOS 26.** No macOS 15 o `transcript.json` não sai, e fica para a ferramenta (ElevenLabs
  no video-use).
- **O desvio da bolha muda com o layout:** se a composição puser a câmera em outro lugar, o plano precisa ser recalculado.
- **Quem é o público:** sem editor, o Foca fica para quem usa agente. Isso muda a promessa da lista de espera do site.
- Quais outros ajustes entram antes da gravação.

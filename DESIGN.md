---
name: Foca (site)
description: O site foca.rafaelcesar.com como um mergulho só, do amanhecer na superfície à noite polar com a aurora.
colors:
  sky: "#DCE8EF"
  ice: "#F5F8FA"
  glacier: "#9CC3D8"
  ink: "#0E2A3B"
  ink-hover: "#1D4560"
  ink-soft: "#34495A"
  seal: "#5E656C"
  chip-light: "#E6EEF3"
  deep-water: "#0B2A42"
  ice-soft: "#C9DAE5"
  ice-faint: "#9FB6C6"
  night: "#0F1B3F"
  mint: "#36E6A0"
  violet: "#9A62FF"
  rec: "#E5484D"
typography:
  display:
    fontFamily: "Newsreader, Iowan Old Style, Palatino Linotype, Georgia, serif"
    fontSize: "clamp(44px, min(6.4vw, 10svh), 96px)"
    fontWeight: 400
    lineHeight: 0.98
    letterSpacing: "-0.035em"
  headline:
    fontFamily: "Newsreader, Iowan Old Style, Palatino Linotype, Georgia, serif"
    fontSize: "clamp(42px, 5.6vw, 72px)"
    fontWeight: 400
    lineHeight: 1.08
    letterSpacing: "-0.025em"
  section:
    fontFamily: "Newsreader, Iowan Old Style, Palatino Linotype, Georgia, serif"
    fontSize: "clamp(38px, 4.4vw, 60px)"
    fontWeight: 400
    lineHeight: 1.08
    letterSpacing: "-0.025em"
  title:
    fontFamily: "Newsreader, Iowan Old Style, Palatino Linotype, Georgia, serif"
    fontSize: "21px"
    fontWeight: 400
    lineHeight: 1.2
    letterSpacing: "-0.015em"
  lead:
    fontFamily: "Hanken Grotesk, -apple-system, BlinkMacSystemFont, Segoe UI, system-ui, sans-serif"
    fontSize: "20px"
    fontWeight: 400
    lineHeight: 1.5
  body:
    fontFamily: "Hanken Grotesk, -apple-system, BlinkMacSystemFont, Segoe UI, system-ui, sans-serif"
    fontSize: "17px"
    fontWeight: 400
    lineHeight: 1.5
  label:
    fontFamily: "Hanken Grotesk, -apple-system, BlinkMacSystemFont, Segoe UI, system-ui, sans-serif"
    fontSize: "15.5px"
    fontWeight: 600
    lineHeight: 1.3
  mono:
    fontFamily: "JetBrains Mono, ui-monospace, SF Mono, Menlo, Consolas, monospace"
    fontSize: "14px"
    fontWeight: 400
    lineHeight: 1.5
rounded:
  inline: "6px"
  code: "12px"
  card: "16px"
  panel: "20px"
  stage: "24px"
  pill: "999px"
spacing:
  gutter: "24px"
  gutter-phone: "18px"
  max: "1240px"
  reading: "720px"
  section-y: "120px"
  page-top: "88px"
components:
  button-primary:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.ice}"
    typography: "{typography.label}"
    rounded: "{rounded.pill}"
    padding: "0 26px"
    height: "50px"
  button-primary-hover:
    backgroundColor: "{colors.ink-hover}"
  button-primary-deep:
    backgroundColor: "{colors.ice}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    height: "50px"
  button-primary-deep-hover:
    backgroundColor: "{colors.sky}"
  button-small:
    rounded: "{rounded.pill}"
    padding: "0 17px"
    height: "38px"
  button-ghost:
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    padding: "0 26px"
    height: "50px"
  button-aurora:
    backgroundColor: "{colors.mint}"
    textColor: "#062A1F"
    rounded: "{rounded.pill}"
    height: "50px"
  chip:
    backgroundColor: "{colors.chip-light}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    padding: "8px 16px"
  roadmap-item:
    rounded: "{rounded.card}"
    padding: "18px 20px 20px"
  panel:
    rounded: "{rounded.panel}"
    padding: "34px 38px 26px"
  command:
    backgroundColor: "{colors.chip-light}"
    typography: "{typography.mono}"
    rounded: "{rounded.code}"
    padding: "12px 16px"
  nav:
    typography: "{typography.label}"
    height: "68px"
---

# Design System: Foca (site)

## Overview

**Creative North Star: "Mergulho polar"**

Rolar o site é descer por um mar só. No topo, a água calma do Ártico ao amanhecer, desenhada por um shader WebGL em tela
cheia, com a bola vermelha de gravar boiando à direita do centro e o horizonte a uns 62% da tela. Logo abaixo, a câmera
mergulha: a superfície vista de baixo, e então fotos reais cobrem o canvas, primeiro o gelo visto de baixo com a luz azul
filtrada, depois a noite polar com a aurora, que vira o rodapé. A profundidade é a única variável do sistema: ela decide a
cor do fundo, o tom do texto (escuro na superfície, claro no fundo) e o vidro do topo.

As páginas internas não animam o mar. Cada uma mora numa profundidade fixa, declarada no `<body data-depth>`: Download,
Novidades, Privacidade e 404 na superfície; Recursos e Roadmap sob o gelo; Doar na noite polar. O topo dessas páginas é a
foto da sua profundidade, que se dissolve na cor lisa do fundo antes do texto corrido.

A prova é sempre o Foca de verdade: o antes e depois é a mesma gravação real, em dois vídeos que andam juntos, e o filme de
um minuto é montado só com essa gravação. O site nunca encena a interface do app. O único gesto inventado é o da água, e ele
faz o que o Foca faz: o anel vermelho do clique e o zoom naquele ponto, com a curva do Foca.

**Key Characteristics:**
- Um mar só, três profundidades: superfície (WebGL), sob o gelo (foto), noite polar (foto da aurora).
- O tom do texto segue a profundidade; nunca texto claro sobre o céu nem escuro sobre o fundo.
- Vermelho só do gravar: a bola, o anel do clique e o ponto do que está sendo feito agora.
- Títulos em Newsreader 400 apertada; texto em Hanken Grotesk; mono só em comando que roda de verdade.
- Seções centradas, título e conteúdo no mesmo eixo.
- Vídeo e captura reais do Foca; nada desenhado imitando o app.
- Rolável sem barra, com a ponta que some em vez de cortar.
- Sem script, fonte ou widget de terceiros, sem telemetria: fontes servidas do próprio domínio.

## Colors

Paleta fria do Ártico, do céu do amanhecer à tinta do mar, com um vermelho só e a aurora guardada para a noite.

### Primary
- **Tinta do mar** (ink): cor do texto e do botão principal na superfície. É a âncora: o "Baixar para Mac" na superfície é
  tinta do mar sobre gelo, e passa para tinta mais clara (ink-hover) ao passar o mouse.
- **Gelo** (ice): fundo da superfície e cor do texto e do botão principal no fundo (o botão inverte: gelo com texto em
  tinta do mar, e o céu no hover).

### Secondary
- **Céu do amanhecer** (sky): topo das páginas da superfície (degradê do céu ao gelo em 70vh), cor do tema do navegador e
  hover do botão claro no fundo.
- **Glaciar** (glacier): seleção de texto, os marcadores redondos das listas (7 px) e o `$` do terminal.

### Tertiary
- **Vermelho REC** (rec): o vermelho do gravar. Aparece em três lugares e só neles: a bola que boia no shader, o anel do
  clique na água (3 px, 104 px de diâmetro) e o ponto parado antes de "Em andamento" no roadmap.
- **Aurora menta** (mint) e **violeta** (violet): só na noite. A menta é o botão do canal Aurora no Download (com o palco
  em noite), a borda do cartão de doação no hover e a luz do céu da aurora (`aurora-ceu.svg`); a violeta vive só nesse céu.

### Neutral
- **Tinta suave** (ink-soft) e **cinza foca** (seal): texto de apoio e notas na superfície.
- **Gelo suave** (ice-soft) e **gelo apagado** (ice-faint): os mesmos papéis no fundo.
- **Pílula clara** (chip-light): fundo de chip, de comando e do seletor de canal na superfície; no fundo vira gelo a 10%.
- **Água funda** (deep-water): fundo liso de sob o gelo, atrás do topo e das seções antes do primeiro quadro.
- **Noite polar** (night): fundo liso da noite.
- Linhas: tinta do mar a 14% (fio) e 30% (contorno do botão fantasma) na superfície; gelo a 16% e 34% no fundo.

### Named Rules
**The Red Is Recording Rule.** O vermelho REC marca só o que é gravar: a bola, o anel do clique e o ponto do que está
sendo feito agora. Nunca botão, link, alerta, destaque de texto nem decoração.

**The Aurora At Night Rule.** Menta e violeta só aparecem quando o palco é a noite polar (rodapé, Doar, o canal Aurora no
Download). Na superfície e sob o gelo, a cor de ação é tinta do mar ou gelo.

**The Depth Sets The Tone Rule.** Toda superfície declara sua profundidade (`data-depth` no body) ou seu tom
(`data-tone="light|dark"` numa seção) e herda dele texto, linha, painel, botão e foco. Cor de texto escrita à mão fora
desses dois tons é exceção.

## Typography

**Display Font:** Newsreader (com Iowan Old Style, Palatino Linotype, Georgia)
**Body Font:** Hanken Grotesk (com a fonte do sistema)
**Label/Mono Font:** JetBrains Mono, só em comando real

**Character:** uma serifa editorial de peso 400, apertada e com quebra equilibrada, sobre uma grotesca limpa que faz todo o
trabalho de interface. As três famílias são servidas do próprio site (`/fontes/`, licença OFL), em 400 e, na grotesca,
600; nada vem do Google.

### Hierarchy
- **Display** (400, até 96 px, altura de linha 0,98, -0,035em): só o título do topo da inicial; no celular, 40 a 52 px.
- **Headline** (400, 42 a 72 px, 1,08): o título de cada página interna.
- **Section** (400, 38 a 60 px, 1,08): o título de cada seção da inicial, com no máximo 15em de largura.
- **Title** (400, 21 a 30 px): títulos de cartão (roadmap, recursos, doação), perguntas do FAQ e as frases ditas à IA.
- **Lead** (400, 20 px, 1,5, no máximo 36em): a linha de apoio sob cada título; 18 px no celular.
- **Body** (400, 17 px, 1,5): texto corrido; na privacidade, 17,5 px com 1,6 e coluna de 720 px.
- **Label** (600, 15,5 px): navegação, botões (16 px), pílulas, chips sobre o vídeo (13,5 px) e cabeçalhos do rodapé.
- **Mono** (400, 14 a 15 px): o terminal do código aberto, os comandos `foca` ao lado de cada pedido à IA e o comando do
  Homebrew no Download.

### Named Rules
**The Real Command Rule.** JetBrains Mono só em texto que se digita num terminal e roda. Nunca rótulo, número, data,
etiqueta acima de título nem enfeite em caixa-alta.

**The One Weight Serif Rule.** Newsreader só em 400. Ênfase vem do tamanho e do espaço, nunca de negrito na serifa.

## Layout

Coluna central de até 1240 px com margem de 24 px (18 px abaixo de 560 px). Na inicial, cada seção ocupa no mínimo a altura
da tela, com o conteúdo no meio e 120 px de respiro (96 px no celular); a profundidade do mar é interpolada entre o centro de
uma seção e o da seguinte com o smoothstep do Foca, então cada seção tem um patamar de cor.

Tudo é centrado: título, linha de apoio e conteúdo no mesmo eixo. Grades dentro da seção são permitidas (as três edições em
três colunas, os pares pedido e comando, os três fatos, o quadro do roadmap em quatro colunas), mas o título fica sempre em
cima e no centro, nunca de um lado com o conteúdo do outro.

O topo das páginas internas é a foto da profundidade da página com altura de 440 a 780 px, que se dissolve (máscara a partir
de 45%) na cor lisa; nas páginas de leitura ela para em 420 px para o texto ficar sobre cor lisa. Topo fixo de 68 px (64 px no
celular); abaixo de 1020 px a navegação vira o menu de folha e abaixo de 1000 px o seletor de idioma vira o globo.

O roadmap é um quadro: Lançado ocupa duas frações em duas faixas, Em andamento, Planejado e Ideias uma cada. Abaixo de 1200 px
vira uma lista por coluna, de até 640 px, com atalhos em pílula no topo e o título da coluna preso ao rolar, em vidro.

**The Title Over Content Rule.** Seção nunca põe o título de um lado e o conteúdo do outro; título, apoio e conteúdo
seguem o eixo central do topo.

## Elevation & Depth

A profundidade é luz, não sombra. O fundo é o mar (canvas fixo e as fotos que o cobrem) e as peças flutuam sobre ele como
vidro: painel branco opaco na superfície, água escura a 46% com desfoque de 18 a 22 px no fundo, contorno de 1 px por dentro.
A sombra de caixa fica para o que sai do plano: o aviso do download, a folha do menu, o filme e a moldura do antes e depois.

Sobre as fotos, a legibilidade vem de véus, não de caixas. Atrás do texto de cada seção escura há uma mancha de água escura
(70%, 60% na aurora) desfocada em 48 px; títulos e apoio no escuro levam uma sombra de texto larga e suave; o shader limita
a luminância de tudo que está sob a água a 0,1. Na superfície sem WebGL, um véu claro (gelo a 82% até 66%) segura o título
sobre a foto.

### Shadow Vocabulary
- **Moldura do vídeo** (`inset 0 0 0 1px rgba(245,248,250,.22), 0 30px 60px -30px rgba(2,14,26,.6)`): o antes e depois.
- **Aviso** (`0 18px 50px rgba(5,20,34,.35)`): o aviso de "Abrir Mesmo Assim" que sobe ao baixar.
- **Folha** (`0 18px 32px rgba(5,20,34,.18)`): o menu de celular.
- **Puxador** (`0 4px 14px rgba(2,14,26,.35)`): o botão redondo da linha do antes e depois.
- **Pílula ativa** (`0 1px 3px rgba(14,42,59,.18)`): o canal escolhido no Download.

### Named Rules
**The Veil Not Box Rule.** Texto claro sobre foto ganha um véu desfocado e uma sombra de texto, nunca uma caixa sólida
atrás. A foto continua à vista.

**The Glass Follows Depth Rule.** O topo é transparente parado sobre o céu, vidro claro na superfície e vidro escuro a
partir do mergulho; ele só escurece quando a linha d'água já passou por ele.

## Shapes

Cantos macios e uma pílula. Botões, chips, seletores, pílulas sobre o vídeo e o índice dos recursos são pílulas (999 px).
Cartões do roadmap têm 16 px, painéis de recurso, doação e o filme 20 px, os palcos (antes e depois, pares, código, FAQ) 24 px,
blocos de comando 12 px e código em linha 6 px. Linhas são fios de 1 px; o botão fantasma é um contorno de 1,5 px por dentro.
O único círculo cheio é o vermelho: a bola, o anel e o ponto.

## Components

### Buttons
Uma família só, em pílula, firme e sem enfeite.
- **Shape:** pílula (999 px), 50 px de altura, 16 px de peso 600; o pequeno tem 38 px.
- **Primary:** tinta do mar com texto em gelo na superfície; gelo com texto em tinta do mar no fundo. O botão de baixar
  leva a maçã em SVG antes do texto.
- **Hover / Focus:** muda só a cor de fundo em 0,18 s; ao apertar encolhe para 97%. Foco é um contorno de 2 px na cor do
  texto, afastado 3 px.
- **Ghost:** transparente com contorno de 1,5 px; no hover o contorno ganha a cor do texto.
- **Aurora:** só no canal Aurora do Download, em menta com texto verde-escuro.
- **Link:** botão em texto sublinhado (o "Ver o filme"), que engrossa o sublinhado no hover.

### Chips
- **Style:** pílula em gelo a 10% (fundo) ou pílula clara (superfície), texto 600 de 13,5 a 15 px.
- **Sobre o vídeo:** pílula de tinta do mar a 62% com desfoque e texto em gelo ("Como foi gravado", "Como o Foca exporta"),
  também a dica "Clique na água".
- **Selo:** "Já na Aurora" no cartão do roadmap.

### Cards / Containers
- **Corner Style:** 16 px (roadmap), 20 px (recurso, doação), 24 px (palcos da inicial).
- **Background:** o painel do tom (branco na superfície, água escura a 46% com desfoque no fundo).
- **Shadow Strategy:** contorno de 1 px por dentro; sem sombra em repouso.
- **Internal Padding:** 18 a 20 px no cartão do roadmap, 34 a 38 px no painel de recurso e doação.
- **Doação:** a peça inteira é o link; no hover sobe 2 px, escurece e a borda vira menta.

### Inputs / Fields
- **Seletor de idioma:** pílula transparente com seta desenhada em SVG; no hover ganha o fundo de chip. Abaixo de 1000 px
  vira o globo, e o `<select>` continua inteiro para o leitor de tela.
- **Seletor de canal:** duas pílulas dentro de uma trilha de chip; a escolhida tem o fundo do painel e a sombra leve.

### Navigation
- Topo fixo de 68 px com a foca e o nome à esquerda, as páginas em 15,5 px de peso 600 (cor suave, cor do texto no hover e
  na página atual), o idioma, o GitHub com as estrelas (contadas pelo servidor) e o botão pequeno de Download.
- No celular, o menu abre uma folha com a cor de fundo do tom, links de 18 px separados por fio.
- O rodapé é a noite polar: a foto da aurora com a foca na placa de gelo, a marca, a frase em Newsreader e quatro colunas
  centradas de links.

### O mar (signature)
Canvas WebGL fixo atrás de tudo, movido pela profundidade da seção no meio da tela. Acima de 0,24 a foto do gelo cobre o
canvas e ele para de desenhar; a foto da aurora entra entre 0,8 e 0,96. Sem WebGL ou com menos movimento pedido, a foto do
amanhecer (`frente`) fica no lugar do shader, sem animação. A resolução desce sozinha quando os quadros passam de 28 ms.

### O clique na água (signature)
Clicar na água do topo cria o anel vermelho do Foca (0,7 s) e aproxima a cena 1,6 vez naquele ponto: 0,6 s de subida pelo
smoothstep, 0,6 s parado e 0,6 s de volta. O título aproxima junto, a partir do mesmo ponto. Com menos movimento, só o anel,
sem escala.

### Antes e depois (signature)
Dois vídeos da mesma gravação real, mudos e em laço, recortados por uma linha que se arrasta (um `range` acessível por
teclado). O de baixo manda: se o de cima escorrega mais de 0,08 s, volta para o mesmo instante. A moldura só mostra os
vídeos quando os dois carregaram; antes disso, a foca no vidro. Com menos movimento, os vídeos não tocam sozinhos.

### O filme
Um `<dialog>` nativo de até 1100 px, cantos de 20 px, fundo preto, com o vídeo de um minuto e controles do navegador. O link
"Ver o filme" só aparece quando o arquivo existe; clicar fora fecha.

### Comandos
Terminal escuro com o `$` em glaciar e o comentário apagado; blocos de comando com a ponta que some (máscara de 14 px) e
sem barra de rolagem. No celular quebram a linha em vez de rolar.

## Do's and Don'ts

### Do:
- **Do** declarar a profundidade de toda página no `<body data-depth="surface|ice|night">` e deixar texto, linha, painel e
  botão virem do tom.
- **Do** usar o vermelho REC (#E5484D) só na bola, no anel do clique e no ponto do que está sendo gravado agora.
- **Do** mostrar o Foca com vídeo ou captura reais, gravados e exportados pelo próprio Foca.
- **Do** centrar título, apoio e conteúdo no mesmo eixo; grades ficam abaixo do título.
- **Do** pôr véu desfocado e sombra de texto larga atrás do texto claro sobre foto, para passar 4,5:1.
- **Do** esconder a barra de rolagem e fazer a ponta do que rola sumir suave em vez de cortar.
- **Do** servir fontes e imagens do próprio domínio e dar a toda animação um caminho com menos movimento.
- **Do** usar a foca do `icone.svg` como está, em todas as páginas.

### Don't:
- **Don't** animar, desenhar ou simular a interface do app (janelas falsas, editor de mentira, cursor encenado). O anel e
  o zoom da água são o efeito do Foca, não a interface dele.
- **Don't** pôr título de um lado e conteúdo do outro.
- **Don't** redesenhar, refazer em outro estilo ou gerar por modelo de imagem a foca com a bola; ela é um SVG só.
- **Don't** carregar script, fonte ou widget de terceiros (CDN, Google Fonts, botão de doação embutido) nem telemetria; as
  únicas idas a outro domínio são links e a consulta de versões à API do GitHub no Download.
- **Don't** inventar números (downloads, usuários), depoimentos ou logos de clientes.
- **Don't** escrever "sem versão paga" nem variações.
- **Don't** usar menta ou violeta fora da noite polar.
- **Don't** pôr rótulo acima de título, texto mono em caixa-alta ou contador 01/02/03.

## Origem das imagens e vídeos

Todo raster que o site usa, e de onde veio. O que o dono não informou fica só com o que o git e o PRODUCT.md mostram.

| Arquivo (`site/public/`) | Onde aparece | Origem |
|---|---|---|
| `img/frente-1400.webp`, `img/frente-2200.webp` | foto do amanhecer no lugar do shader (sem WebGL ou com menos movimento) | foto do Ártico já licenciada no site antes do redesenho (commit 45a0d93, 02/12/2026) |
| `img/ceu-900.webp`, `img/ceu-1600.webp` | topo das páginas internas da superfície | idem |
| `img/privacidade-800.webp`, `img/privacidade-1600.webp` | o gelo visto de baixo na inicial; topo das páginas sob o gelo | idem |
| `img/privacidade-2400.webp` | o gelo visto de baixo em tela grande | gerada da mesma foto, a partir de `build/site-imagens-opcoes/full/privacidade.png` (commit e0897d2) |
| `img/rodape-1600.webp`, `img/rodape-2560.webp` | a noite polar com a aurora: fim da inicial e rodapé | foto do Ártico já licenciada no site antes (45a0d93) |
| `img/abrir-aviso.webp`, `img/abrir-ajustes.webp` | passo a passo de "Abrir Mesmo Assim" no Download | capturas do macOS presentes desde 45a0d93; origem não registrada além do git |
| `og.jpg` | imagem de compartilhamento | presente desde 45a0d93; origem não registrada além do git |
| `video/antes.mp4`, `video/depois.mp4`, `video/depois.jpg` | antes e depois (o vídeo cru, o exportado e a capa) | gravados com o Foca (Aurora) em 03/12/2026 no TextEdit |
| `video/zoom.mp4` | o clipe do zoom em "Três edições" | idem |
| `video/filme.mp4`, `video/filme.jpg` | o filme de um minuto no `<dialog>` | montado em HyperFrames só com essa gravação |

Vetores do próprio projeto, sem raster: `icone.svg` (a foca), `icone-aurora.svg`, `aurora-ceu.svg`, `claude-code.svg` e
`codex.svg` (os logos originais dos agentes). Na pasta, sem uso em nenhuma página: `img/ceu-2400.webp`,
`img/frente-mascara.webp` e `img/editor-800/1200/2000.webp`.

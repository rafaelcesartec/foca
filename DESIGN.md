---
name: Foca (site)
description: O site foca.rafaelcesar.com em dois temas, o dia polar e a noite com a aurora, que seguem o sistema até a pessoa escolher.
colors:
  page: "#F8FBFF"
  text: "#102942"
  soft: "#314D66"
  faint: "#52687B"
  accent: "#11678B"
  chip: "#E7F0F8"
  panel: "#FFFFFF"
  glacier: "#6796B8"
  wash: "#E7F3FF"
  sky: "#C8DFF8"
  page-dark: "#071522"
  text-dark: "#F1F8FF"
  soft-dark: "#C4D7E9"
  faint-dark: "#A3BBD1"
  accent-dark: "#75EAC7"
  chip-dark: "#142B40"
  panel-dark: "#0E2133"
  glacier-dark: "#70B8C7"
  wash-dark: "#031020"
  sky-dark: "#010817"
  terminal: "#081B2E"
  rec: "#EB3E47"
typography:
  display:
    fontFamily: "Newsreader, Iowan Old Style, Georgia, serif"
    fontSize: "clamp(58px, 6.9vw, 110px)"
    fontWeight: 400
    lineHeight: 0.98
    letterSpacing: "-0.042em"
  headline:
    fontFamily: "Newsreader, Iowan Old Style, Georgia, serif"
    fontSize: "clamp(54px, 5.8vw, 86px)"
    fontWeight: 400
    lineHeight: 1.06
    letterSpacing: "-0.032em"
  section:
    fontFamily: "Newsreader, Iowan Old Style, Georgia, serif"
    fontSize: "clamp(40px, 4.3vw, 66px)"
    fontWeight: 400
    lineHeight: 1.06
    letterSpacing: "-0.032em"
  title:
    fontFamily: "Hanken Grotesk, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif"
    fontSize: "21px"
    fontWeight: 600
    lineHeight: 1.25
    letterSpacing: "-0.025em"
  lead:
    fontFamily: "Hanken Grotesk, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif"
    fontSize: "clamp(18px, 1.45vw, 21px)"
    fontWeight: 400
    lineHeight: 1.48
  body:
    fontFamily: "Hanken Grotesk, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif"
    fontSize: "17px"
    fontWeight: 400
    lineHeight: 1.53
  label:
    fontFamily: "Hanken Grotesk, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif"
    fontSize: "15.5px"
    fontWeight: 600
    lineHeight: 1.3
  mono:
    fontFamily: "JetBrains Mono, ui-monospace, Menlo, monospace"
    fontSize: "0.86em"
    fontWeight: 400
    lineHeight: 1.65
rounded:
  inline: "6px"
  code: "12px"
  terminal: "18px"
  sheet: "20px"
  card: "22px"
  box: "24px"
  pill: "100px"
spacing:
  gutter: "clamp(24px, 5.8vw, 110px)"
  gutter-phone: "21px"
  max: "1240px"
  section-max: "1120px"
  page-max: "1080px"
  reading: "720px"
  section-y: "clamp(74px, 8vw, 128px)"
  top: "80px"
  top-phone: "68px"
components:
  button-primary:
    backgroundColor: "{colors.text}"
    textColor: "{colors.page}"
    typography: "{typography.label}"
    rounded: "{rounded.pill}"
    padding: "0 23px"
    height: "52px"
  button-ghost:
    textColor: "{colors.text}"
    rounded: "{rounded.pill}"
    padding: "0 23px"
    height: "52px"
  theme-toggle:
    rounded: "50%"
    width: "40px"
    height: "40px"
  panel:
    backgroundColor: "{colors.panel}"
    rounded: "{rounded.card}"
  command:
    backgroundColor: "{colors.chip}"
    typography: "{typography.mono}"
    rounded: "{rounded.code}"
    padding: "11px 14px"
  nav:
    typography: "{typography.label}"
    height: "80px"
---

# Design System: Foca (site)

## Overview

**Creative North Star: "Dia polar, noite com aurora"**

O site tem dois temas com a mesma paisagem. De dia, céu azul claro, gelo e mar parado; de noite, o mesmo enquadramento com
a aurora verde e violeta no céu. Na inicial, a foca equilibra a bola vermelha sobre o gelo; nas páginas internas, o
iceberg sobre a água. O tema segue o sistema (`prefers-color-scheme`) até a pessoa trocar pelo botão do topo; a
escolha fica no `localStorage` (`foca.theme`) e vale em todas as abas.

O tema é a única variável do sistema: ele troca a paisagem, todas as cores (variáveis em `:root` e `[data-theme="dark"]`),
o ícone da foca no topo, no rodapé e na aba do navegador, e a cor do tema do navegador. No clique do botão a troca é uma onda
que nasce nele; quando o sistema troca sozinho, a paisagem cruza em 0,75 s e o fundo e o texto em 0,35 a 0,45 s.

A prova é sempre o Foca de verdade: a captura do editor logo abaixo do topo e o antes e depois, a mesma gravação real em
dois vídeos que andam juntos. O site nunca encena a interface do app.

**Key Characteristics:**
- Dois temas, a mesma paisagem: dia polar e noite com aurora, escolhidos pelo sistema ou pelo botão do tema.
- Paisagem só no topo da inicial, no fim dela e no topo de Roadmap e Doar; o resto é cor lisa.
- Vermelho só do gravar: o ponto que pulsa antes de "Gravador de tela para Mac" (e a bola, que mora na paisagem).
- Títulos em Newsreader 400 apertada, a segunda linha do topo em itálico; texto em Hanken Grotesk; mono em comando.
- Vídeo e captura reais do Foca; nada desenhado imitando o app.
- Sem script, fonte ou widget de terceiros, sem telemetria: fontes servidas do próprio domínio.

## Colors

Paleta fria do Ártico em dois temas. Cada papel tem uma variável e muda de valor com o tema; nenhuma peça escreve cor à
mão, salvo as exceções nomeadas abaixo.

### Primary
- **Tinta** (text, `#102942` / `#F1F8FF`): texto e fundo do botão principal. O botão inverte: tinta com texto na cor da
  página.
- **Página** (page, `#F8FBFF` / `#071522`): o fundo liso de tudo que não é paisagem.

### Secondary
- **Destaque** (accent): azul-petróleo `#11678B` de dia, menta da aurora `#75EAC7` de noite. Foco do teclado, links "mais",
  os comandos `foca`, o número da versão, o progresso e o ✓ do roadmap.
- **Glaciar** (glacier): marcadores das listas, o anel dos itens do roadmap e a borda da citação nos recursos.

### Tertiary
- **Vermelho REC** (rec, `#EB3E47`): só o ponto que pulsa antes da linha "Gravador de tela para Mac". A bola vermelha é a
  da paisagem e do ícone.

### Neutral
- **Suave** (soft) e **apagado** (faint): texto de apoio e notas.
- **Pílula** (chip): fundo de comando, de código em linha, das abas do roadmap e das seções tingidas da inicial (a 57%).
- **Painel** (panel, branco / `#0E2133`): cartões de doação, pares de pedido e comando, folha do menu e o painel do Terminal.
- **Vidro** (glass): a cor da página a 85% a 88%, com desfoque, no topo depois de rolar e nos botões fantasma.
- **Lavado** (wash) e **céu** (sky): o véu sobre a paisagem e o fundo atrás dela enquanto a imagem carrega.
- Linhas: tinta a 14% de dia, azul-gelo a 16% de noite.

### Exceções
- **Terminal** (`#081B2E`): o bloco do código aberto é escuro nos dois temas, com o `$` em menta e o comentário apagado.
- **Versões (aba Lançados):** a etiqueta "Novo" é verde e a "Corrigido" é violeta, os dois a 18% sobre a página.
- **Doar:** o quadrado de cada serviço leva a cor do serviço (azul no PayPal, coral no Ko-fi), em tom claro.
- **Pix (Doar):** cartão da largura toda, com borda verde-água; no quadradinho, como os outros, só o símbolo oficial do
  Pix (do arquivo do Banco Central, na cor da marca, #32bcad) e uma frase só ("Qualquer valor, sem taxa."). O código do Pix
  Copia e Cola não aparece na tela, como nos apps de banco: fica no `data-copia` do botão "Copiar código Pix". O QR code
  (`pix.svg`, sobre branco nos dois temas) fica à direita e só desce quando a frase quase encosta nele (cartão de até 428 px,
  por `@container`); aí o QR code e o botão ficam no centro, o QR em cima. Vem primeiro em português (`:lang(pt)`) e por
  último nos outros idiomas.
- **Liquid (Doar):** em português logo abaixo do Pix; nos outros idiomas depois dos cartões de link e antes do Pix (cripto não abre a página para quem doa com cartão). Mesmo molde (as classes de `.carteira` valem para os dois), borda
  verde-água clara e, no quadradinho, a marca oficial da Liquid (a onda no círculo, do liquid.net). Embaixo da frase "Só pela
  rede Liquid.", uma fileira com as moedas que o endereço recebe, cada uma com a marca dela: Bitcoin (Wikimedia Commons),
  USDt (o símbolo do Tether, sem a palavra) e DePix (o desenho do favicon do depix.info). O botão "Copiar endereço" leva o
  endereço no `data-copia`, e o QR code é `liquid.svg`.
- **Textos de doação:** os quatro serviços aceitam doar uma vez ou todo mês, e cada cartão diz isso.
- **Privacidade na inicial:** a foto do gelo visto de baixo com véu escuro e texto branco, nos dois temas.

### Named Rules
**The Red Is Recording Rule.** O vermelho marca só o que é gravar. Nunca botão, link, alerta, destaque de texto nem
decoração.

**The Theme Sets The Color Rule.** Toda cor vem de uma variável do tema. Cor escrita à mão é exceção e entra na lista acima.

## Typography

**Display Font:** Newsreader (com Iowan Old Style e Georgia)
**Body Font:** Hanken Grotesk (com a fonte do sistema)
**Mono Font:** JetBrains Mono

**Character:** uma serifa editorial de peso 400, apertada e com quebra equilibrada, sobre uma grotesca limpa que faz todo o
trabalho de interface. As três famílias são servidas do próprio site (`/fontes/`, licença OFL), latin e latin-ext; nada vem
do Google. O chinês usa a fonte do sistema, com entrelinha maior (1,18) e espaçamento menos apertado.

### Hierarchy
- **Display** (400, 58 a 110 px, 0,98, -0,042em): só o título do topo da inicial, em duas linhas, a segunda em itálico.
  Inglês, espanhol e francês descem a escala (50 a 98 px) porque a frase é mais longa.
- **Headline** (400, 54 a 86 px): o título das páginas internas.
- **Section** (400, 40 a 66 px, 1,06): títulos de seção da inicial e da página.
- **Title** (600, 21 px, Hanken): títulos de cartão, das três edições e do roadmap; nos recursos, 24 a 30 px.
- **Lead** (400, 18 a 21 px, 1,48, até 36em): a linha de apoio sob cada título.
- **Body** (400, 17 px, 1,53): texto corrido; na privacidade, 17,5 px com 1,6 e coluna de 720 px.
- **Label** (600, 15,5 px): navegação, botões (16,5 px), pílulas e cabeçalhos do rodapé.
- **Mono** (400, 0,86em): o terminal, os comandos de instalação, os comandos `foca` ao lado de cada pedido à IA, o número
  das três edições e o número da versão em Lançados.

### Named Rules
**The One Weight Serif Rule.** Newsreader só em 400. Ênfase vem do tamanho, do espaço e do itálico do topo, nunca de
negrito na serifa.

## Layout

Coluna central de até 1240 px com margem de 24 a 110 px (21 px abaixo de 720 px). As seções da inicial vão até 1120 px, com
74 a 128 px de respiro; as páginas internas, até 1080 px.

**O topo da inicial** ocupa quase a tela (650 a 1080 px). No computador o texto fica à esquerda, no lado vazio do céu, e a
foca à direita; um véu da cor da página sobe da esquerda até 60% para o texto ler bem. Abaixo de 900 px tudo centraliza:
o texto em cima, a paisagem embaixo, com a foca no canto direito. A pílula "Ver em ação" desce do topo para o antes e
depois. A captura do editor sobe por cima da borda do topo (até 70 px) e abre em tamanho cheio ao clicar.

**A inicial, em ordem:** topo com Baixar e Terminal; captura do editor; antes e depois (centrado); três edições (vídeo do
zoom e a lista, em fundo tingido); privacidade (foto do gelo por baixo, texto à esquerda); a IA (texto e logos de um lado,
pares de pedido e comando do outro, em fundo tingido); código aberto (terminal e fatos lado a lado, botões GitHub e
Roadmap); perguntas (título de um lado, perguntas do outro); fim (o iceberg, Baixar e o convite para doar). Abaixo de 860 px
toda grade vira uma coluna.

**Páginas internas:** Roadmap e Doar abrem com o iceberg do tema atrás do título, alinhado à esquerda, que se
dissolve na cor da página. Recursos, Privacidade e 404 não têm foto: um lavado da cor `wash` nos primeiros 600 px. Recursos
tem o índice das ferramentas preso à esquerda (210 px) e o conteúdo à direita; em Lançados, o número e a data da versão
ficam presos à esquerda (208 px). Abaixo de 900 px os dois viram uma coluna, e o índice vira pílulas.

**Roadmap:** a página do que vem e do que já saiu (as antigas Novidades moram aqui desde 13/12). Abas em pílula com a
contagem (Tudo, Em andamento, Planejado, Ideias, Lançados) filtram as listas sem recarregar. Em andamento, Planejado e
Ideias são itens com o marcador do estado, o título e a frase; Lançados é o changelog: uma versão por bloco, com o título,
o resumo e as etiquetas Novo, Melhorado e Corrigido, e o seletor "Ir para a versão". A contagem de Lançados conta as
versões publicadas (a de teste fica escondida até o `make promote`). `/changelog/` redireciona para a aba Lançados e leva
junto o `#v…` de um link de versão. Fecha com o convite para sugerir uma ideia no GitHub.

**Topo fixo** de 80 px (68 px abaixo de 1020 px), transparente parado e de vidro depois de rolar 24 px. O que some do topo
não depende de um ponto de quebra fixo: o `menu.js` mede se tudo cabe com 32 px de folga e esconde uma coisa por vez, só
quando falta espaço, nesta ordem: as páginas vão para o menu de folha, some a seta do idioma,
some o GitHub e some o globo. Assim cada idioma e cada página aguentam o quanto cabem (a inicial em inglês fica inteira
até uns 640 px; o roadmap em francês, até uns 1050 px).

### Named Rules
**The Title Over Content Rule.** O dono pediu, em 02/12, seções empilhadas e centradas, nunca o título de um lado e o
conteúdo do outro. As seções "A IA" e "Perguntas" da inicial ainda estão em duas colunas: ver Divergências.

## Elevation & Depth

Sombra macia e curta, da cor `--shadow` (tinta a 10% de dia, preto a 25% de noite). Vidro onde a peça fica sobre a
paisagem: o topo depois de rolar (desfoque de 24 px), os botões fantasma e a pílula "Ver em ação" (16 px), as etiquetas
sobre o vídeo (12 px).

### Shadow Vocabulary
- **Botão** (`0 4px 12px`, e `0 9px 24px` subindo 2 px no hover): o botão principal.
- **Palco** (`0 24px 64px` mais o fio de 1 px): o antes e depois e o vídeo do zoom.
- **Painel** (`0 20px 60px`): os pares da IA; o painel do Terminal usa `0 20px 70px`.
- **Folha** (`0 16px 40px`): o menu do celular.
- **Puxador** (`0 4px 14px rgba(2,14,26,.35)`): o botão redondo da linha do antes e depois.

### Named Rules
**The Veil Not Box Rule.** Texto sobre a paisagem ganha um véu em degradê da cor da página (ou escuro, na noite), nunca
uma caixa sólida atrás. A paisagem continua à vista.

## Shapes

Botões, abas, etiquetas e o seletor de idioma são pílulas. Cartões de doação e os pares da IA têm 22 px, o convite do
roadmap 24 px, o painel do Terminal e a folha do menu 20 a 21 px, o terminal 18 px, blocos de comando 12 px e código em
linha 6 px. O antes e depois tem cantos de 14 a 26 px, conforme a largura. O único círculo cheio vermelho é o ponto de
gravar.

## Components

### Buttons
- **Shape:** pílula, 52 px de altura, 16,5 px de peso 600.
- **Primary:** tinta com texto na cor da página. O botão de baixar leva a maçã em SVG antes do texto e baixa o `.dmg` com
  a versão no nome (`baixar.js` pergunta à API do GitHub; sem resposta, fica o `Foca.dmg` fixo).
- **Ghost:** vidro com fio de 1 px da tinta a 16%.
- **Hover / Active:** sobe 2 px e a sombra cresce; ao apertar encolhe para 97%.
- **Focus:** contorno de 3 px na cor de destaque, afastado 4 px, só pelo teclado (`:focus-visible`).

### Terminal (instalar)
O botão fantasma "Terminal" abre um painel com a nota de atualização automática, o requisito, a versão e a data (da API do
GitHub) e os comandos do Homebrew e do curl, cada um com o botão de copiar, que vira ✓ por 1,6 s. Fecha no Esc e no clique
fora; se o painel passa da tela, a página rola até ele.

### Theme toggle
Um botão redondo de 40 px com o ícone do tema atual: o sol de dia, a lua de noite. Sem escolha, o site segue o sistema;
o clique troca para o outro tema e deixa de seguir o sistema, e a escolha fica guardada. `aria-pressed` diz se a noite
está ligada. A troca é uma onda: o tema novo se espalha num círculo que nasce no botão e cobre a tela em
0,65 s (View Transitions, animada pela placa de vídeo). Sem suporte no navegador ou com menos movimento, troca na hora. O `tema.js` roda no `<head>`, antes da primeira pintura, para a página nunca piscar clara à noite.

### Navigation
- Topo com a foca (o ícone do dia ou da noite, que cruzam) e o nome, as páginas com um traço que cresce embaixo no hover e
  na página atual, o idioma, o GitHub com as estrelas (contadas pelo servidor, no middleware) e o tema. Baixar mora só na
  inicial: a foca do topo leva para lá.
- **Seletor de idioma:** pílula com o globo, a sigla e a seta, com o `<select>` invisível por cima, inteiro para o leitor de
  tela. O contorno aparece só para quem chega pelo teclado: o `seletor.js` marca o clique, porque o Chrome dá
  `:focus-visible` ao `<select>` até no mouse.
- **Celular:** o menu abre uma folha flutuante no canto, na cor do painel, com links de 17 px.
- **Sem JavaScript:** as páginas aparecem em linha no topo e somem o tema, o idioma e o menu.
- **Rodapé:** cor lisa da página, a marca com a frase à esquerda e quatro colunas de links (Produto, Legal, Feito por,
  Idioma); uma linha de base com os direitos e as marcas.

### Antes e depois (signature)
Dois vídeos da mesma gravação real, mudos e em laço, recortados por uma linha que se arrasta (um `range` acessível por
teclado). O de baixo manda: se o de cima escorrega mais de 0,08 s, volta para o mesmo instante. Os vídeos só carregam e
tocam quando aparecem na tela; até carregarem, a foca no centro. Um botão redondo pausa e retoma. Com menos movimento, não
tocam sozinhos. O vídeo do zoom, nas três edições, segue as mesmas regras.

### Três edições
Lista numerada de 01 a 03 (em mono, na cor de destaque) ao lado do vídeo do zoom, com o link para Recursos.

### Roadmap
Marcador por estado: anel de glaciar (planejado), anel tracejado (ideia), meio círculo na cor de destaque (em andamento) e
✓ cheio na cor de destaque (lançado).

### Movimento
A noite do topo tem um brilho de aurora que se move devagar (10 s, vai e volta). As seções aparecem ao entrar na tela e a
paisagem do topo se aproxima um pouco ao sair, pela linha do tempo da rolagem (só onde o navegador tem
`animation-timeline`). Com menos movimento, nenhuma animação nem transição roda.

## Do's and Don'ts

### Do:
- **Do** tirar toda cor das variáveis do tema e conferir a página nos dois temas.
- **Do** usar o vermelho só no ponto de gravar.
- **Do** mostrar o Foca com vídeo ou captura reais, gravados e exportados pelo próprio Foca.
- **Do** pôr um véu em degradê atrás do texto sobre a paisagem, para passar 4,5:1 nos dois temas.
- **Do** dar a toda animação um caminho com menos movimento, e ao vídeo um botão de pausa.
- **Do** servir fontes e imagens do próprio domínio.
- **Do** usar a foca do `icone.svg` (dia) e do `icone-noite.svg` (noite) como estão.
- **Do** subir o `?v=` do CSS e dos scripts nas páginas quando o arquivo muda.

### Don't:
- **Don't** animar, desenhar ou simular a interface do app (janelas falsas, editor de mentira, cursor encenado).
- **Don't** redesenhar, refazer em outro estilo ou gerar por modelo de imagem a foca do ícone; ela é um SVG.
- **Don't** carregar script, fonte ou widget de terceiros (CDN, Google Fonts, botão de doação embutido) nem telemetria; as
  únicas idas a outro domínio são links e a consulta de versões à API do GitHub no botão de baixar.
- **Don't** inventar números (downloads, usuários), depoimentos ou logos de clientes.
- **Don't** escrever "sem versão paga" nem variações.
- **Don't** pôr rótulo acima de título nem texto em caixa-alta.
- **Don't** deixar contorno de foco aparecer no clique do mouse; ele é para o teclado.

## Divergências

O que o site faz hoje contra uma regra do dono, à espera de decisão:

- **Título de um lado, conteúdo do outro:** as seções "A IA" e "Perguntas" da inicial estão em duas colunas, contra o pedido
  de 02/12 de empilhar e centralizar.
- **Mono fora de comando:** os números 01 a 03 das três edições e o número da versão em Lançados estão em mono; antes, o
  mono era só para o que se digita num terminal, e o contador 01/02/03 estava vetado.

## Origem das imagens e vídeos

Todo raster que o site usa, e de onde veio.

| Arquivo (`site/public/`) | Onde aparece | Origem |
|---|---|---|
| `img/dia.webp`, `img/noite-base.{jxl,webp}` | A foca e a bola no topo da inicial, no mesmo enquadramento nos dois temas. | Ilustrações originais do site (8165892). |
| `img/dia-agua.{jxl,webp}`, `img/noite.{jxl,webp}` | Os reflexos na água se estendem até a mesma altura nos dois temas. À noite, a aurora continua pelo céu. O centro fica mascarado para preservar a posição da foca. | Extensão da cena noturna (f037dc2) e versão diurna gerada a partir das duas paisagens do site. |
| `img/gelo-dia.webp`, `img/gelo-noite.webp` | o iceberg do fim da inicial e do topo de Roadmap e Doar | idem |
| `img/privacidade-800.{jxl,webp}`, `img/privacidade-1600.{jxl,webp}` | Foca sob o gelo na seção de privacidade, em retrato até 760 px e panorâmica acima disso. JPEG XL com alternativa WebP. | Imagens geradas com a ferramenta de imagens do ChatGPT a partir da foto do Ártico do site (45a0d93). |
| `img/editor-800/1200/2000/2784.webp` | a captura do editor na inicial (a de 2784 abre ao clicar) | captura real do Foca |
| `og.jpg` | imagem de compartilhamento (1200×630, chamada como `og.jpg?v=3`: o número sobe a cada troca, senão o X e as redes mostram a antiga) | a cena do dia (`img/dia.webp`) com a marca e o título, tirada de `design/og.html` (13/12/2026; o comando está no arquivo) |
| `video/antes.mp4`, `video/depois.mp4`, `video/depois.jpg` | antes e depois (o vídeo cru, o exportado e a capa) | gravados com o Foca Dev em 03/12/2026 no TextEdit |
| `video/zoom.mp4` | o clipe do zoom em "Três edições" | idem |

Vetores do próprio projeto, sem raster: `icone.svg` e `icone-noite.svg` (a foca de dia e de noite), `claude-code.svg` e
`codex.svg` (os logos originais dos agentes) e `recursos.svg` (os ícones das ferramentas).

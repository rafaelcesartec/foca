# Estudo do Snapzy

[Snapzy](https://github.com/duongductrong/Snapzy): app de captura para macOS em Swift que se propõe a copiar o
CleanShot X. Lido no commit `193d942` (25/11/2026), em 26/11/2026, como inspiração para as ferramentas de
`docs/multiferramenta.md`. Nada foi copiado.

## Licença

**BSD 3-Clause.** Dá para se inspirar e também reaproveitar trechos, e ela é compatível com a MIT do Foca (mantendo o aviso de copyright do trecho).
Quem copiar um trecho tem de:

1. manter o aviso de copyright, as três condições e o aviso de garantia no arquivo copiado;
2. repetir esse texto no app distribuído (uma tela ou arquivo "Licenças de terceiros");
3. não usar o nome do autor para promover o Foca.

Não levar nenhum asset: os papéis de parede de `Snapzy/Resources/Wallpapers/` não dizem de onde vêm, e os nomes
sugerem arte da Apple.

## Como ele é feito

- Projeto Xcode, alvo macOS 13, Swift 5, `ObservableObject`, cerca de 105 singletons. Dependências: Sparkle
  (atualização), WebP, GRDB (histórico) e swift-argument-parser (comando `snapzy`). Nenhuma faz falta ao Foca.
- Pastas `App/`, `Features/<Ferramenta>/` (interface), `Services/` (motor sem interface) e `Shared/`. Todas as
  ferramentas passam por um view model de captura com 3.202 linhas; a seleção na tela tem 5.057.

## O que vale levar, por item do plano

### Seleção na tela (ordem 1)

- Um `NSPanel` não ativante por tela, nível `.screenSaver`, `[.canJoinAllSpaces, .fullScreenAuxiliary,
  .stationary]`, fundo com alfa 0,005 para receber clique sem roubar o foco das janelas de baixo.
- Janela sob o mouse: a lista da frente para trás tirada uma vez no começo (`CGWindowListCopyWindowInfo` +
  `SCShareableContent`), filtrando camada 0, mais de 32 pt, alfa > 0, sem o próprio app, Dock, Central de Controle
  e de Notificações. A primeira que contém o ponto ganha.
- Clique sem arrastar 4 pt escolhe a tela; arrasto escolhe área. Seleção em coordenadas globais, que pode
  atravessar monitores; sendo de uma tela só, vale a de maior interseção.
- `Return` refaz a última área, `A` alterna área e janela, Espaço segurado move a seleção, `Esc` cancela.
- Guardar o popover aberto da barra de menus antes de mostrar a seleção: o atalho o fecha.
- Lupa: amplia sem suavizar a partir de um quadro congelado, grade a partir de 6×.
- **Evitar:** o pool de painéis pré-criados, que exige watchdog e reconstrução a cada troca de Space. Criar os
  painéis a cada sessão.

### Imagem sem a sobreposição (ordens 1 e 3)

- Ele usa `CGDisplayCreateImage`/`CGWindowListCreateImage` no caminho rápido, que estão obsoletos (conferir no SDK
  do macOS 15). No Foca: `SCScreenshotManager` com um filtro que exclui as janelas do Foca.
- Ao vivo, tirar o quadro no instante em que o mouse é solto, antes de qualquer `await`: pega hover, dica e menu
  como estavam.
- Janela: `SCContentFilter(desktopIndependentWindow:)`, `captureResolution = .best`, a escala da tela de destino e
  `scalesToFit = false`. Sem isso o ScreenCaptureKit encolhia a janela para cerca de 91% e borrava (issue #569).
- `CGPreflightScreenCaptureAccess()` antes da checagem lenta de permissão, que travava a interface (issue #509).

### Copiar texto (ordem 2)

- Redesenhar a imagem num bitmap sRGB antes do Vision: a do `SCScreenshotManager` vem em IOSurface e dá
  `CRImageReaderError`.
- `VNRecognizeTextRequest` com `.accurate`, correção de idioma e detecção automática de idioma, numa passada só.
  **Evitar** as passadas extras e as palavras da casa dele: demoram e enviesam.
- A formatação do texto como função pura com teste: juntar trechos da mesma linha, separar parágrafos por espaço
  vertical maior que ~0,75 da altura da linha, manter itens de lista em linhas próprias, refluir prosa e descartar a
  letra cortada na borda da seleção. Pode dispensar o ajuste "manter quebras de linha".
- QR no mesmo pedido (`VNDetectBarcodesRequest`, só `.qr`), junto ao texto e sem repetir o que o texto já tem.
  Nunca abrir o link.
- Indicador girando no ícone da barra de menus enquanto lê. **Evitar** o aviso por notificação do sistema, que pede
  mais uma permissão: no Foca, o balão da casa.

### Tudo em um (ordem 4)

Ele não tem. Servem a seleção acima e o `Return` para refazer a última.

### Ajustes e atalhos (ordem 5)

- O gravador de atalho suspende os atalhos globais enquanto grava (senão a combinação já registrada dispara a ação),
  `Esc` cancela, `Delete` limpa e exige um modificador.
- Atalho repetido é recusado, com a oferta de trocar com o dono atual. Conflito com o sistema só avisa: lê
  `com.apple.symbolichotkeys` sem alterar.
- O menu da barra de menus mostra o atalho configurado de cada item como `keyEquivalent`.
- **Evitar:** uma variável por atalho (2.127 linhas no gerenciador); no Foca, um dicionário por ferramenta no
  `HotKey.swift`. E atalhos padrão em cima dos do Mac (⇧⌘3/4/5); o prefixo ⌥⇧⌘ do Foca evita o conflito.
- **Evitar** 13 abas e busca nos Ajustes.

### Fundo na captura (ordem 6)

- Um modelo com fundo, margem, sombra, cantos, proporção e alinhamento, aplicado em toda captura nova sem destruir
  o original.
- Capturar a janela sem a sombra do sistema e desenhar a sombra do Foca: evita a janela encolhida.
- Ler os papéis de parede do Mac na hora (o Foca já faz no editor), sem embutir no app.

### Miniatura depois da captura (ainda sem decisão)

Se entrar: painel não ativante, até 5 cartões na tela da captura, somem em 10 s com pausa no hover, arrastar solta
o arquivo, ⌘C/⌘S com o mouse em cima. Fora: pin, gestos, recolher na borda.

### Fora do plano

Ele tem um comando `snapzy` com captura sem interface e uma skill para agentes, como o `foca`. Ideia: o `foca`
ganhar capturar e ler texto, mantendo a paridade entre a IA e a interface.

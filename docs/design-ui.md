# Design de UI do Foca

Guia enxuto da revisão visual do Foca para macOS 15+ e macOS 26 (Liquid Glass), seguindo o Human Interface Guidelines da Apple e as regras Ponytail do `AGENTS.md`.

## 1. Princípios

1. **Hierarquia por camadas, nunca cinza chapado.** O fundo da janela usa material translúcido do sistema (`containerBackground` no macOS, deixando o papel de parede tingir sutilmente a moldura); os painéis principais flutuam sobre ele com superfície elevada, cantos contínuos (squircle) e borda fina de luz (`1 pt` sutil); controles flutuantes e a barra da janela usam **Liquid Glass** no macOS 26 (e materiais translúcidos no macOS 15).
2. **O conteúdo manda; os controles recuam.** O quadro do vídeo e as miniaturas da linha do tempo são as peças mais vivas da janela. Ícones e rótulos secundários ficam neutros até o hover ou a seleção. Há **uma única ação principal** destacada por tela (`Gravar`, `Exportar`, `Continuar`).
3. **Menos controles à vista, edição no lugar certo.** O inspetor da direita cuida só do que vale para o vídeo inteiro (*Silêncios, Legendas, Fundo, Moldura (Proporção numa gravação de Tela), Cursor, Câmera*), em acordeão de grupo único com resumo de uma linha nos fechados. O que pertence a um item ou faixa é ajustado direto no bloco ou no ícone da faixa; a transição de cada emenda, no botão da própria emenda entre dois trechos.
4. **Geometria concêntrica.** Quando um elemento arredondado mora dentro de outro, os raios conversam ($R_{\text{externo}} = R_{\text{interno}} + \text{margem}$), sempre com curva contínua (`.continuous`).
5. **Movimento suave e acessível.** Micro-interações rápidas usam `.snappy(duration: 0.18)` (seleção, hover, acordeão) e mudanças de layout usam `.smooth(duration: 0.24)`, desligadas quando `accessibilityReduceMotion` está ativo. Materiais e cores semânticas preservam contraste no modo claro, no escuro e com *Reduzir transparência*.

## 2. Tokens visuais (`Sources/Foca/UI/Glass.swift`)

### Raios contínuos (`RoundedRectangle(..., style: .continuous)`)

| Token | Valor | Onde entra |
|---|---|---|
| `Design.Radius.panel` | `16 pt` | Painéis do editor (`EditorPanel`), cartões da biblioteca (`10 + 6`), painel da barra de menus |
| `Design.Radius.card` | `12 pt` | Seções abertas do inspetor, avisos flutuantes sobre o vídeo, cartões de resumo |
| `Design.Radius.tile` | `10 pt` | Botões de modo (`Tela/Janela`), cartões de cursor, miniaturas da biblioteca |
| `Design.Radius.track` | `8 pt` | Faixas altas da linha do tempo (vídeo, áudio da gravação, vídeo de apoio, área de adicionar) |
| `Design.Radius.clip` | `7 pt` | Faixas compactas (`28 pt`: zoom, legendas, áudio), amostras de fundo, linhas de estilo |
| `Design.Radius.small` | `6 pt` | Miniaturas do seletor de fonte, linhas de menu, balões de dica (`Capsule()` em pílulas) |

### Espaçamento

| Token | Valor | Uso |
|---|---|---|
| `Design.Space.xs` | `4 pt` | Entre ícone e legenda curta, pílulas internas |
| `Design.Space.sm` | `6 pt` | Entre faixas da linha do tempo, grupos de botões da barra |
| `Design.Space.md` | `10 pt` | Vão entre os três painéis do editor, grade interna do inspetor |
| `Design.Space.lg` | `14 pt` | Margem interna de popovers, cabeçalhos e rodapés compactos |
| `Design.Space.xl` | `20 pt` | Margem da página Início, prévia do vídeo e sheets |

### Tipografia e números

- **SF Pro** nos estilos semânticos do sistema (`.title3`, `.headline`, `.subheadline`, `.callout`, `.caption`, `.caption2`).
- **`.monospacedDigit()`** em todo tempo, duração, régua, porcentagem e multiplicador (`2,0×`), evitando que os números dancem durante o arrasto ou a reprodução.
- **SF Rounded Bold** na contagem regressiva sobre a tela.

### Superfícies e paleta da linha do tempo

- **Janela e painéis:** fundo translúcido na janela (`windowCanvas`) + superfície elevada (`Design.Surface.panel` e `Design.Surface.card`) com contorno fino adaptativo (`Design.Surface.rim`: luz sutil no escuro, separador suave no claro).
- **Linha do tempo dessaturada (elegante nos modos claro e escuro):**
  - **Vídeo / Apoio:** miniaturas nítidas sob véu leve, contorno discreto e pílula escura translúcida para duração/nome; selecionado ganha anel branco nítido.
  - **Câmera:** índigo-ardósia suave (`Design.TrackColor.camera`).
  - **Som da tela:** âmbar quente suave (`Design.TrackColor.systemAudio`).
  - **Microfone / Voz:** verde-água sereno (`Design.TrackColor.microphone`).
  - **Zoom:** violeta-índigo suave (`Design.TrackColor.zoom`), sem roxo neon; alças visíveis só no hover ou na seleção (mantendo a área de pega nas pontas) para não poluir blocos curtos.
  - **Legendas:** azul-ardósia (`Design.TrackColor.caption`).
  - **Áudio importado:** verde-sálvia (`Design.TrackColor.audio`).
  - **Agulha (`Playhead`):** haste fina (`1,5 pt`) em vermelho-coral (`Design.TrackColor.playhead`) com cabeça arredondada esculpida e leve halo para leitura limpa sobre qualquer miniatura.

## 3. Onde usar Liquid Glass — e onde não usar

| Usar Liquid Glass (`.glassEffect`, `.glassProminent`) | Não usar Liquid Glass |
|---|---|
| Barra de ferramentas da janela (`ToolbarSpacer` separando grupos; `Exportar` e `Gravar` com `.glassProminent`) | Quadro do vídeo, miniaturas e blocos da linha do tempo (são conteúdo) |
| Avisos e controles flutuantes sobre a prévia (`FocusPicker`, tempo do `EdgeFramePreview`, banners `problems` em `GlassEffectContainer`) | Botões e controles dentro de formulários, cartões ou popovers (**nunca vidro sobre vidro**; usam `.bordered` / `.borderedProminent`) |
| Etiqueta flutuante `"Adicionar aqui"` sobre a linha do tempo | Cartões da grade de projetos (usam superfície elevada sutil) |
| Botão primário único de sheets (`Continuar`, `Exportar…`) | Contagem regressiva em janela `.screenSaver` sem borda (usa círculo escuro translúcido com anel fino, visível sobre qualquer fundo) |

Regras técnicas aplicadas no código:
- `.glassEffect` entra **depois** de `padding`/`frame` e **antes** de gestos.
- Elementos flutuantes vizinhos compartilham `GlassEffectContainer` no macOS 26+.
- Toda API do macOS 26 (`glassEffect`, `GlassEffectContainer`, `.buttonStyle(.glass)`, `ToolbarSpacer`, `scrollEdgeEffectStyle`) tem alternativa imediata para macOS 15 (`if #available(macOS 26, *)`).

## 4. Antes → Depois por tela

| Tela | Antes | Depois |
|---|---|---|
| **Painel da barra de menus & Seletor de fonte** | Raio 12, divisórias duras de ponta a ponta, `ModeTile` quadrados (raio 8) com borda azul grossa, seletor de fonte com botão "Voltar" grande e miniaturas apertadas. | Raio contínuo 16, blocos de modo suaves (raio 10) com transição `.snappy`, entradas agrupadas num cartão limpo sem divisórias pesadas, prévias de tela/janela com moldura concêntrica e cabeçalho leve. |
| **Página de projetos & Popover** | Miniaturas soltas sobre fundo cinza chapado sem cartão, espaçamento apertado (12 pt), sem pílula de duração na imagem. | Janela com fundo translúcido, cartões concêntricos (`16 pt` externo / `10 pt` miniatura) com superfície sutil, sombra leve no hover, duração em pílula no canto da miniatura e ícones de mídia discretos. |
| **Editor (layout, barra e prévia)** | Fundo cinza opaco (`0.88`/`0.07`), cartões quadrados (`10 pt`), botões da toolbar todos colados sem grupos, barra de reprodução plana com `Divider` duro e play simples. | Fundo translúcido da janela + três cartões suaves (`16 pt`) com borda luminosa fina e vão de `10 pt`; toolbar com `ToolbarSpacer` agrupando ações; barra de transporte com relógio em pílula, botão Play circular destacado, estados ativos em pílula e hover suave. |
| **Linha do tempo** | Cantos de `5 pt`, roxo/verde/azul muito saturados, alças brancas sempre acesas espremendo o texto de todos os zooms, régua pesada (`0.8`), agulha com triângulo SF Symbol cru. | Cantos contínuos (`7–8 pt`), paleta dessaturada harmoniosa, alças visíveis só na seleção/hover, ondas de áudio em cápsulas suaves, régua leve e monoespaçada, cabeçalhos de faixa com pílula no hover e agulha esculpida. |
| **Inspetor** | `Form` `.grouped` estreitando a área útil e pondo divisórias horizontais entre cada controle; switches/seletores desalinhados. | Acordeão limpo em cartões suaves (`12 pt`) sem divisórias supérfluas, animação `.snappy` respeitando Reduzir Movimento, seletores ocupando a largura certa, amostras de fundo e cursor com anel concêntrico. |
| **Estilos & Exportação** | `Exportar…` sem destaque primário na sheet; linhas de estilo simples. | Dois botões em destaque na barra: Estilos em pílula azul-clara e Exportar azul cheio, que abre um balão (não mais sheet) com cartões de escolha no jeito da Cena (formato MP4/GIF, no GIF, o trecho vem de uma janela na linha do tempo (escurece o resto, repete o trecho e tem barra própria com duração, peso estimado, Ajustes, Cancelar e Exportar GIF), resolução, fps, codificação), resumo com dígitos tabulares e botão largo; linhas de estilo com hover suave e selo "Em uso" refinado. |
| **Ajustes & Permissões** | Janelas com fundo chapado e espaçamentos padrão crus. | Fundo de janela translúcido, cabeçalho de permissões mais arejado, ícones com gradiente suave e botão `Continuar` primário alinhado. |
| **Contagem & Seleção de área** | Círculo preto chapado; etiqueta de área retangular simples. | Círculo escuro translúcido com anel interno sutil e sombra macia (sempre legível); etiqueta de área em cápsula escura refinada com contorno sutil. |

## 5. Fontes de referência

### Documentação oficial da Apple e WWDC
- [Human Interface Guidelines — Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
- [Human Interface Guidelines — Designing for macOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos)
- [Human Interface Guidelines — Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars)
- [Human Interface Guidelines — Layout](https://developer.apple.com/design/human-interface-guidelines/layout)
- [Human Interface Guidelines — Color](https://developer.apple.com/design/human-interface-guidelines/color)
- [Human Interface Guidelines — Typography](https://developer.apple.com/design/human-interface-guidelines/typography)
- [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass)
- [Applying Liquid Glass to custom views](https://developer.apple.com/documentation/SwiftUI/Applying-Liquid-Glass-to-custom-views)
- [Landmarks: Building an app with Liquid Glass](https://developer.apple.com/documentation/SwiftUI/Landmarks-Building-an-app-with-Liquid-Glass)
- [SwiftUI `View.glassEffect(_:in:isEnabled:)`](https://developer.apple.com/documentation/SwiftUI/View/glassEffect(_:in:isEnabled:))
- [SwiftUI `GlassEffectContainer`](https://developer.apple.com/documentation/SwiftUI/GlassEffectContainer)
- [SwiftUI `ToolbarSpacer`](https://developer.apple.com/documentation/SwiftUI/ToolbarSpacer)
- [AppKit `NSGlassEffectView` & `NSGlassEffectContainerView`](https://developer.apple.com/documentation/AppKit/NSGlassEffectView)
- WWDC25: *Meet Liquid Glass* e *Build a SwiftUI app with the new design*

### Guias e skills de agentes (apenas referência, zero dependências)
- [`Dimillian/Skills` — `swiftui-liquid-glass` & `swiftui-ui-patterns`](https://github.com/Dimillian/Skills) (regras de ordem de modificadores `.glassEffect`, uso de `GlassEffectContainer`, `.interactive()` só em alvos clicáveis e fallback `#available(macOS 26, *)`)
- Guias embutidos do Xcode 26 (`AdditionalDocumentation/SwiftUI-Implementing-Liquid-Glass-Design.md`, `AppKit-Implementing-Liquid-Glass-Design.md`, `SwiftUI-New-Toolbar-Features.md`)

# Design do site (foca.rafaelcesar.com)

Plano feito com a skill `frontend-design` em 28/11/2026, para o redesenho completo do site. O site é em inglês; este
documento é em português.

## O assunto

- **O produto:** o Foca, gravador de tela do Mac que sai editado (zoom onde você clicou, cursor suave, teclas na tela,
  legendas, cortes nas pausas, vertical) e que o Claude Code e o Codex editam pelo comando `foca`.
- **O público:** devs, fundadores e criadores que ganham em dólar e euro e gravam demos, tutoriais e vídeos de produto.
- **A função da página:** fazer a pessoa instalar de graça no mês do lançamento (baixar o DMG) e criar a conta.
- **A coisa mais característica do assunto:** o instante em que um clique vira zoom. É a estrela, e a única coisa da
  página que se mexe sozinha.
- **O nome:** foca é o animal (o ícone é uma foca) e, em português, "foco". O mundo visual vem daí: água fria e calma,
  gelo, céu de amanhecer no Ártico.

## Tokens

Cores:

| Nome | Hex | Uso |
|---|---|---|
| Gelo | `#F5F8FA` | Fundo da página |
| Tinta do mar | `#0E2A3B` | Texto, botão principal, faixas escuras (no lugar do preto) |
| Glaciar | `#9CC3D8` | Superfícies frias, linhas, trilhas da linha do tempo |
| Cinza de foca | `#5E656C` | Texto secundário |
| Vermelho REC | `#E5484D` | Só o que é "gravar": a bolinha do REC, o anel do clique, o botão de compra |
| Branco | `#FFFFFF` | Janela do app, campos |

Tipos:

- **Newsreader** (serifada editorial, tamanhos ópticos): títulos. Tamanho grande, peso normal, espaçamento levemente
  apertado. Sem itálico de destaque, sem palavra colorida no título.
- **Hanken Grotesk:** texto, menu, botões, legendas da linha do tempo.
- **JetBrains Mono:** só para comandos de verdade (`foca cut-silences last`), nunca para rótulos.
- Escala modular 1.25 a partir de 17 px no texto; linhas de até ~70 caracteres; texto serifado com entrelinha 1.5,
  grotesca 1.45.

## Layout

Topo centralizado; o resto alinhado à esquerda numa grade de 12 colunas (máx. 1180 px), com bastante respiro.

```
[foca] Foca            How it works   Features   With your AI   Pricing        (Install free)
┌──────────────── foto de topo: céu de amanhecer, água calma, foca à esquerda ────────────────┐
│                     Record once. It comes out edited.                                     │
│        Foca records your Mac and edits as you go: zoom where you click, a smooth cursor,   │
│                     captions and cuts on the pauses.                                       │
│             [ Download for Mac ]     (See pricing)                                         │
│                ┌───────────── janela do Foca: o zoom acontecendo ─────────────┐            │
└────────────────┴──────────────────────────────────────────────────────────────┴────────────┘
  Edited by your AI:  [Claude Code]  [Codex]

  1 Record              2 Stop                 3 It's edited          ← sequência de verdade

  Uma gravação, todas as edições:          ← linha do tempo do editor, cada trilha é um recurso
  Zoom      ▭▭▭      ▭▭        ▭▭▭▭
  Cursor    ───────────────────────────
  Keys          ⌘K   ⇧⌘P
  Captions  "Now just click right here"
  Cuts         ✂        ✂

  Ask your agent:   "Cut the silences."  →  foca cut-silences last        (pares, sem cartões)

  [foto embaixo do gelo]  Your screen never leaves your Mac.

  $5 lifetime for the first 500 · or $2/month · first month free   [Install free]
  FAQ · rodapé
```

## Princípios

1. **A ousadia fica num lugar só:** o topo, com a foto e o zoom ao vivo. O resto é quieto: muito branco gelo, títulos
   serifados, nada de decoração que não diga algo.
2. **O vocabulário visual é o do próprio app:** a linha do tempo com trilhas, o anel vermelho do clique, a bolinha do
   REC, o cursor. Os recursos são mostrados como trilhas de uma gravação, não como uma grade de cartões iguais.
3. **Vermelho só para gravar e comprar.** Se tudo é vermelho, nada é.
4. **Texto do ponto de vista de quem usa:** verbos simples, frases curtas, sem rótulo acima de título, sem seta nos
   botões, sem pontos no meio de frases soltas, sem caixa-alta em rótulos.

## Revisão contra o genérico

O que o plano tinha de padrão e foi trocado:

- **Grade de recursos em cartões iguais** (o "kit SaaS") → virou a linha do tempo do editor, que é do assunto.
- **Rótulo pequeno acima de cada título** ("The problem", "How it works") → sai: o título diz sozinho.
- **Preto quase-preto** → a tinta do mar `#0E2A3B`, que vem da água da foto.
- **Fundo creme com destaque terracota** → evitado: fundo gelo frio e o vermelho do REC, que é a cor do produto.
- **Animação de entrada em cada seção** → sai: só o zoom do topo se mexe, e respeita "reduzir movimento".
- **Botão com seta "→"** → sai: o botão diz o que faz ("Install free", "See pricing").

O que fica de propósito, mesmo parecendo referência: a serifada editorial nos títulos, porque todas as referências
do dono usam e é o pedido dele; os números 1-2-3, porque gravar, parar e editado é uma sequência de verdade.

## Imagens (só com o ok do dono)

1. **Topo:** foca surgindo em água calma ao amanhecer, céu vazio em cima para o título. 16:9.
2. **Privacidade:** embaixo do gelo, luz azul filtrada, uma foca ao longe. 3:2.

Enquanto não existem, os lugares delas usam a cor sólida do tom da foto (céu `#DCE8EF`, água `#0E2A3B`), sem degradê
decorativo.

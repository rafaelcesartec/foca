# Design do site (foca.rafaelcesar.com)

O porquê do site: o assunto, a página e as decisões. Os valores (cores, tipos, medidas, componentes) estão no
[`DESIGN.md`](../DESIGN.md) da raiz, e a marca em [`docs/marca.html`](marca.html). O site existe em cinco idiomas (inglês
na raiz, os outros em `/pt-br/`, `/es/`, `/fr/`, `/zh/`); este documento é em português.

## O assunto

- **O produto:** o Foca, gravador de tela do Mac que devolve o vídeo editado (zoom onde você clicou, cursor suave, câmera
  que sai da frente, legendas, cortes nos silêncios, vertical), e que o Claude Code e o Codex editam pelo comando `foca`.
  Gratuito e de código aberto (MIT).
- **O público:** quem grava demo, tutorial e vídeo de produto no Mac: devs, fundadores e criadores.
- **A função da página:** fazer a pessoa baixar o Foca. As outras páginas mostram o que ele faz (Recursos), o que vem
  depois e o que já mudou, versão por versão (Roadmap), e como apoiar (Doar).
- **O nome:** foca é o animal (o ícone é uma foca com a bola vermelha de gravar) e, em português, "foco". O mundo visual
  vem daí: o Ártico, gelo, mar parado e a aurora.

## A direção: dia polar e noite com aurora

O site tem dois temas com a mesma paisagem: de dia, céu claro e gelo; de noite, a aurora. O tema segue o sistema e um
botão só, no topo, troca para o outro e guarda a escolha. É um site de produto, não um aplicativo: quem chega vê o tema
do próprio Mac ou celular, e quem quiser troca.

- **Inicial:** a foca equilibrando a bola sobre o gelo, o título "Grave a tela. *Pule a edição.*" e os dois caminhos para
  instalar (o botão de baixar e o painel do Terminal, com Homebrew e curl).
- **Páginas internas:** o iceberg do tema atrás do título em Roadmap e Doar; Recursos e Privacidade em cor
  lisa, porque são de leitura.
- **A imagem de compartilhamento** usa a cena do dia (`design/og.html`).

## A página inicial

```
[foca] Foca                     Recursos  Roadmap  Doar               PT  GitHub ★  ☀/☾
┌──────────── paisagem do tema: a foca com a bola sobre o gelo, à direita ─────────────┐
│ ● Gravador de tela para Mac                                                          │
│ Grave a tela.                                                                        │
│ Pule a edição.                                                                       │
│ O Foca dá zoom onde você clica, suaviza o cursor e tira a câmera da frente.          │
│ [ Baixar para Mac]  [>_ Terminal ⌄]                                                  │
│ Grátis e de código aberto · macOS 15+                    (Ver em ação ↓)            │
└──────────────┬─────────────── captura real do editor ───────────────┬───────────────┘
               └───────────────────────────────────────────────────────┘
  Uma gravação, dois resultados.      ← antes e depois: a mesma gravação, linha que se arrasta
  Três edições a menos.               ← vídeo do zoom + 01 zoom, 02 legendas e silêncios, 03 câmera
  O que você grava fica no seu Mac.   ← foto do gelo por baixo
  Diga o que quer cortar. A sua IA... ← pedidos e os comandos foca de verdade
  Código aberto desde o início.       ← terminal com git clone e make run
  Perguntas frequentes.               ← acordeão
  O próximo vídeo já pode sair editado. [Baixar]   ← o iceberg; convite para doar
  rodapé: marca e quatro colunas de links
```

## Princípios

1. **A prova é o Foca de verdade.** Captura e vídeos gravados e exportados pelo próprio Foca. Nada desenhado ou animado
   imitando a interface: ou entra o app real, ou nada.
2. **A paisagem fica no topo e no fim.** O meio é cor lisa, para o vídeo e o texto falarem.
3. **Vermelho só para gravar.** O ponto que pulsa no topo e a bola da foca.
4. **Seção empilhada e centrada.** Título e apoio em cima, conteúdo embaixo, no mesmo eixo (pedido do dono em 02/12).
5. **Texto do ponto de vista de quem usa:** verbos simples, frases curtas, sem rótulo acima de título, sem caixa-alta, sem
   números inventados nem depoimentos, nunca "sem versão paga".
6. **Leve e sem terceiros:** fontes e imagens do próprio domínio, sem CDN, sem telemetria; as estrelas do GitHub vêm do
   servidor, e a versão do botão de baixar, da API do GitHub.
7. **Acessível:** todo vídeo tem pausa e para com "reduzir movimento"; o foco aparece para quem usa o teclado; sem
   JavaScript o site continua de pé.

## Histórico

- **28/11/2026, o primeiro plano:** fundo gelo, título serifado, a linha do tempo do editor como vitrine dos recursos e
  uma faixa de preço (US$ 5 vitalício para os primeiros 500 ou US$ 2 por mês). A demonstração do zoom em HTML saiu no
  mesmo dia: o dono vetou qualquer imitação do app.
- **02/12/2026:** o Foca passa a ser gratuito e de código aberto; sai o preço. As seções em duas colunas (título de um
  lado, conteúdo do outro) são vetadas.
- **03/12/2026, "Mergulho polar":** rolar era mergulhar num mar só, do amanhecer (um shader de água em WebGL) ao gelo
  visto de baixo e à noite com a aurora no rodapé. Sai o filme de apresentação; a prova passa a ser só o antes e depois.
- **13/12/2026, dia polar e noite com aurora:** a profundidade dá lugar ao tema do sistema; o shader e as fotos do
  mergulho saem, a página de Download vira o painel do Terminal na inicial, e o tema passa a ser um botão só. As Novidades viram a aba
  Lançados do Roadmap: as duas páginas contavam o que saiu, uma vaga e a outra versão por versão.

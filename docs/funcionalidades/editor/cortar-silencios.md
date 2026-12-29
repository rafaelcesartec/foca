---
id: cortar-silencios
title: Corte os silêncios
summary: Um clique tira as pausas da fala, mas nunca os momentos em que você está mostrando algo na tela.
group: Cortes e formato
status: disponível
since: 0.1.0
order: 10
---

## A dor

Eu penso antes de falar, e o vídeo fica cheio de pausas. Cortar uma por uma na linha do tempo leva mais tempo que a gravação. Ferramentas que cortam tudo sozinhas também tiram os momentos em que eu estava clicando em silêncio.

## O que faz

O Foca acha os silêncios longos e corta todos de uma vez. Por padrão, uma pausa em que você clica, digita, mexe o mouse, ou em que a tela muda ou toca som, fica no vídeo, porque ali você está mostrando algo.

## Como funciona

- Em **Cortar a partir de**, escolha de 0,4 a 3 segundos (padrão 0,8). Silêncios mais curtos ficam.
- **Manter silêncios com movimento na tela** vem ligado: um silêncio com clique, digitação, mouse, som da tela ou a tela mudando fica. Desligado, o Foca corta também as pausas com atividade na tela.
- Ao abrir a aba, o Foca mede a gravação uma vez, com o andamento à vista e um **Cancelar**. Antes de cortar, o botão já diz quantos silêncios saem, como **Cortar 5 silêncios**, e embaixo dele aparece quanto o vídeo fica mais curto, como "O vídeo fica 0:05 mais curto."
- A contagem muda na hora quando você mexe no **Cortar a partir de** ou na chave. Sem nada a cortar, o botão some.
- Com a aba à mostra, cada silêncio que vai sair aparece na faixa **Gravação**, em vermelho com listras sobre a onda. Clique nas listras para manter uma pausa. O silêncio ganha um contorno tracejado. A contagem e a duração são atualizadas. Clicar de novo o devolve ao corte. O que você manteve continua mantido ao mudar o **Cortar a partir de**, enquanto o editor estiver aberto.
- Clique em **Cortar silêncios**. O Foca diz quantos cortou e quanto o vídeo encurtou.
- O corte vale para o vídeo todo: tela, câmera, som do Mac e microfone saem juntos.
- Em **Pausas removidas**, clique no tempo para ir até a emenda e em **Restaurar** para recolocar só aquela pausa. A lista guarda os novos cortes automáticos enquanto a posição ainda puder ser identificada. Gravações antigas continuam com a opção **Restaurar** na própria emenda.
- ⌘Z desfaz. A gravação original nunca muda.
- Limite: o corte não é automático ao abrir o editor. Você decide quando cortar.

## Onde fica

- **No app:** no editor, a aba **Silêncios** do inspetor, o último ícone da coluna à esquerda.
- **Pelo comando `foca`:** `foca cut-silences <gravação> [pausa] [--ignore-activity]`.

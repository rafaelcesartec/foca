---
id: proporcoes
title: Proporções
summary: Automático, 16:9, 1:1, 4:5 ou 9:16 num clique, mantendo cortes, zooms e legendas de cada versão.
group: Cortes e formato
status: disponível
since: 0.1.0
order: 70
---

## A dor

Gravo uma vez e preciso publicar no YouTube, no Instagram e no Reels. Cada lugar quer um formato, e refazer a edição para cada um toma a tarde inteira.

## O que faz

Um botão no topo do vídeo troca a proporção. A tela se encaixa no quadro novo e o fundo preenche o que sobra. Os cortes, zooms e legendas continuam iguais, então você exporta a mesma edição em vários formatos.

## Como funciona

- **Automático**: o tamanho da tela gravada. Numa gravação de janela, o tamanho do monitor.
- **16:9**: YouTube e X.
- **1:1**: post do Instagram.
- **4:5**: retrato do Instagram.
- **9:16**: Reels, TikTok, Shorts e Stories, com layouts próprios para o celular.
- O botão mostra o tamanho final do vídeo em pixels.
- Na exportação pelo comando, dá para escolher outra proporção só para aquele arquivo, sem mudar a edição.
- Gravação nova começa no Automático.

## Onde fica

- **No app:** no editor, o botão de proporção no topo do vídeo.
- **Pelo comando `foca`:** `foca aspect <gravação> auto|16:9|1:1|4:5|9:16`, ou `foca export … --aspect 9:16`.

---
id: moldura
title: Margem, cantos e sombra
summary: A gravação flutua sobre o fundo, com margem, cantos arredondados e sombra, como num vídeo de lançamento.
group: Visual e exportação
status: disponível
since: 0.1.0
order: 20
---

## A dor

Quero que a gravação flutue sobre o fundo, com cantos arredondados e uma sombra leve, como nos vídeos de lançamento. Também quero esconder a barra de menus ou o Dock que apareceram na borda. Fazer isso depois exige outro programa.

## O que faz

A aba Cena ajusta a moldura da gravação: quanto de margem sobra em volta, o raio dos cantos, a força da sombra, o desfoque do fundo e o recorte de cada lado da tela gravada. O que você vê no editor é o que sai no vídeo.

## Como funciona

- **Margem** ajusta os quatro lados juntos. Desligue **Mesma margem nos 4 lados** para mexer em **Em cima**, **Embaixo**, **Esquerda** e **Direita** separados.
- **Desfoque do fundo** desfoca só o fundo, nunca a gravação.
- **Sombra** e **Cantos** valem para a gravação que fica à mostra sobre o fundo.
- **Recortar** corta de cada lado da tela gravada antes de ela entrar no quadro. **Redefinir** volta ao todo. Zoom, cursor e cliques seguem a tela recortada.
- Clique duplo num controle volta ao valor padrão.
- Com a chave **Fundo** desligada, desfoque, sombra e cantos ficam travados, mas guardam o valor para quando você religar.
- Limite: o recorte não existe numa gravação só da câmera.

## Onde fica

- **No app:** no editor, a aba **Cena** do inspetor, abaixo da galeria de fundos.
- **Pelo comando `foca`:** `foca set <gravação> frame.spacing.top|frame.blur|frame.radius|frame.shadowStrength|frame.crop.left <valor>`.

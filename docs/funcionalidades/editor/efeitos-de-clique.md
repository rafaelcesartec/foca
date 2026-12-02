---
id: efeitos-de-clique
title: Efeitos de clique
summary: Ondas, um ponto ou faíscas a cada clique, no tamanho e na cor que você escolher, para ninguém perder o clique.
group: Zoom e cursor
status: disponível
since: 0.2.0
order: 30
---

## A dor

Quem assiste não percebe quando eu cliquei. O cursor só para em cima do botão e a tela muda, sem aviso. Num clique duplo, ninguém entende o que aconteceu.

## O que faz

Cada clique ganha uma animação curta no ponto exato do clique. Um clique duplo mostra duas, um triplo mostra três. O efeito aparece igual no editor e no vídeo exportado.

## Como funciona

- Ligue **Efeito de clique**.
- Escolha o desenho: **Ondas**, um anel que se abre, **Ponto**, um disco que cresce e some, ou **Faíscas**, oito faíscas saindo do centro (o padrão).
- **Tamanho do efeito** vai de 0,5× a 2×.
- Escolha a cor numa grade de dez cores ou em **Outra cor**.
- O efeito aparece mesmo com o cursor escondido.
- Os efeitos acompanham o zoom.

## Onde fica

- **No app:** no editor, a aba **Cursor** do inspetor, abaixo dos ajustes do cursor.
- **Pelo comando `foca`:** `foca set <gravação> cursor.clickEffect|cursor.clickStyle|cursor.clickSize|cursor.clickColor <valor>`.

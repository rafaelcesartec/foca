---
id: formato-vertical
title: Vertical para o celular
summary: No 9:16, a tela segue o mouse e a câmera segue o seu rosto, com a câmera flutuando ou dividindo o quadro.
group: Cortes e formato
status: disponível
since: 0.1.0
order: 80
---

## A dor

Uma tela horizontal espremida num vídeo vertical fica minúscula. Cortar só um pedaço da tela perde o que eu clico. E a minha câmera fica no lugar errado ou corta o meu rosto.

## O que faz

O formato 9:16 tem layouts próprios. A tela desliza para os lados atrás do mouse e aproxima nos zooms. A câmera vai atrás do seu rosto e pode flutuar sobre a tela ou ocupar um bloco em cima ou embaixo.

## Como funciona

- Escolha o **Layout**: **Flutuante**, com você numa bolha sobre a tela, ou **Dividido**, com a câmera e a tela empilhadas.
- **Preencher** faz a tela cobrir a área e deslizar atrás do mouse. Desligado, a tela inteira cabe no meio, com o fundo em volta.
- No Dividido, escolha a câmera **Em cima** ou **Embaixo** e o **Tamanho da câmera**, de 25% a 50% da altura.
- **Acompanhar o rosto** move o corte da câmera atrás de você.
- **Tamanho no vertical** ajusta a câmera nos momentos em que só ela aparece: da largura do vídeo, sobre preto, até preencher o quadro.
- A palavra falada já vem destacada na legenda ao passar para o vertical.

## Onde fica

- **No app:** no editor, escolha 9:16 no botão de proporção. O botão **Layout** aparece ao lado. Câmera em cima ou embaixo, tamanho e rosto ficam na aba **Apresentador** do inspetor.
- **Pelo comando `foca`:** `foca aspect <gravação> 9:16` e `foca set <gravação> frame.verticalLayout|frame.fillsScreen|frame.cameraOnTop|frame.cameraShare <valor>`.

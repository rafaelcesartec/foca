---
id: exportar-gif
title: Exportação em GIF
summary: Um GIF que sempre cabe em 10 MB, em loop ou tocando uma vez, do trecho que você escolher.
group: Visual e exportação
status: disponível
since: 0.2.0
order: 50
---

## A dor

Quero um GIF curto para o README do GitHub ou para um post, mas o arquivo sai enorme e passa do limite. Fico testando tamanho e quadros por segundo até caber.

## O que faz

O Foca faz o GIF de um trecho do vídeo editado e escolhe sozinho o tamanho e os quadros por segundo para ele caber em 10 MB, o limite do GitHub. Antes de exportar, você vê a duração, o tamanho e o peso estimado.

## Como funciona

- Em **Exportar**, escolha **GIF** em **Formato** e clique em **Escolher o trecho**.
- Uma janela aparece na linha do tempo. Arraste as pontas para escolher o trecho, de 1 a 20 segundos. O vídeo toca só esse pedaço em loop.
- Uma barra logo acima da linha do tempo mostra o tempo, a resolução, os quadros por segundo e o peso. Se não couber em 10 MB, ela avisa para encurtar.
- **Repetir sem parar** vem ligado. Desligado, o GIF toca uma vez.
- O Foca tenta 720p a 15 fps, depois 720p a 10 fps e 480p a 10 fps, e fica com a primeira que cabe.
- Limite: o GIF não tem som. A legenda ligada sai desenhada.

## Onde fica

- **No app:** no editor, **Exportar** › **Formato** › **GIF** › **Escolher o trecho**, e depois **Exportar GIF** na barra acima da linha do tempo.
- **Pelo comando `foca`:** `foca export <gravação> <saída.gif> [--start s --end s] [--loop on|off]`.

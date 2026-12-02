---
id: exportar-video
title: Exportação em MP4
summary: Exporte de 720p a 4K, a 24, 30 ou 60 fps, em H.264 ou HEVC, com o andamento num cartão no canto.
group: Visual e exportação
status: disponível
since: 0.1.0
order: 40
---

## A dor

Na hora de exportar, aparece uma tela cheia de opções técnicas que eu não entendo. O computador trava até terminar, e eu não sei quanto vai pesar o arquivo.

## O que faz

O Foca exporta o vídeo com tudo o que você editou, em poucas escolhas claras. Ele mostra o tamanho em pixels e uma estimativa do peso antes de começar, e o andamento num cartão no canto da janela.

## Como funciona

- Em **Formato**, escolha **MP4**.
- **Resolução**: **Original** (o tamanho da gravação, na proporção escolhida), **HD**, **Full HD**, **Quad HD** ou **4K**.
- **Quadros por segundo**: 24, 30 ou 60 (padrão 60).
- **Codificação**: **H.264**, que abre em qualquer lugar, ou **HEVC**, com arquivo menor.
- Com legenda, escolha em **Arquivos**: **Vídeo**, **Vídeo + .srt** ou **Só o .srt**. A legenda ligada no editor sai desenhada no vídeo.
- O cartão de exportação mostra o andamento e tem **Cancelar exportação**. No fim, oferece **Abrir**, **Finder** e **Copiar** o caminho.
- A gravação aparece como **Exportado** no Início.

## Onde fica

- **No app:** no editor, o botão **Exportar** no alto da janela (⌘E).
- **Pelo comando `foca`:** `foca export <gravação> <saída.mp4> [--resolution] [--fps] [--codec] [--aspect] [--start --end]`.

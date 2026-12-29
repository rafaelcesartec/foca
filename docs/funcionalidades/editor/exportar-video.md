---
id: exportar-video
title: Exportação em MP4
summary: Exporte de 720p a 4K em poucas escolhas claras, vendo o peso do arquivo antes de começar.
group: Visual e exportação
status: disponível
since: 0.1.0
order: 40
---

## A dor

Na hora de exportar, aparece uma tela cheia de opções técnicas que eu não entendo. O computador trava até terminar, e eu não sei quanto vai pesar o arquivo.

## O que faz

O Foca exporta o vídeo com tudo o que você editou, em poucas escolhas claras. Ele mostra o tamanho em pixels e o peso máximo do arquivo antes de começar, e o andamento num cartão no canto da janela.

## Como funciona

- Em **Formato**, escolha **MP4**.
- Para exportar só uma parte, pressione **R** e arraste para marcar um único intervalo. Em **Exportar**, escolha **Intervalo**. A opção padrão é **Vídeo inteiro**. A duração e o tamanho estimado acompanham a escolha. No arquivo .srt, o tempo começa no início do intervalo exportado.
- **Resolução**: **Original** (o tamanho da gravação, na proporção escolhida; o recomendado, com o texto nítido como na tela), **HD**, **Full HD**, **Quad HD** ou **4K**.
- **Quadros por segundo**: 24, 30 ou 60 (padrão 60).
- **Codificação**: **H.264**, que abre em qualquer lugar, ou **HEVC**, com arquivo menor. O H.264 vai até 4096 × 2304; num vídeo maior (uma tela 5K no tamanho original), a opção some e ele sai em HEVC.
- **Qualidade máxima** reduz a compressão e aumenta o arquivo. Quando a imagem da tela ou janela ultrapassa o tamanho original, o texto ganha nitidez aos poucos conforme o zoom se estabiliza. A opção começa ligada quando você gravou com ela. Para preservar detalhes, use a resolução **Original**.
- Com legenda, escolha em **Arquivos**: **Vídeo**, **Vídeo + .srt** ou **Só o .srt**. A legenda ligada no editor sai desenhada no vídeo.
- O cartão de exportação mostra o andamento e tem **Cancelar exportação**. Fechar a janela no meio pergunta antes de interromper. No fim, oferece **Abrir**, **Finder** e **Copiar** o caminho.
- A gravação aparece como **Exportado** no Início.

## Onde fica

- **No app:** no editor, o botão **Exportar** no alto da janela (⌘E).
- **Pelo comando `foca`:** `foca export <gravação> <saída.mp4> [--resolution] [--fps] [--codec] [--maximum-quality] [--aspect] [--start --end]`.

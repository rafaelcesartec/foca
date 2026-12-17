---
id: exportar-gif
title: Exportação em GIF e JPEG XL
summary: Exporte um trecho em GIF para compartilhar em mais lugares ou em JPEG XL para preservar mais cores e detalhes.
group: Visual e exportação
status: disponível
since: 0.2.0
order: 50
---

## A dor

Quero um GIF curto para o README do GitHub ou para um post, mas o arquivo sai enorme e passa do limite. Fico testando tamanho e quadros por segundo até caber.

## O que faz

Exporte um trecho como animação sem som, em repetição ou tocando uma vez. As legendas visíveis aparecem na animação.

## Como funciona

- Em **Exportar**, escolha **GIF**.
- Em **Codificação**, escolha **GIF** ou **JXL**. Mais apps aceitam GIF. O JPEG XL preserva mais cores e detalhes e pode gerar arquivos menores. Alguns apps mostram só o primeiro quadro do JPEG XL.
- Ajuste **Repetir sem parar** e clique em **Escolher o trecho**. Se já marcou um único intervalo, o Foca usa essa seleção. Arraste as pontas na linha do tempo para ajustar a duração entre 1 e 20 segundos.
- Clique em **Exportar GIF** ou **Exportar JXL** para salvar. Se cancelar, o Foca recupera a seleção anterior desde que os tempos do vídeo continuem iguais.
- Para tentar manter o GIF em até 10 MB, o Foca estima o tamanho a 720p com 15 fps, a 720p com 10 fps e a 480p com 10 fps. A barra avisa se a estimativa ultrapassar o limite.
- O JPEG XL usa até 720p a 15 fps, sem limite de tamanho de arquivo. Nenhum dos formatos ultrapassa a resolução da gravação.

## Onde fica

- **No app** · **Exportar** › **GIF** › **Codificação**. Para trocar durante a prévia, abra **Ajustes** na barra da animação.
- **Pelo comando** · `foca export <gravação> saída.jxl --start 2 --end 6 --loop on`. Para GIF, use a extensão `.gif`.

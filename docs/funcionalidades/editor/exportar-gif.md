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

1. Em **Exportar**, escolha **GIF**.
2. Em **Codificação**, escolha **GIF** ou **JXL**. O GIF tem maior compatibilidade. O JPEG XL preserva mais cores e detalhes e pode gerar arquivos menores. Alguns aplicativos exibem apenas o primeiro quadro do JPEG XL.
3. Ajuste **Repetir sem parar** e clique em **Escolher o trecho**. Se já marcou um intervalo, o Foca usa essa seleção. Arraste as pontas na linha do tempo para ajustar a duração entre 1 e 20 segundos.
4. Clique em **Exportar GIF** ou **Exportar JXL** para salvar. Cancelar recupera a marcação se os tempos do vídeo continuarem iguais.

No GIF, o Foca estima o peso e testa 720p a 15 fps, 720p a 10 fps e 480p a 10 fps para tentar caber em 10 MB. A barra avisa quando a estimativa ultrapassa o limite. O JPEG XL usa até 720p a 15 fps, sem limite de peso. Os dois respeitam a resolução da gravação.

## Onde fica

- **No app** — **Exportar** › **GIF** › **Codificação**. Para trocar durante a prévia, abra **Ajustes** na barra da animação.
- **Pelo comando** — `foca export <gravação> saída.jxl --start 2 --end 6 --loop on`. Use a extensão `.gif` para GIF.

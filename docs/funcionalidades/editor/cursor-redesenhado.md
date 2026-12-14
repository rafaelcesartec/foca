---
id: cursor-redesenhado
title: Cursor suave
summary: O cursor é redesenhado nítido em qualquer tamanho e desliza em vez de tremer, no estilo que você escolher.
group: Zoom e cursor
status: disponível
since: 0.1.0
order: 20
---

## A dor

Num vídeo com zoom, o cursor gravado fica borrado e pequeno. A mão treme, ele pula de um lado para o outro e quem assiste perde onde ele está. E quando paro de mexer, ele fica parado no meio da tela.

## O que faz

O Foca não grava o cursor na imagem. Ele guarda o caminho do mouse e desenha o cursor de novo, nítido em qualquer zoom. O movimento sai suave, e o cursor pode sumir quando está parado ou enquanto você digita.

## Como funciona

- Escolha o **Estilo**: **Do sistema**, **Seta moderna** (o padrão) ou **Ponto**.
- **Tamanho** vai de 1× a 3× (padrão 1,5×). **Suavidade** controla o quanto o movimento é alisado (padrão 60%).
- **Esconder quando parado** e **Esconder enquanto digita** vêm ligados. Ao digitar, o cursor some depois de duas teclas seguidas e volta quando o mouse anda ou clica.
- **Inclinar ao mover** inclina o cursor para o lado em que ele anda e o endireita com um balanço curto quando para.
- **Mostrar cursor** desligado tira o cursor do vídeo todo e guarda os ajustes.
- O cursor gravado muda de forma como no Mac: a mão nos links, o cursor de texto nos campos.

## Onde fica

- **No app:** no editor, a aba **Cursor** do inspetor.
- **Pelo comando `foca`:** `foca set <gravação> cursor.shape|cursor.size|cursor.smoothing|cursor.hideWhenIdle|cursor.hideWhileTyping|cursor.tilts|cursor.visible <valor>`.

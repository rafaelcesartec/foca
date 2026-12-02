---
id: musica-e-sons
title: Música e sons
summary: Ponha uma trilha ou um efeito sonoro em faixas próprias, com volume, fade e a forma da onda à vista.
group: Cortes e formato
status: disponível
since: 0.1.0
order: 100
---

## A dor

Uma música de fundo deixa o vídeo mais leve, mas para colocar eu preciso de outro editor. E quando corto um pedaço do vídeo, a música fica fora do lugar.

## O que faz

Você traz músicas e efeitos para faixas de áudio embaixo da gravação. Cada clipe tem volume, entrada e saída suaves, e mostra a forma da onda. Quando você corta ou apara trechos antes dele, o clipe anda junto para continuar sobre o mesmo conteúdo.

## Como funciona

- Clique em **Adicionar áudio** (⇧⌘I), arraste um arquivo para a faixa **Áudio** ou clique num ponto vazio dela.
- Arraste o clipe para mover, inclusive para outra faixa. As bordas aparam o começo e o fim.
- Clique no clipe para **Volume**, **Entrada suave** e **Saída suave**. As bolinhas nas pontas também ajustam os fades.
<!-- próxima versão -->
- O clique no clipe leva a agulha até ali e mostra **Volume**, **Entrada suave** e **Saída suave** dele no inspetor. O botão direito tem **Opções…**, **Dividir na agulha** e **Apagar**.
- Arraste um arquivo de áudio para qualquer ponto da linha do tempo: solto numa faixa **Áudio**, entra nela; solto em outro lugar (outra faixa, a régua ou o vazio embaixo), entra numa faixa nova. A linha **Solte para pôr o áudio numa faixa nova** só aparece enquanto o arquivo é arrastado.
<!-- /próxima versão -->
- Vários clipes em faixas diferentes tocam juntos.
- O arquivo é copiado para a pasta da gravação.
- Limite: só entra áudio. Um arquivo de vídeo é recusado. A música não acelera nos trechos com velocidade mudada.

## Onde fica

- **No app:** no editor, o botão **Adicionar áudio** na barra acima da linha do tempo, e as faixas **Áudio**.
- **Pelo comando `foca`:** `foca add-audio`, `foca media`, `foca fade` e `foca split <gravação> <segundo> sounds[i]`.

---
id: volume-da-voz-e-do-som
title: Volume da voz e do som do Mac
summary: A sua voz e o som do Mac têm volumes separados, no vídeo todo ou num trecho, com entrada e saída suaves.
group: Teclas, legendas e voz
status: disponível
since: 0.1.0
order: 40
---

## A dor

O vídeo que eu mostrava tocou alto e cobriu a minha explicação. Num trecho, a minha voz saiu baixa. Como o áudio veio misturado, baixar um baixava o outro.

## O que faz

A voz e o som do Mac são gravados separados, então cada um tem o seu volume. O volume vale para o vídeo todo ou só para um trecho. O começo e o fim do vídeo podem subir e descer o som suavemente.

## Como funciona

- **Volume da voz** e **Volume do som da tela** valem para o vídeo todo.
- Para um trecho, clique nele (ou botão direito) e ajuste o volume em **Neste trecho**.
<!-- próxima versão -->
- As opções do trecho, com o volume dele, aparecem no inspetor no clique duplo, no **Return** ou no botão direito › **Opções…**.
- Para o vídeo todo, tudo fica na aba **Som** do inspetor, com o alto-falante: primeiro a voz (**Microfone**, **Volume da voz** e **Remover ruído**), depois o **Som da tela** e o volume dele, e por fim **Entrada suave** e **Saída suave**. Quando há trechos com volume próprio, a linha logo abaixo do volume diz quantos, **Mostrar** os escolhe na linha do tempo e **Igualar ao vídeo** os faz usar o do vídeo todo.
<!-- /próxima versão -->
- Quando há trechos com volume próprio, o ícone da faixa mostra quantos e oferece igualar todos à faixa.
- **Entrada suave** e **Saída suave**, de 0 a 5 segundos, sobem o som no começo e descem no fim do vídeo.

## Onde fica

- **No app:** no editor, o ícone da faixa **Gravação**. Para um trecho, o clique ou botão direito nele.<!-- próxima versão --> Agora na aba **Som** do inspetor. Para um trecho, o clique duplo ou o botão direito nele.<!-- /próxima versão -->
- **Pelo comando `foca`:** `foca set <gravação> audio.microphoneVolume|audio.systemVolume <valor>` e `foca fade <gravação> audio <entrada> <saída>`.

---
id: voz-limpa
title: Voz limpa
summary: O ruído de fundo sai da sua voz por padrão, com o isolamento de voz do próprio macOS.
group: Teclas, legendas e voz
status: disponível
since: 0.2.0
order: 30
---

## A dor

Gravo em casa e aparece o ventilador, o ar-condicionado, o barulho da rua. Limpar o áudio pede um programa à parte que eu não sei usar.

## O que faz

O Foca tira o ruído de fundo da voz gravada com o isolamento de voz do macOS. Vem ligado em toda gravação. A voz original continua guardada, e você volta a ela quando quiser.

## Como funciona

- Na primeira abertura da gravação, o Foca prepara a voz limpa. Leva uns 3 segundos por minuto de gravação.
- Desligue **Remover ruído** para ouvir a voz original.
- Se o macOS não conseguir limpar, o vídeo segue com a voz original e o Foca avisa.
- Limite: vale só para o microfone. O som do Mac não passa pela limpeza.

## Onde fica

- **No app:** no editor, o ícone da faixa **Gravação** › **Remover ruído**.<!-- próxima versão --> Agora na aba **Som** do inspetor, com o alto-falante, abaixo do **Volume da voz**.<!-- /próxima versão -->
- **Pelo comando `foca`:** `foca denoise <gravação> on|off`.

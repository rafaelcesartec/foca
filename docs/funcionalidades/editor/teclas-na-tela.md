---
id: teclas-na-tela
title: Teclas na tela
summary: Os atalhos que você aperta aparecem no vídeo, sem o texto que você digita, e você decide isso depois de gravar, sem preparar nada antes.
group: Teclas, legendas e voz
status: disponível
since: 0.2.0
order: 10
---

## A dor

Ensino um programa cheio de atalhos e quem assiste se perde: algo acontece na tela e ninguém sabe que teclas eu apertei. Os programas que mostram as teclas precisam ser ligados antes e ficam na minha tela enquanto gravo.

## O que faz

O Foca guarda as teclas enquanto você grava, sem mostrar nada na sua tela. No editor, elas aparecem no vídeo como pílulas, no lugar e no estilo que você escolher. Esqueceu que ia precisar? Ligue depois.

## Como funciona

- Aparece o que é atalho: tecla com ⌘ ou ⌃ (com o ⇧ junto, como ⇧⌘A e ⌃⇧C) e teclas como Esc, Return, Tab, Backspace, Delete, Espaço, as setas e F1–F20.
- O texto que você digita não aparece: o zoom já acompanha o que se escreve. ⇧ só para a maiúscula e ⌥ para um acento também são texto.
- Fora de um campo de texto, uma letra sozinha é atalho do app e aparece, como o K que pausa um vídeo ou a / que abre a busca.
- A mesma tecla apertada várias vezes seguidas vira um contador, como ⌫ ×10 ou ⌘Z ×3, até passar o tempo de **Juntar repetidas**.
- Ligue **Mostrar teclas** e escolha a **Cor**, a **Posição** numa grade de nove lugares, o **Tamanho** e a **Distância da borda**. Com as teclas desligadas, as opções ficam travadas e voltam como estavam ao religar.
- Nas gravações novas, as teclas vêm desligadas e, ao ligar, aparecem embaixo à esquerda, com a **Distância da borda** em 25%, mais perto do canto. Um vídeo que você já editou fica com as teclas onde estavam.
- Ajuste também **Juntar repetidas**, o **Tempo na tela** e o **Tempo para sumir**.
- **Mostrar cliques junto com as teclas** mostra também os cliques do mouse.
- Até três pílulas ficam empilhadas. Ao mudar uma opção, o vídeo mostra uma amostra das teclas por alguns segundos.
- Limite: nada é guardado em campo de senha, e ⇧, ⌃, ⌥ ou ⌘ apertado sozinho não aparece. Gravações de antes deste recurso não guardaram as teclas e não mostram nada; as gravadas sem a permissão de Acessibilidade não sabem onde você digitava e escondem toda letra sem ⌘ ou ⌃.

## Onde fica

- **No app:** no editor, a aba **Teclas** do inspetor.
- **Pelo comando `foca`:** `foca set <gravação> keystrokes.visible|keystrokes.position|keystrokes.size|keystrokes.lineBreakDelay <valor>`.

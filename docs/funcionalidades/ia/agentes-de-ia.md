---
id: agentes-de-ia
title: Edite com a sua IA
summary: O Claude Code e o Codex editam as suas gravações pelo comando foca, e você confere tudo no editor.
status: disponível
since: 0.1.0
order: 10
---

## A dor

Cortar gagueira, repetição e frase recomeçada pede ouvir o vídeo inteiro com atenção. Peço para uma IA ajudar e ela tenta escrever código para editar vídeo, gasta uma montanha de tokens e erra o tempo dos cortes.

## O que faz

O Foca não tem IA própria. Ele entrega ao seu agente, o Claude Code ou o Codex, um comando `foca` com as mesmas ferramentas do editor. O agente lê a transcrição palavra por palavra, os cliques e as teclas com os tempos, olha qualquer quadro e faz os cortes no ponto exato, sem escrever código de vídeo.

## Como funciona

- Ao abrir, o Foca instala o comando `foca` no terminal e um guia (a skill) no Claude Code e no Codex, para o agente saber usar.
<!-- próxima versão -->
- Na primeira abertura, o Foca pergunta onde instalar a skill: no Claude Code ou na pasta que o Codex, o Antigravity e o Grok Build leem juntos.
- O agente também cuida da biblioteca: busca, duplica, renomeia e manda projetos para o Lixo só com a sua confirmação. Ele muda os ajustes de gravação e salva estilos para os próximos vídeos.
<!-- /próxima versão -->
- Peça em linguagem comum: "corta os silêncios", "tira as gaguejadas", "deixa na vertical para o Reels", "faz um GIF de 0:12 a 0:20", "exporta em 1080p".
- O agente corta, reordena, ajusta zooms, corrige a legenda, troca o fundo, cria um cursor ou um efeito de clique e muda qualquer ajuste do editor pelo nome.
- Com a gravação aberta no editor, cada mudança aparece na hora e o **Desfazer** volta cada passo. O agente pode abrir a gravação, mover a agulha e selecionar o item de que está falando.
- Tudo o que o agente muda tem um controle no editor para você ajustar à mão.
- O agente usa a sua conta dele. Só o que você manda ao agente sai do seu Mac.

## Onde fica

- **No app:** Ajustes › Agentes › **Skill do Foca no Claude Code e no Codex**: **Em todas as pastas**, **Só na pasta das gravações** ou **Não instalar**.
- **Pelo comando `foca`:** `foca help` lista tudo. Os principais são `foca transcript`, `foca cut`, `foca set`, `foca open` e `foca export`.

---
id: gravar-com-agente
title: Sua IA grava a demonstração
summary: Peça o tutorial. O agente escolhe a janela, grava, confere o que entrou no vídeo e para quando termina.
status: disponível
since: 0.5.1
order: 20
---

## A dor

Um agente que usa o computador já sabe clicar e digitar no meu app. Mas alguém ainda precisa abrir o gravador, escolher a janela, apertar o botão na hora certa e torcer para que a tela certa tenha entrado. E os cliques do agente nem sempre aparecem no vídeo, então o zoom fica perdido.

## O que faz

O Claude Code ou o Codex controla a gravação pelo comando `foca`. O agente lista as telas e janelas abertas, grava a que importa, vê o último quadro que entrou no vídeo e para quando a demonstração acaba. Os cliques e as teclas que ele faz entram na gravação, e o zoom automático acompanha cada um.

## Como funciona

- Peça em linguagem comum: "grava um tutorial do relatório novo na janela do Chrome".
- O agente confere as permissões, escolhe a janela pelo nome e começa. Câmera, microfone e som do Mac começam desligados, a não ser que você peça.
- Durante a gravação, o agente olha o quadro bruto que está entrando no vídeo para confirmar que o app certo aparece. Ele também é avisado quando há cliques fora da área gravada.
- A cada passo mostrado, o agente deixa uma marca com o nome da cena. As marcas aparecem na régua do editor e acompanham cortes e trechos duplicados.
- Ao parar, a gravação vira um projeto comum na biblioteca, pronto para o agente ou você editar.
- Você pode pausar ou parar pela barra de menus a qualquer momento. Uma ordem atrasada do agente nunca para outra gravação.

## Onde fica

- **No app:** a foca na barra de menus mostra a gravação do agente como qualquer outra, com **Pausar** e **Parar**.
- **Pelo comando `foca`:** `foca record sources`, `foca record start`, `foca record status`, `foca record preview`, `foca record mark` e `foca record stop`.

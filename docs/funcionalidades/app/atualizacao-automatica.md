---
id: atualizacao-automatica
title: Atualização com um clique
summary: O Foca avisa quando há versão nova e se atualiza com um clique, sem interromper uma gravação.
status: disponível
since: 0.2.0
order: 30
---

## A dor

Para atualizar um app baixado fora da App Store, tenho que lembrar de visitar o site, baixar de novo e arrastar para Aplicativos. Ou fico meses numa versão velha sem saber.

## O que faz

O Foca procura versões novas sozinho. Quando há uma, aparece um aviso discreto com **Atualizar** e **Agora não**. Um clique baixa, confere e instala a versão nova.

## Como funciona

- O Foca procura ao abrir e depois uma vez por dia.
- O aviso mostra o andamento do download. Antes de trocar o app, o Foca confere a soma de verificação e a assinatura do arquivo.
- Gravando ou exportando, a instalação espera terminar.
- **Agora não** esconde o aviso dessa versão. **Procurar atualizações…** procura na hora e volta a mostrar uma versão pulada.
<!-- próxima versão -->
- O aviso vira um botão **Atualizar** com o número da versão, acima dos **Ajustes** no Início e no painel da barra de menus. Ele fica ali até você atualizar e mostra o andamento do download.
- Se você fechar o Foca sem atualizar, ele pergunta na próxima vez que abrir. Quem responde **Agora não** continua com o botão: nenhuma versão fica escondida.
<!-- /próxima versão -->

## Onde fica

- **No app:** o aviso aparece no Início e no painel da barra de menus. **Procurar atualizações…** fica no menu Foca.

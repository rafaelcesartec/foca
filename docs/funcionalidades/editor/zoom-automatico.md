---
id: zoom-automatico
title: Zoom automático
summary: O vídeo aproxima sozinho nos botões em que você clica e no texto que você digita, sem desenhar quadro-chave.
group: Zoom e cursor
status: disponível
since: 0.1.0
order: 10
---

## A dor

Gravei a tela inteira de um monitor grande e no celular ninguém enxerga o botão que eu cliquei. Para dar zoom, tenho que assistir tudo de novo, marcar cada momento e animar a aproximação na mão. Uma hora de trabalho para um vídeo de dez minutos.

## O que faz

Enquanto você grava, o Foca anota onde você clicou e o que digitou. Ao abrir o editor, os zooms já estão na linha do tempo: a imagem aproxima no controle clicado e acompanha o texto enquanto você escreve. Você ajusta, apaga ou cria qualquer zoom depois.

## Como funciona

- Um clique num controle aproxima: botão, campo, seletor, menu, slider, caixa de marcar ou link. Um clique solto no vazio não aproxima.
- Um clique triplo em qualquer lugar aproxima de propósito.
- Ao digitar, a imagem segue o cursor de texto e só se move quando ele chega perto da borda.
- Selecionar um texto arrastando aproxima no meio da seleção.
- Funciona nos vídeos horizontais e nos verticais.
- Para ajustar: arraste um zoom na faixa para mudar de lugar e as bordas para mudar a duração. O botão direito num zoom abre a **Ampliação** só dele (de 1,25× a 4×), **Escolher foco** e apagar.
- Um clique num ponto vazio da faixa cria um zoom ali; passando o mouse, uma pílula tracejada com "+" mostra onde ele entra. **⌥⌘Z** cria um zoom na agulha, focado onde o mouse estava.
<!-- próxima versão -->
- Um clique num zoom mostra as opções dele no inspetor, no lugar da aba. **Ampliação própria** desligada, ele segue a da aba **Zoom**; ligada, aparece a **Ampliação** só dele. Em **Foco**, **Segue o mouse** ou **Ponto fixo**, com **Escolher ponto** para clicar no vídeo. As duas escolhas têm volta, sem ⌘Z. No botão direito, a **Ampliação** tem 1,25×, 1,5×, 2×, 3× e 4×.
- A aba **Zoom** do inspetor, com a lupa, começa por **Adicionar zoom na agulha**, muda a **Ampliação** de todos os zooms, diz quantos há ("12 zooms · 1 com ampliação própria", contando só os que aparecem no vídeo) e tem **Gerar de novo** e **Limpar zooms**, que tira todos. O menu **Vídeo** tem **Gerar zooms de novo** e **Limpar zooms**.
- Na faixa, o bloco só mostra a ampliação quando ela é diferente da de todos os zooms. O zoom que você criou ou ajustou tem uma mão, ou um ponto branco quando o bloco é estreito; gerar os zooms de novo não o troca.
- O botão **Adicionar zoom** da barra tem a lupa da aba **Zoom** com um **+**.
<!-- /próxima versão -->
- O ícone da faixa muda a **Ampliação** de todos os zooms (padrão 1,5×), **Gerar de novo** refaz os automáticos e mantém os que você ajustou, e **Limpar** tira todos.
- Limite: para saber em que você clicou e onde está o texto, o Foca precisa da permissão de Acessibilidade. Sem ela, todo clique conta e o zoom não segue a digitação.

## Onde fica

- **No app:** no editor, a faixa **Zoom do mouse** na linha do tempo e o seu ícone à esquerda. O botão **Adicionar zoom** fica na barra abaixo do vídeo.<!-- próxima versão --> A faixa agora se chama **Zoom**, e os ajustes de todos os zooms ficam na aba **Zoom** do inspetor.<!-- /próxima versão -->
- **Pelo comando `foca`:** `foca zoom <gravação> add|generate|clear|scale`, e `foca zoom <gravação> <n>` para mudar um zoom.

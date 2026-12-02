---
id: velocidade
title: Velocidade
summary: Acelere a espera de um carregamento ou desacelere um detalhe, de 0,1× a 20×, com o som no tom certo.
group: Cortes e formato
status: disponível
since: 0.2.0
order: 40
---

## A dor

Meu vídeo tem dois minutos esperando um build terminar. Cortar tira o contexto, mas deixar como está faz quem assiste desistir. Em outro ponto, um movimento rápido do mouse precisava ser visto devagar.

## O que faz

Cada trecho pode tocar mais rápido ou mais devagar, e a gravação inteira também. O som acompanha com o tom preservado, e legenda, zoom e cursor seguem o conteúdo.

## Como funciona

- As velocidades são 0,1×, 0,25×, 0,5×, 1×, 2×, 4×, 8× e 20×.<!-- próxima versão --> E também 1,25× e 1,5×, para deixar a fala mais ágil sem pressa.<!-- /próxima versão -->
- A velocidade da faixa vale para todos os trechos que não escolheram a sua.
- Um trecho com velocidade própria fica com ela. **Usar a da faixa em todos** faz todos voltarem à da faixa.
- O vídeo editado encurta ou alonga, e a música importada anda junto para continuar no mesmo ponto do conteúdo.
- Limite: a música importada não acelera. Para calar um trecho acelerado, desligue o som dele em Fontes por trecho.

## Onde fica

- **No app:** para o vídeo todo, o ícone da faixa **Gravação** › **Velocidade**. Para um trecho, clique nele (ou botão direito) › **Velocidade**.<!-- próxima versão --> No trecho, o clique duplo mostra as opções no inspetor, com a **Velocidade** dele. A do vídeo todo fica no menu **Vídeo** › **Velocidade do vídeo**, que também tem **Todos os trechos nesta velocidade**. O botão direito e o menu **Vídeo** › **Velocidade do trecho** ou **Velocidade do vídeo** escolhem direto. O **1×** da barra muda só a prévia.<!-- /próxima versão -->
- **Pelo comando `foca`:** `foca speed <gravação> <velocidade>`, `foca speed <gravação> <trecho> <velocidade>` e `foca speed <gravação> track`.

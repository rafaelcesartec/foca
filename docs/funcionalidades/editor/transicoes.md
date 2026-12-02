---
id: transicoes
title: Transições
summary: Corte seco, mergulho em preto ou dissolver em cada emenda entre trechos, sem deixar o vídeo mais longo.
group: Cortes e formato
status: disponível
since: 0.1.0
order: 30
---

## A dor

Depois de cortar um pedaço do meio, a emenda fica um pulo seco que distrai. Quando mudo de assunto, queria uma pausa visual, mas não quero aprender a animar transições.

## O que faz

Cada emenda entre dois trechos ganha a transição que você escolher. A duração é dividida antes e depois da emenda, então o vídeo não fica mais longo.

## Como funciona

- Escolha entre **Corte seco** (o padrão), **Mergulho em preto**, que escurece e clareia no próximo trecho, e **Dissolver**, que mistura um trecho no outro.<!-- próxima versão --> Cada uma é uma peça que mostra o efeito acontecendo, num vídeo de exemplo, com o nome embaixo.<!-- /próxima versão -->
- Ajuste a **Duração**, de 0,2 a 1 segundo (padrão 0,4).
- **Usar em todas as emendas** copia o tipo e a duração para as outras emendas do vídeo.
<!-- próxima versão -->
- Oito efeitos, em peças com o nome embaixo: **Corte** (o padrão), **Dissolver**, **Preto**, **Branco**, **Deslizar**, **Varredura**, **Zoom** e **Desfoque**. Paradas, as peças mostram a mesma imagem; passando o mouse, cada uma toca o efeito.
- A **Duração** tem três opções: 0,3 s, 0,5 s (o padrão) e 1 s. Com **Corte**, ela some. Uma duração diferente que veio de um projeto antigo ou do comando `foca` continua valendo, e o painel marca a mais perto.
<!-- /próxima versão -->
<!-- próxima versão -->
- Quando a emenda esconde um pedaço da gravação, o painel diz quanto, como "2,3 s cortados aqui", e **Restaurar** devolve esse pedaço ao vídeo. Os dois trechos viram um só quando têm as mesmas escolhas; senão o primeiro cresce até o começo do segundo. A dica do botão da emenda também diz quanto foi cortado ali. Só vale quando o trecho de depois vem logo depois na gravação, não num trecho que mudou de ordem.
<!-- /próxima versão -->
- Limite: só há emenda onde o vídeo pula de um ponto a outro da gravação. O primeiro trecho, e um trecho que continua direto o de antes, não têm transição. O Dissolver pode deixar ver um pouco do que foi cortado.

## Onde fica

- **No app:** no editor, o botão de transição que aparece na emenda entre dois trechos da faixa **Gravação**.<!-- próxima versão --> O botão mostra a transição no inspetor, no lugar da aba.<!-- /próxima versão --><!-- próxima versão --> Ou o botão direito num trecho › **Transição**, com a emenda de **Antes** e a de **Depois** dele.<!-- /próxima versão --><!-- próxima versão --> No painel do trecho, **Transição antes** e **Transição depois** abrem o painel da emenda; no menu **Vídeo** › **Transição**, as do trecho escolhido.<!-- /próxima versão -->
- **Pelo comando `foca`:** `foca set <gravação> 'keep[n].transition' <tipo>` e `'keep[n].transitionDuration'`.

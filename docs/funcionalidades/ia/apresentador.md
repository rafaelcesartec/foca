---
id: apresentador
title: Apresentador feito por IA
summary: O agente escreve a narração por cena, e o vídeo do seu avatar entra no Foca já no tempo certo.
status: disponível
since: 0.5.1
order: 30
---

## A dor

Um tutorial só com a tela é frio, e gravar a minha cara e a minha voz toda vez dá trabalho. As ferramentas de avatar fazem o vídeo da pessoa falando, mas alguém precisa escrever a fala no tempo de cada cena e depois encaixar o resultado no lugar certo.

## O que faz

O Foca entrega ao seu agente o roteiro da gravação, cena por cena, com o tempo de cada uma, o que foi dito e onde a pessoa clicou. O agente escreve a narração e gera o apresentador na ferramenta de voz ou avatar que você escolher. Depois traz o vídeo de volta ao Foca como um clipe que você move, apara e divide como qualquer outro.

## Como funciona

- Depois dos cortes, o agente pede o roteiro por cena. Cada cena traz o tempo no vídeo editado e na gravação original.
- O vídeo do apresentador entra no lugar da câmera. A voz dele substitui o microfone só durante o clipe, e a sua volta depois.
- Se o vídeo não tiver voz, ou se você preferir a sua, a imagem entra e o áudio original fica.
- Se um corte mudar a parte da tela que a narração explicava, o Foca avisa que o clipe saiu de sincronia.
- Na vertical, o apresentador e a tela aparecem juntos.
- O Foca não gera avatar nem voz e não envia nada a serviços externos. O arquivo é copiado para dentro do projeto.

## Onde fica

- **No app:** **Vídeo** › **Importar apresentador…**, no editor.
- **Pelo comando `foca`:** `foca narration` monta o roteiro e `foca add-presenter` importa o vídeo.

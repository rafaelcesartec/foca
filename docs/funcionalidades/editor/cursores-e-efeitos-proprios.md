---
id: cursores-e-efeitos-proprios
title: Seus cursores e efeitos
summary: Traga uma pasta de imagens para um cursor próprio, ou uma animação para o clique, e use em qualquer gravação.
group: Zoom e cursor
status: disponível
since: 0.2.0
order: 40
---

## A dor

A minha marca tem um cursor próprio, ou eu quero um clique com a cara do meu canal. Os gravadores só oferecem os desenhos deles, e trocar o cursor exige editar quadro por quadro.

## O que faz

Você adiciona cursores e efeitos de clique feitos por você ou pela sua IA. Eles entram na biblioteca do Foca e aparecem ao lado dos desenhos prontos, para usar em qualquer vídeo.

## Como funciona

- **Cursor:** uma pasta com uma imagem PNG ou SVG por papel, com o nome do papel do CSS (`default.svg` para a seta, `pointer.svg` para a mão, `text.svg` para o texto). Um `cursor.json` opcional diz o ponto de clique e a altura. Cada papel que o pacote traz troca o cursor gravado, e o resto continua o gravado.
- **Efeito de clique:** uma animação com transparência em JPEG XL, WebP ou PNG animado, ou uma pasta de quadros PNG que o Foca junta. Um `click.json` opcional diz o ponto de ancoragem, o tamanho e se a animação pode ser pintada com a cor do efeito.
- Clique no **+** e escolha a pasta ou os arquivos. Um pacote inválido dá um aviso dizendo o que falta, e nada é instalado.
- O **×** ao passar o mouse tira o pacote da biblioteca. Os vídeos que já usam ficam com a cópia deles.
- Escolher um desenho pronto volta ao cursor ou efeito do Foca.
- Limite: o efeito lê até 120 quadros, de no máximo 512 px no lado maior. GIF, MP4 e Lottie não entram.

## Onde fica

- **No app:** no editor, a aba **Cursor** do inspetor. O **+** do cursor fica no **Estilo** e o do efeito na fileira de desenhos do **Efeito de clique**.
- **Pelo comando `foca`:** `foca cursor add <pasta> [<gravação>]` e `foca click add <arquivo-ou-pasta> [<gravação>]`.

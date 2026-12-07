---
id: bolha-da-camera
title: Câmera que sai da frente
summary: A sua câmera numa bolha, nítida ou com a borda esfumada, que desliza quando o mouse chega perto e encolhe no zoom.
group: Cortes e formato
status: disponível
since: 0.1.0
order: 90
---

## A dor

Gravo um tutorial com a câmera no canto e, bem na hora importante, o meu rosto tampa o botão que estou mostrando. Para consertar, tenho que achar cada momento e mudar a câmera de lugar na mão.

## O que faz

A câmera aparece numa bolha sobre o vídeo. Quando o mouse para sobre ela, a bolha desliza para a borda oposta e volta quando você termina. Durante um zoom, ela pode encolher para não roubar espaço.

## Como funciona

- Em **Aparência**, escolha **Padrão** (a borda nítida), **Desfoque suave** (a borda esfumada, sumindo no fundo) ou **Ocultar** (sem a câmera no vídeo). Vale para o vídeo todo.
- Escolha a **Posição** numa grade de nove, a **Forma** (**Círculo**, **Quadrado arredondado**, **Retângulo largo** ou **Retângulo alto**) e o **Tamanho**.
- **Distância da borda** aproxima a bolha da borda do vídeo ou a afasta, como nas teclas.
- Em **Recortar**, arraste os cantos do retângulo sobre a imagem da câmera para ficar só com a parte que importa. O recorte vale na bolha, no vídeo só com a câmera e no 9:16 Dividido.
- **Diminuir durante o zoom** encolhe a bolha enquanto o vídeo está aproximado.
- **Espelhar** inverte a imagem da câmera.
- **Acompanhar o rosto** mantém você na bolha, sem sair do recorte, em três níveis: **Desligado**; **Suave**, em que mexidas pequenas não movem a câmera e, quando você vai para o lado de verdade, ela vai junto e, ao parar, volta a te centrar; e **Fixo**, com o rosto no meio o tempo todo.
- O desvio do mouse é automático e não tem controle. A bolha de cima desce, e as do meio e de baixo sobem. Ele é calculado uma vez, para a bolha não ficar piscando.
- Para ligar ou desligar a câmera no vídeo todo ou num trecho, use as fontes por trecho. Um trecho com a câmera ligada à mão a mostra até no **Ocultar**.
- As chaves **Tela** e **Câmera** do vídeo todo ficam no topo da aba **Apresentador**. Com **Ocultar** ou **Orbe** e a tela ligada, a chave da câmera some.
- Limite: no 9:16 Dividido, a bolha dá lugar ao bloco da câmera.

## Onde fica

- **No app:** no editor, a aba **Apresentador** do inspetor › **Aparência**, **Posição**, **Forma**, **Tamanho** e **Recortar**.
- **Pelo comando `foca`:** `foca set <gravação> camera.look|camera.position|camera.shape|camera.size|camera.crop|camera.mirror|camera.shrinkWhenZoomed|camera.followFace <valor>`.

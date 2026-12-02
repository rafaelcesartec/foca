---
id: camera-automatica
title: Câmera automática
summary: Quando a tela fica parada e você só está falando, o vídeo passa a mostrar só você. Mexeu no mouse, a tela volta.
group: Cortes e formato
status: disponível
since: 0.2.0
order: 60
---

## A dor

Tem trechos em que paro de mexer no computador para explicar algo olhando para a câmera. A tela parada fica ali, e a minha cara num cantinho. Trocar para a câmera nesses momentos exige assistir tudo e mudar na mão.

## O que faz

O Foca acha os momentos em que a tela ficou parada e mostra só a câmera neles. Quando você volta a mexer, a tela volta.

## Como funciona

- Tela parada é pelo menos 15 segundos sem clique, tecla, mouse andando, imagem mudando nem som do Mac.
- A sua voz não conta: falar para a câmera é justamente quando ela deve aparecer.
- Um toque no mouse de menos de 1 segundo, sem clique nem tecla, não tira a câmera.
- A análise roda sozinha uma vez, ao abrir a gravação, e mostra o andamento.
- Vem ligada nas gravações novas com câmera.
- Um trecho com escolha própria de tela ou câmera ganha da regra. Para mostrar a tela num momento parado, ligue a tela só naquele trecho.
<!-- próxima versão -->
- Cada ponto vira um trecho de verdade na linha do tempo, como se você tivesse cortado ali. Não gostou de um? Clique no trecho com o botão direito e ligue a **Tela** em **Neste trecho**: a câmera automática sai só dali. **Seguir a faixa** a traz de volta.
- Desligar a câmera automática não desfaz os cortes: os trechos ficam e mostram a tela.
<!-- /próxima versão -->
- Limite: só age com a tela e a câmera ligadas na faixa e com o apresentador em **Padrão** ou **Desfoque suave**. Precisa de câmera gravada e dos movimentos do mouse.

## Onde fica

- **No app:** no editor, a aba **Apresentador** do inspetor › **Câmera automática**.
- **Pelo comando `foca`:** `foca auto-camera <gravação> on|off`.

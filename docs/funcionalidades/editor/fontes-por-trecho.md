---
id: fontes-por-trecho
title: Fontes por trecho
summary: Ligue ou desligue a tela, a câmera, o som do Mac ou o microfone no vídeo todo ou só num trecho.
group: Cortes e formato
status: disponível
since: 0.1.0
order: 50
---

## A dor

No começo do vídeo quero aparecer só eu, sem a tela. Num trecho, tocou uma notificação no Mac e o som estragou a explicação. Em programas comuns, isso vira várias faixas, máscaras e cortes para ajustar.

## O que faz

Tela, câmera, som do Mac e microfone são gravados separados, e cada um liga ou desliga na faixa inteira ou só num trecho. O trecho ganha da faixa. O volume da voz e do som do Mac também pode ser só daquele trecho.

## Como funciona

- As opções do trecho aparecem no inspetor no clique duplo nele, no **Return** ou no botão direito › **Opções…**. O botão direito também liga e desliga cada fonte em **Neste trecho**.
- Para o vídeo todo, **Tela** e **Câmera** ficam no topo da aba **Apresentador**, e **Som da tela** e **Microfone** na aba **Som**. Quando há trechos diferentes, a chave diz quantos têm escolha própria, **Mostrar** os escolhe na linha do tempo e **Igualar ao vídeo** os faz seguir o vídeo todo. **Seguir o vídeo**, no painel do trecho e no botão direito, devolve um trecho só.
- A tecla **V** liga e desliga a tela no trecho selecionado.
- Pressione **R** e arraste sobre os trechos. **Ocultar câmera** mantém a tela e o som. Em **…**, também dá para ocultar a tela ou silenciar cada fonte de áudio. Use **⇧ + arraste** para marcar mais de um intervalo.
- Quando a câmera ou a tela é ocultada explicitamente, a imagem dela fica fora do intervalo inclusive nas emendas. A gravação original continua intacta.
- Tela e câmera nunca somem juntas: desligar uma liga a outra.
- Com **Ocultar** ou **Orbe** no Apresentador, a câmera sai do vídeo todo e a chave dela some do topo da aba **Apresentador**. Num trecho, ela ainda liga.
- Um som desligado entra e sai sem estalo.
- Limite: sem câmera gravada, a tela não desliga.

## Onde fica

- **No app:** no editor, as abas **Apresentador** (tela e câmera) e **Som** (som da tela e microfone) para o vídeo todo. No trecho, o clique duplo mostra as opções no inspetor e o botão direito tem **Neste trecho**.
- **Pelo comando `foca`:** `foca source <gravação> screen|camera|system|microphone on|off [início fim…]` e `foca source <gravação> <fonte> track`.

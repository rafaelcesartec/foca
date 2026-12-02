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

- No ícone da faixa **Gravação**, ligue ou desligue **Tela**, **Câmera**, **Som da tela** e **Microfone** para o vídeo todo.
- Clique num trecho (ou botão direito) para as opções **Neste trecho**: as mesmas fontes, o volume e a velocidade só dele. Com vários trechos selecionados, a mudança vale para todos.
<!-- próxima versão -->
- As opções do trecho aparecem no inspetor no clique duplo nele, no **Return** ou no botão direito › **Opções…**. O botão direito também liga e desliga cada fonte em **Neste trecho**.
- Para o vídeo todo, **Tela** e **Câmera** ficam no topo da aba **Apresentador**, e **Som da tela** e **Microfone** na aba **Som**. Quando há trechos diferentes, a chave diz quantos têm escolha própria, **Mostrar** os escolhe na linha do tempo e **Igualar ao vídeo** os faz seguir o vídeo todo. **Seguir o vídeo**, no painel do trecho e no botão direito, devolve um trecho só.
<!-- /próxima versão -->
- A tecla **V** liga e desliga a tela no trecho selecionado.
- Tela desligada com a câmera ligada mostra só você. Câmera desligada mostra só a tela. A troca é um dissolver curto.
- Tela e câmera nunca somem juntas: desligar uma liga a outra.
- Com **Ocultar** ou **Orbe** no Apresentador, a câmera sai do vídeo todo e a chave dela some da faixa. Num trecho, ela ainda liga.
- **Seguir a faixa** devolve o trecho à regra da faixa. Quando há trechos diferentes, o ícone da faixa mostra quantos e oferece **Usar a da faixa em todos**.
- Um som desligado entra e sai sem estalo.
- Limite: sem câmera gravada, a tela não desliga.

## Onde fica

- **No app:** no editor, o ícone da faixa **Gravação** para o vídeo todo, e o clique ou botão direito num trecho para só ele.<!-- próxima versão --> Para o vídeo todo, as abas **Apresentador** (tela e câmera) e **Som** (som da tela e microfone). No trecho, o clique duplo mostra as opções no inspetor e o botão direito tem **Neste trecho**.<!-- /próxima versão -->
- **Pelo comando `foca`:** `foca source <gravação> screen|camera|system|microphone on|off [início fim…]` e `foca source <gravação> <fonte> track`.

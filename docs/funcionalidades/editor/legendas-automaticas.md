---
id: legendas-automaticas
title: Legendas automáticas
summary: O seu Mac escreve a legenda palavra por palavra, sem internet, com a palavra falada em destaque.
group: Teclas, legendas e voz
status: disponível
since: 0.1.0
order: 20
---

## A dor

Metade das pessoas assiste sem som, então o vídeo precisa de legenda. Escrever à mão leva horas, e os serviços de transcrição pedem para subir o vídeo para a nuvem. Depois de cortar o vídeo, a legenda sai do tempo.

## O que faz

O Foca transcreve a sua fala no próprio Mac, palavra por palavra, e coloca a legenda no vídeo. A legenda acompanha os cortes sozinha: a palavra cortada sai da frase. A fala que vem do som do Mac, como um vídeo que você mostra, ganha legenda própria, separada da sua.

## Como funciona

- A legenda vem desligada e o Foca não transcreve nada sozinho: nada de processamento nem arquivo sem você pedir. Clique em **Gerar legendas** na aba **Legenda**, e ela já aparece no vídeo.
- O Foca descobre o idioma da fala. Para escolher, mude o **Idioma da fala** (**Detectar**, **Português**, **Inglês** ou **Espanhol**) antes de gerar. Depois de geradas, o idioma, **Gerar de novo** e a lixeira, que apaga as legendas, ficam no fim da aba.
- Clique em uma frase na faixa para corrigi-la ou use **Corrigir texto…** para revisar todas de uma vez. Arraste as bordas da frase para ajustar o tempo. Clique em um espaço vazio da faixa para adicionar uma frase.
- Clique em uma frase para levar a agulha até ela e ver o texto no inspetor. Para começar a editar, dê um clique duplo ou clique com o botão direito e escolha **Editar texto**. **Corrigir texto…** fica na aba **Legenda**, acima do estilo, e no menu **Vídeo**.
- A chave do topo da aba **Legenda**, ao lado de quantas legendas a gravação tem, mostra ou esconde a legenda no vídeo. Com a legenda escondida, as frases ficam cinza na faixa.
- A faixa **Legendas** tem uma linha só. A frase do som da tela tem o ícone do alto-falante; só quando ela cai ao mesmo tempo que uma do microfone as duas dividem a altura, com o microfone em cima.
- Para separar uma frase, posicione a agulha e escolha **Dividir frase**. Cada parte mantém o tempo das suas palavras. Para unir duas frases, escolha **Juntar com a próxima**. As duas ações ficam no painel da frase e no menu do botão direito.
- Com o cursor no texto da frase, **Tab** vai para a próxima e **⇧Tab** para a anterior, já com o cursor no texto e a agulha junto: revisar todas as frases vira uma passada pelo teclado. As setas **‹ ›** no alto do painel fazem o mesmo.
- Em **Cortar pelo texto…**, apagar palavras da transcrição remove os trechos correspondentes do vídeo.
- Escolha o **Estilo** numa miniatura, que mostra uma frase de exemplo: **Clássica** (letra branca com borda) ou **Caixa** (letra branca numa caixa escura). **Inverter cores** troca as cores: letra preta com borda ou caixa branca.
- Para um estilo seu, clique no **+** (**Criar estilo**). A prévia mostra uma frase enquanto você escolhe a **Fonte** (a do sistema, com ou sem serifa, ou qualquer uma instalada no Mac), o **Peso**, as **Maiúsculas**, a cor da **Letra**, o **Fundo da frase** e o **Destaque da palavra**.
- No **Fundo da frase**, a **Borda** contorna a letra, na cor oposta ou na que você escolher, e a **Caixa** põe a frase num retângulo com a cor e a opacidade que você quiser. No **Destaque da palavra**, a palavra falada muda de **Cor** ou ganha uma **Caixa** própria.
- **Adicionar** aplica o estilo e o guarda depois dos dois fixos, como **Estilo 1**, **Estilo 2**. Eles valem para todas as gravações. Um estilo igual a um fixo não vira peça nova.
- O **×** ao passar o mouse tira um estilo seu da galeria, sem mudar os vídeos que já o usam. Um visual que não está em nenhuma miniatura aparece como **Estilo próprio**. Num estilo seu, a chave **Inverter cores** some.
- Ajuste o **Tamanho**. **Destacar a palavra falada** acende cada palavra na **Cor do destaque**, em qualquer estilo. No 9:16, o destaque já vem ligado.
- Arraste a legenda no vídeo para mudar o lugar dela. **Voltar a legenda para o lugar padrão** desfaz.
- Exporte a legenda num arquivo .srt, com os tempos do vídeo já editado, junto do vídeo ou sozinho.
- **Gerar de novo** troca as correções, mas mantém o estilo. ⌘Z desfaz.
- Limite: exige macOS 26 ou mais recente. A transcrição roda no Mac, sem internet. Na primeira vez, o macOS pode baixar o idioma antes de começar.

## Onde fica

- **No app:** no editor, a aba **Legenda** do inspetor (mostrar, gerar, apagar, estilo, tamanho, destaque e lugar) e a faixa **Legendas**. Corrigir todas as frases e mostrar ou esconder a legenda ficam na aba **Legenda**. O .srt sai em **Exportar** › **Arquivos**.
- **Pelo comando `foca`:** `foca transcript`, `foca caption` (com `split` e `join` para dividir e juntar frases), `foca captions <gravação> on|off|generate|clear|style`, `foca caption-styles` (os estilos guardados), `foca set` nos campos do visual e `foca srt <gravação> export <idioma> <saída.srt>`.

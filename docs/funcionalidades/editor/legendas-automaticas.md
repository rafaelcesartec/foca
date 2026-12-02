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

- Ao abrir uma gravação com microfone, o Foca já transcreve. A legenda fica pronta, mas desligada. Ligue na chave do topo da aba **Legenda**, ao lado de quantas legendas a gravação tem.
- O Foca descobre o idioma da fala. Para escolher, mude o **Idioma da fala** (**Detectar**, **Português**, **Inglês** ou **Espanhol**) e clique em **Gerar legendas**. A lixeira ao lado apaga as legendas.
- Corrija uma frase clicando nela na faixa, ou todas de uma vez em **Editar todas as frases…**. Arraste as bordas de uma frase para mudar o tempo. Um clique num ponto vazio da faixa escreve uma frase nova.
<!-- próxima versão -->
- Um clique na frase leva a agulha até ali e mostra o texto dela no inspetor. O clique duplo ou o botão direito › **Editar texto** já põem o cursor no texto. **Editar todas as frases…** fica na aba **Legenda**, abaixo de **Gerar legendas**, e no menu **Vídeo**.
- A chave do topo da aba **Legenda** mostra ou esconde a legenda no vídeo. Com a legenda escondida, as frases ficam cinza na faixa.
- A faixa **Legendas** tem uma linha só. A frase do som da tela tem o ícone do alto-falante; só quando ela cai ao mesmo tempo que uma do microfone as duas dividem a altura, com o microfone em cima.
<!-- /próxima versão -->
<!-- próxima versão -->
- Frase longa demais? **Dividir na agulha** a parte em duas no ponto da agulha, cada uma com as palavras e o tempo do seu lado. Frase quebrada no meio? **Juntar com a próxima** une as duas. Os dois ficam no painel da frase e no botão direito dela.
- Com o cursor no texto da frase, **Tab** vai para a próxima e **⇧Tab** para a anterior, já com o cursor no texto e a agulha junto: revisar todas as frases vira uma passada pelo teclado. As setas **‹ ›** no alto do painel fazem o mesmo.
<!-- /próxima versão -->
<!-- próxima versão -->
- **Cortar pelo texto…**, logo abaixo, usa a transcrição para cortar o vídeo: apague palavras e o pedaço sai junto.
<!-- /próxima versão -->
- Escolha o **Estilo** numa miniatura, que mostra uma frase de exemplo: **Clássica** (letra branca com borda) ou **Caixa** (letra branca numa caixa escura). **Inverter** troca as cores: letra preta com borda ou caixa branca.
<!-- próxima versão -->
- Para um estilo seu, clique no **+** (**Criar estilo**). A prévia mostra uma frase enquanto você escolhe a **Fonte** (a do sistema, com ou sem serifa, ou qualquer uma instalada no Mac), o **Peso**, as **Maiúsculas**, a cor da **Letra**, o **Fundo da frase** e o **Destaque da palavra**.
- No **Fundo da frase**, a **Borda** contorna a letra, na cor oposta ou na que você escolher, e a **Caixa** põe a frase num retângulo com a cor e a opacidade que você quiser. No **Destaque da palavra**, a palavra falada muda de **Cor** ou ganha uma **Caixa** própria.
- **Adicionar** aplica o estilo e o guarda depois dos dois fixos, como **Estilo 1**, **Estilo 2**. Eles valem para todas as gravações. Um estilo igual a um fixo não vira peça nova.
- O **×** ao passar o mouse tira um estilo seu da galeria, sem mudar os vídeos que já o usam. Um visual que não está em nenhuma miniatura aparece como **Estilo próprio**. Num estilo seu, a chave **Inverter** some.
<!-- /próxima versão -->
- Ajuste o **Tamanho**. **Destacar a palavra falada** acende cada palavra na **Cor do destaque**, em qualquer estilo. No 9:16, o destaque já vem ligado.
- Arraste a legenda no vídeo para mudar o lugar dela. **Voltar a legenda para o lugar padrão** desfaz.
- Exporte a legenda num arquivo .srt, com os tempos do vídeo já editado, junto do vídeo ou sozinho.
- Clicar em **Gerar legendas** de novo troca as correções, mas mantém o estilo. ⌘Z desfaz.
- Limite: exige macOS 26 ou mais recente. A transcrição roda no Mac, sem internet. Na primeira vez, o macOS pode baixar o idioma antes de começar.

## Onde fica

- **No app:** no editor, a aba **Legenda** do inspetor (mostrar, gerar, apagar, estilo, tamanho, destaque e lugar) e a faixa **Legendas**, com o seu ícone à esquerda para corrigir as frases.<!-- próxima versão --> Corrigir todas as frases e mostrar ou esconder a legenda ficam na aba **Legenda**.<!-- /próxima versão --> O .srt sai em **Exportar** › **Arquivos**.
- **Pelo comando `foca`:** `foca transcript`, `foca caption`<!-- próxima versão --> (com `split` e `join` para dividir e juntar frases)<!-- /próxima versão -->, `foca captions <gravação> on|off|generate|clear|style`<!-- próxima versão -->, `foca caption-styles` (os estilos guardados), `foca set` nos campos do visual<!-- /próxima versão --> e `foca srt <gravação> export <idioma> <saída.srt>`.

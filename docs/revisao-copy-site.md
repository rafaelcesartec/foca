# Revisão: copy do site do Foca (foca.rafaelcesar.com)

Feita em 2026-12-02, sobre a versão que está na pasta de trabalho (branch `aurora`, com as mudanças ainda sem commit).
Li o texto em português (`site/i18n/pt-br.json`) e o HTML em inglês de `site/public/`. A nota é da página inicial;
as outras páginas entram na tabela.

**Veredito:** AJUSTAR. Nenhum bloqueio e nota abaixo de 75: as correções cabem no texto atual. A primeira tela deixa
o leitor deduzir o que o Foca é em vez de dizer, a página não mostra nenhum vídeo editado e a versão enxuta vende 3
coisas de um app que tem 34.
**Nota:** 60/100

Sobre o pedido ("é grátis, mas quero vender como uma grande solução"): o tamanho não vem de adjetivo, que o manual da
marca proíbe. Vem de três coisas que o site já tem e não usa: a conta do tempo ("um vídeo de 10 minutos não devia levar
uma hora para editar", hoje só na descrição de compartilhamento), a largura (a página de recursos lista 34 recursos, e
seis das dores dela dizem "preciso de outro programa" ou "de subir o vídeo") e o vídeo do resultado. O "grátis" entra como a última dúvida que cai, não como o
argumento.

## As 3 correções que mais pesam

### 1. Primeira tela: o subtítulo vende um recurso, não o produto (GRAVE)

O título promete pular a edição. O subtítulo deveria dizer o que é e como, e em vez disso fala só da câmera, na
negativa. Quem chega não lê "tela", "Mac" nem "zoom" antes do botão. E o link "Como abrir na primeira vez" planta uma
dúvida antes do clique; o aviso que aparece ao baixar (`baixar.js`) já resolve isso na hora certa.

Título, na régua de `titulos.md` (0 a 12): claro 1, resultado 2, específico 0, para quem 0, lacuna 1, curto 2 = **6**.
Abaixo de 8, então escrevi outros:

| # | Título | Fórmula | Nota |
|---|---|---|---|
| A | Grave a tela. O vídeo já sai editado. | Antes e depois | 10 |
| B | Grave a tela e pule a edição. | o atual, com "a tela" | 8 |
| C | Pare de editar gravação de tela na mão. | Comando negativo | 9 |
| D | Se você grava a tela do Mac, a edição já vem pronta. | Se isso, então | 8 |
| E | Você não precisa editar o que grava. | Permissão | 7 |
| F | Gravador, editor e legendas num app só. | Substituição | 7 |

Vencedor: **A**. Alternativas para testar: **B** (a menor mudança; mantém o lema e a imagem de compartilhamento) e **C**.
Teste do "pagável": zoom, cursor, câmera que desvia, câmera automática e voz limpa já vêm prontos ao parar. Legenda e
corte de silêncio são um clique, e o subtítulo novo diz isso. A legenda automática pede o macOS 26, então a linha miúda
passa a dizer isso também (hoje o topo diz só "macOS 15").

Antes:
> **Grave e pule a edição.**
> Não se preocupe mais com a câmera tampando o que você mostra, nem com trocar entre tela e câmera na mão.
> [Baixar para macOS]
> macOS 15 ou mais recente. Como abrir na primeira vez

Depois:
> **Grave a tela. O vídeo já sai editado.**
> O Foca grava o seu Mac e entrega o vídeo com zoom onde você clica, cursor suave e a câmera fora da frente. Legenda e
> corte de silêncios, num clique.
> [Baixar para macOS]
> Grátis e de código aberto. macOS 15 ou mais recente; a legenda automática pede o macOS 26.

Em inglês (a página `/` abre em inglês):
> **Record your screen. The video comes out edited.**
> Foca records your Mac and hands back the video with zoom where you click, a smooth cursor and your camera out of the
> way. Captions and silence cuts are one click.
> [Download for macOS]
> Free and open source. macOS 15 or newer; automatic captions need macOS 26.

"Grátis" na linha miúda é meia volta do que o diff tirou ("Baixar grátis para macOS"): o botão continua sem ele, e o
título continua vendendo o resultado.

A descrição da página (`home.desc`) precisa do mesmo conserto, porque hoje promete mais do que o app faz sozinho
("edita enquanto você grava: … legendas e cortes nas pausas"; a legenda vem pronta mas desligada, e o corte não é
automático):
> O Foca grava a tela do seu Mac e entrega o vídeo com zoom onde você clica, cursor suave e a câmera fora da frente.
> Corte de silêncios num clique e legenda automática no macOS 26. Grátis e de código aberto.

### 2. Prova: o site que promete "sai editado" não mostra um vídeo editado (GRAVE)

`site/public/video/` não existe. Por isso a seção de antes e depois fica escondida e os três quadros de "Três coisas"
viram só ícone (conferi no servidor local: seção oculta e zero quadros; as estrelas do GitHub também não apareceram ali). A única prova visual é
a captura do editor no topo. Isso não se resolve com texto: faltam cinco gravações reais (lista em "Para preencher").

Quando os vídeos existirem, o texto da seção também muda, porque "sem você abrir o editor" não é verdade (ao parar, o
vídeo abre no editor) e o título repetiria o H1 novo:

Antes:
> **Grave como sempre. Ele sai editado.**
> À esquerda, a gravação como saiu da tela. À direita, o que o Foca exporta, sem você abrir o editor.

Depois:
> **O mesmo vídeo, antes e depois.**
> À esquerda, a gravação como saiu da tela. À direita, o que o Foca entrega quando você para de gravar, sem nenhum
> ajuste.

A legenda nova só vale se o `depois.mp4` for a saída sem retoque: sem legenda ligada e sem silêncio cortado à mão.

### 3. A página ficou pequena para o tamanho do app (GRAVE)

O diff cortou a seção da dor, cinco dos oito recursos e duas perguntas. Ficou limpa, mas quem lê só a inicial acha que
o Foca dá zoom, legenda e mexe na câmera. Não aparece teclas na tela, vertical com o rosto no quadro, GIF que cabe em
10 MB, fundos, voz limpa nem gravação recuperada. Duas seções curtas devolvem o tamanho sem devolver o texto longo.

**a) A dor, em duas linhas, logo abaixo do topo.** É uma volta parcial de `home.pain`, com a frase que hoje está
escondida em `home.ogdesc`:
> **Um vídeo de 10 minutos não devia levar uma hora para editar.**
> Assistir tudo de novo, marcar cada clique para dar zoom, cortar as pausas, achar onde o seu rosto tampou o botão. O
> Foca anota tudo isso enquanto você grava. Um editor comum só recebe a imagem, e o trabalho sobra para você.

A última frase é a volta do melhor argumento que o diff apagou (`home.how.lead` e a pergunta "Por que não usar o
editor que eu já tenho?"): é a única que explica por que este e não outro.

**b) A largura, depois de "Três coisas".** Seção nova, toda tirada das dores da página de recursos:
> **Gravar, editar, legendar e dar acabamento. Um app só.**
> - **Gravar.** Tela ou janela, câmera, microfone e som do Mac, cada um gravado separado.
> - **Editar.** O que você gravou, com cortes, velocidade, transições e música numa linha do tempo que já abre preenchida.
> - **Legendar.** O Mac escreve palavra por palavra, sem subir o vídeo para lugar nenhum (no macOS 26).
> - **Dar acabamento.** Fundos, margem e sombra, e o mesmo vídeo em 16:9, 1:1, 4:5 e 9:16, até 4K ou em GIF de até 10 MB.
>
> [Todos os recursos]

Não escrevi "no lugar de quatro programas": o Foca edita só o que ele gravou e não importa outros vídeos, então a
troca completa seria exagero.

E o título de "Três coisas" deixa de prometer o que o segundo item não cumpre sozinho (silêncio é um clique):

Antes: "Três coisas que ele faz sozinho."
Depois: "Três edições que você não faz mais na mão."

## Seção por seção

### Página inicial

| Seção | O que funciona | Problema | Correção |
|---|---|---|---|
| Topo | Título curto, um botão só, captura real do editor | GRAVE: ver correção 1 | Ver correção 1 |
| Antes e depois | A ideia certa: mostrar o resultado | GRAVE: escondida, sem os vídeos; "sem você abrir o editor" não é verdade | Ver correção 2 |
| Três coisas | A abertura explica o mecanismo ("anota por onde o mouse andou…") | GRAVE: sem os clipes viram ícones; "sozinho" não vale para os silêncios; o cartão da legenda não avisa que ela pede o macOS 26 | Título novo (correção 3), os três clipes e "(no macOS 26)" no fim do cartão da legenda |
| Com sua IA | Os pares "o que você diz" e o comando são a melhor prova da página | GRAVE: o título vende economia de token, não o resultado; "mais rápido e com bem menos tokens" não tem medição | Título: "Diga o que quer cortar. A sua IA edita." Texto: termine em "…usam as ferramentas prontas do Foca em vez de escrever código de vídeo." Se medir, o número vira o título: "{{N}} vezes menos tokens que editar com código" |
| Privacidade | "O que você grava fica no seu Mac." é concreto e curto | MENOR: "sem nuvem" é absoluto ao lado da seção de IA; a ressalva saiu do texto e ficou só no FAQ | Acrescente: "Só sai o que você mesmo mandar para a sua IA." (volta parcial) |
| Aberto de verdade | Comando real de compilar; pede doação sem pressão | MENOR: "Swift nativo, sem nenhuma dependência" é característica | "Swift nativo, sem nenhuma dependência: dá para ler o código inteiro." |
| Perguntas | O passo a passo do "Abrir Mesmo Assim", com imagens, trata a maior trava | GRAVE: saíram as duas dúvidas de quem não é editor; falta dizer por que é seguro abrir | Voltam "Preciso saber editar vídeo?" e "Por que não usar o editor que eu já tenho?" (texto antigo serve). Em "Quanto custa?", troque para "Se é grátis, qual é a pegadinha?": "Nenhuma. Código aberto, licença MIT, sem conta, sem período de teste e sem versão paga. As doações pagam a conta de desenvolvedor da Apple, e doar é opcional." No porquê do aviso: "O Foca ainda não paga a notarização da Apple. O código é aberto e cada versão sai com {{o que é conferido: SHA-256? assinatura?}}." |
| Chamada final | Verbo e ação clara | MENOR: não repete a promessa | "O próximo vídeo já pode sair editado." + botão + "Grátis e de código aberto. macOS 15 ou mais recente, Apple Silicon e Intel." |
| Rodapé e título da aba | O lema fecha a página | MENOR | Se o H1 mudar para A, o lema "Grave e pule a edição." pode ficar no rodapé e na aba |

### Outras páginas

| Página | O que funciona | Problema | Correção |
|---|---|---|---|
| Recursos | Cada recurso abre com a dor na voz de quem grava. É a melhor copy do site | GRAVE: a página termina sem botão de baixar (nenhum `.btn`, nenhum `.dmg`); o link "veja o FAQ" aponta para `/#install`, que não existe mais (o id é `abrir`), nos 5 idiomas e no HTML | Botão "Baixar para macOS" no fim e link para `/#abrir` |
| Recursos, resumos | A maioria diz o ganho | MENOR: alguns são lista de especificação | Exportação em MP4: "Poucas escolhas claras, o peso do arquivo antes de começar, de 720p a 4K." Margem, cantos e sombra: "A gravação flutua sobre o fundo, com cantos e sombra, como num vídeo de lançamento." |
| Recursos, "Com a sua IA" | Honesto sobre não ter IA própria | MENOR: abre pela negativa | "O seu agente edita por você pelo comando `foca`: corta, legenda, muda o visual e exporta. O Foca não tem IA própria, e você confere cada mudança no editor." |
| Novidades | Texto para quem usa, sem jargão | GRAVE: as versões 0.2.0 a 0.2.5 falam em "Entre com o Google", "acesso antecipado é grátis", "avisamos antes de o período grátis acabar", "planos anuais" e "até 7 dias sem internet". Nada depois diz que isso acabou. Quem lê desconfia do "sem conta" e do "grátis" da inicial | Uma entrada no topo: "**Grátis, aberto e sem conta.** O Foca agora é de código aberto, com a licença MIT. O login saiu: não há conta, plano nem prazo sem internet." na versão {{em que o login saiu}} |
| Download | "A certa se você estiver em dúvida" decide por quem lê | MENOR: vírgula sobrando em "com gravações, e permissões separadas" (em inglês também: "with recordings, and permissions kept apart") | "com gravações e permissões separadas" |
| Privacidade | Curta, específica, com o resumo no topo | Nada a mudar | Manter |
| 404 | Direta | MENOR: sem `data-i18n`, aparece em inglês em qualquer idioma | Chaves `404.*` nos 5 idiomas |

## Notas (página inicial)

| Dimensão | Peso | Nota | Pontos | Por quê |
|---|---|---|---|---|
| Primeira tela | 25 | 6 | 15,0 | Diz "grave" e mostra o editor, mas não diz "tela", para quem, nem o que vem pronto |
| Título | 15 | 6 | 9,0 | Curto e com resultado; sem objeto, sem cena, sem público |
| Proposta de valor | 15 | 6 | 9,0 | O mecanismo existe ("anota enquanto você grava"), mas está numa abertura de seção e perdeu o contraste com o editor comum |
| Prova | 15 | 3 | 4,5 | Só a captura do editor e o código aberto. Nenhum vídeo, número ou depoimento |
| CTA | 10 | 8 | 8,0 | Um botão claro, repetido no fim. Falta o ganho ao lado dele |
| Objeções | 10 | 6 | 6,0 | O "Abrir Mesmo Assim" é muito bem tratado; saíram as dúvidas de quem não edita |
| Clareza e voz | 10 | 8 | 8,0 | Frases curtas, "você", sem enfeite. Segue o manual da marca |
| **Total** | 100 | | **59,5** | |

## Manter

- A voz: frases curtas, verbo simples, nenhuma palavra de enfeite. Não troque por texto "de vendas".
- As dores em primeira pessoa da página de recursos ("no celular ninguém enxerga o botão que eu cliquei").
- Os pares da seção de IA (o que você diz e o comando que roda).
- O passo a passo do "Abrir Mesmo Assim" com as duas imagens, e o aviso que aparece na hora do download.

## Para preencher

- `{{vídeos}}`: `antes.mp4`, `depois.mp4`, `zoom.mp4`, `legendas.mp4`, `camera.mp4` em `site/public/video/`, gravações
  reais do Foca. É o que mais sobe a nota.
- `{{versão em que o login saiu}}`: para a entrada nova das Novidades.
- `{{o que é conferido em cada versão}}`: hoje o texto diz "assinada e conferida" sem dizer como.
- "Sem versão paga", na resposta nova do FAQ: confirme antes de publicar. Se houver plano de cobrar algo no futuro,
  tire essa parte.
- `{{N}} vezes menos tokens`: só se houver medição de uma mesma edição com e sem o comando `foca`.
- `{{para quem}}`: se confirmar o público, cabe no fim do subtítulo: "Feito para tutorial, demo e aula." Tirei isso das
  dores da página de recursos; não é dado.
- `{{prova social}}`: estrelas do GitHub (o site só mostra quando há alguma), número de downloads, um vídeo publicado por
  alguém que usou.

## Não deu pra checar

- O público real e de onde vem o tráfego. Sem isso, a escolha entre os títulos A, B e C é palpite informado.
- Se o `Foca.dmg` que o site entrega hoje já vem sem login. O código-fonte não tem login; o arquivo publicado eu não abri.
- Espanhol, francês e chinês: li só o português e o inglês.
- A primeira tela no celular eu vi no servidor local (375 px), em português. Título, subtítulo, botão e a captura do
  editor cabem na primeira tela.

## Aplicado em 2026-12-02

Nos 5 idiomas, no commit `9c490b4`: o topo (título A, subtítulo, linha miúda, descrição), a seção da dor, o antes e depois, o
título de "Três coisas" e o aviso do macOS 26, a seção "Um app só", a seção de IA, privacidade, o FAQ (pegadinha e as
duas perguntas que voltaram), a chamada final, os dois resumos e a abertura de IA em Recursos, o link `/#abrir`, o
botão de baixar no fim de Recursos e a vírgula em Download.

Ficou de fora, por depender de você:

- Os cinco vídeos.
- O porquê do aviso "Abrir Mesmo Assim": falta dizer o que é conferido em cada versão.
- "Sem versão paga" não entrou no FAQ.
- O 404 traduzido: o middleware devolve o 404 sem traduzir, então é mudança de código, não de texto.

A contradição das Novidades foi resolvida depois, pela entrada da 0.4.0 ("Grátis e de código aberto", sem conta e sem
login).

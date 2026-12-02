# Linha do tempo: pesquisa de mercado, régua de excelência e plano

Pesquisa de 1 de dezembro de 2026, pedida pelo dono com uma condição: ser **independente do gosto dele** (ele gosta do
estilo minimalista das timelines de celular) e seguir a evidência. A meta: uma timeline que um editor experiente
reconheça como uma das melhores em que já mexeu.

Este arquivo é a régua contra a qual cada rodada de melhoria é criticada. Quem critica ou implementa lê daqui.

**Força da evidência**, marcada em cada ponto: **[L]** página lida pelo pesquisador · **[T]** só trecho de busca ·
**[M]** memória do modelo, não confirmada · **[I]** inferência nossa sobre a evidência.

**Buracos da pesquisa (não esconda):** o Reddit e o X não retornaram nada; as páginas de ajuda da Adobe responderam 403;
ninguém viu capturas de tela dos concorrentes (os vereditos de "limpo" e "poluído" são leitura de documentação); as
opiniões de editores sobre Final Cut e Resolve são quase todas de 2011 a 2022; InShot, VN, Splice, Detail e ScreenFlow
ficaram sem dados. Antes de copiar um padrão do Screen Studio 4.0 ou do Cap 0.6, vale abrir o app.

## 1. A régua: doze princípios

1. **Layout mínimo, interação explícita.** O que dá certo no celular é a economia de lugar (uma faixa principal, faixas
   que só aparecem com conteúdo, altura que se ajusta). O jeito de mexer do celular (ferramenta escondida atrás de toque,
   ícone sem nome, agulha parada) não passa para o desktop. O CapCut desktop manteve o modelo das faixas e trocou os
   gestos por clique, teclado, faixas à mostra e chaves para desligar o automático [L, capcutguide e Filmora]. A IMG.LY,
   que fez um editor móvel: "o que não se vê, não se lembra" [L]. A NN/g: poucos ícones são universais, o nome deve
   ficar visível, e depender de passar o mouse custa interação [T]. Estudo citado pela Smashing (2016, antigo): 88% de
   acerto em ícone com nome, 60% sem nome [T].
2. **Toda ação tem três caminhos: na tela, no menu e no teclado.** Sem teclado o editor experiente fica lento (crítica
   da OWC ao Final Cut para iPad [L]). Botão direito abre um menu de contexto com as ações do item [M: padrão dos três
   editores profissionais].
3. **Um clique faz uma coisa, e a mesma em toda faixa.** Hoje no Foca o clique num trecho abre um balão, e como os
   trechos cobrem a faixa Gravação inteira não dá para só levar a agulha; com o balão aberto a prévia ao passar o mouse
   para [código]. Ressalva: no Screen Studio, clicar num bloco de zoom abre o nível e o tipo dele [L, guia], então
   "clique abre opções" é aceitável em item pequeno de efeito; o problema firme é a faixa Gravação.
4. **Estado à vista, controle no contexto.** "Limpo" é esconder o controle até o contexto pedir (Final Cut sem cabeçalho
   de faixa; o painel Properties do Premiere 25 que mostra só o que vale para a seleção [T]); "poluído" são chaves
   sempre à mostra em cada faixa (Premiere) [I]. Mas o estado (mudo, velocidade, escolha própria) tem que aparecer sem
   passar o mouse.
5. **Cortar é o gesto principal: apagar um intervalo em um passo.** Tella: arrastar sobre a onda ou as palavras e
   apertar Delete; Shift soma vários intervalos; X ou ⌘B divide, e com intervalo corta nas duas pontas [L]. Nos
   profissionais, I e O marcam entrada e saída (3/3) [L/M]. No Foca isso só existe pelo comando (`foca cut`).
6. **Apagar fecha o buraco.** Numa faixa só, buraco é tela preta. Final Cut: Delete fecha, ⇧Delete deixa [L]. Zoom e
   legenda ficam presos ao tempo da fala, não andam sozinhos [I]. O Foca já faz assim.
7. **A voz se vê.** Forma de onda sob o vídeo é consenso nos profissionais (3/3) e no gênero (Tella, Cap, Camtasia)
   [L/T]. O Foca só desenha a onda da música; a da voz e do som da gravação não existe [código].
8. **Retorno visual em todo gesto.** Linha do ímã sempre que gruda; tempo à vista ao arrastar; borda vermelha quando
   acaba a mídia (Final Cut [L], Resolve [T]); quadro antes e depois ao aparar (Final Cut 12.3 [L]); uma série de
   empurrões vira um passo só de desfazer (queixa dos usuários do Premiere [L]).
9. **Corte sem perda e limpeza revisável.** Tella esconde o corte, mostra esmaecido com "Show cuts" e restaura um a um
   por um alfinete [L]. Descript separa "ignorar" de "apagar", e os usuários reclamam de não desfazer uma remoção por
   vez [L]. Kapwing marca em vermelho os silêncios que vai cortar, clicáveis um a um, mas numa janela à parte [L].
   **Ninguém junta as duas coisas na própria timeline**: é a lacuna do mercado [I].
10. **Editar pelo texto virou expectativa do gênero.** Apagar palavra corta o vídeo em Descript, Tella, Riverside,
    Loom, Cap e Screen Studio 4.0 [L/T], e no Premiere e no Resolve entre os profissionais [T]. Aviso dos próprios
    usuários: a detecção corta pausa boa e fim de palavra; nunca apagar em massa sem revisão [T/L].
11. **Atalhos que o editor espera.** Consenso de verdade: J K L, I e O, M (marcador), ↑ e ↓ (corte anterior e próximo),
    ⌘+ e ⌘−, ⌘B (ou ⌘K), aparar até a agulha (Q e W no Premiere, ⌥[ e ⌥] no Final Cut), empurrar por quadro (`,` e `.`)
    [L/M]. Apagar e o ímã mudam de tecla entre os três. O Foca já tem ⌘B, N, S, ⇧Z, ⌘= e ⌘−, J K L, ↑ ↓, Q e W; faltam
    I e O, copiar/colar/recortar item, empurrar item por quadro, ⌥ + arrastar para copiar, e ⇧ + clique estendendo.
12. **Não se perder em gravação longa, e continuar leve.** Visão geral do vídeo inteiro (a lição da Cut page do Resolve
    [M/T]); a timeline acompanha a agulha tocando, como opção (Final Cut 10.7 [L]); agulha fixa no centro só como modo,
    nunca como único jeito [L]. Cap e Descript falharam publicamente em desempenho com gravação longa e muitos cortes [L].

13. **Lê de relance nos dois temas.** Acrescentado pela primeira crítica (medido nos pixels das imagens da timeline de
    1/12/2026): texto sobre bloco a pelo menos 4,5:1 e item escolhido a pelo menos 3:1 do vizinho, no claro e no escuro.
    Hoje o texto da frase mede 1,25:1 e o "1,5×" do zoom 2,2:1 no tema claro, porque texto e contorno são brancos fixos
    sobre cor com opacidade. Na gravação de 8 minutos ajustada à janela, o item escolhido tem que se achar em 2 segundos.
    Nenhum ícone com dois sentidos na mesma janela.

## 2. O que não copiar

- Cabeçalhos de faixa com alvo, trava, sync lock e patching; ferramentas por modo (V, B, N, Y, U); source tape, inserir
  e sobrescrever, auditions, multicâmera, papéis e storylines: tudo pressupõe um acervo de clipes, e o Foca edita uma
  gravação só [I sobre L].
- Duas timelines editáveis; Boring Detector (ridicularizado [T]); prévia ao passar o mouse ligada sem opção de desligar
  (a própria Apple ensina a desligar [T]); barra de ferramentas embaixo como único caminho; arrastar a faixa para mexer
  na agulha (briga com selecionar e arrastar o trecho) [I].
- Muitas faixas somadas a cada versão (Cap: clipe, zoom, cena, legenda, teclado, áudio, estilo, formas, transições) [L].

## 3. Onde o Foca já está à frente

- A música acompanha os cortes: é a reclamação número um dos usuários do Screen Studio [L, hub].
- Faixa vazia some; aparar cresce de volta sobre o que foi cortado; todo gesto tem desfazer com nome.
- Tudo que a interface faz tem comando `foca`.
- A prévia dos silêncios antes de cortar (painel Silêncios) já é o primeiro passo do princípio 9.

## 4. Diagnóstico da timeline atual (do código, em 1/12/2026)

Anatomia: barra de controles de 38 pt, régua de 20 pt, coluna de ícones de 40 pt, faixas Gravação (44 pt), Zoom do
mouse (28), Legendas (28), Áudio (28 cada) e a linha de adicionar (36). Arquivos: `Sources/Foca/Editor/EditorTimeline.swift`,
`ClipsTrack.swift`, `ZoomTrack.swift`, `CaptionTrack.swift`, `MediaTrack.swift`, `AddTrackRow.swift`,
`EditorItemOptions.swift`, `SeamTransitionOptions.swift`, `TransportBar.swift`, `Playhead.swift`, `EditorSelection.swift`,
`EditOperations.swift`, `EditorShortcut.swift`, `EditorCommands.swift`.

Contra a régua:

| Princípio | Onde falha hoje |
|---|---|
| 1, 4 | Os ícones à esquerda das faixas não têm nome e escondem velocidade, volumes, remover ruído e as chaves de tela, câmera e sons. A única pista é um tooltip. O ícone de Áudio tem a mesma cara e não faz nada. O estado (mudo, velocidade) não aparece no cabeçalho. |
| 2 | Botão direito abre o mesmo balão do clique: não há menu de contexto. A transição só existe pelo botão da emenda, que só aparece com o mouse num vizinho e, com a timeline afastada, vira um ponto. Mudar a ordem dos trechos, mover áudio entre faixas e o fade pelas bolinhas só se descobrem por texto de ajuda. |
| 3 | Todo clique num item abre um balão. Clique no trecho leva a agulha ao ponto; na frase, ao começo dela; no zoom e no áudio não mexe na agulha. Alças aparecem por uma regra diferente em cada faixa. Distância mínima do arrasto: 4, 2, 1 ou 0 pt conforme o item. ⌘B com zoom ou frase escolhido corta o trecho da gravação. Falhas: umas dão beep, outras aviso, outras nada. |
| 5 | Não existe apagar intervalo, nem I e O, nem seleção arrastando. |
| 7 | Não existe forma de onda da voz nem do som da gravação. |
| 8 | A guia do ímã não aparece ao arrastar a agulha ou a régua nem ao mudar a ordem; não há tempo à vista ao mudar a ordem; nunca se vê a posição de início de um item; não há limite de mídia em vermelho. |
| 9 | Os cortes não ficam à vista nem se restauram um a um (só aparando a borda de volta). |
| 10 | Não existe editar pelo texto (há a folha "Editar todas as frases…", que só corrige o texto). |
| 11 | Faltam I e O, copiar/colar/recortar item, empurrar item por quadro, ⌥ + arrastar, e ⇧ + clique estende em vez de alternar. |
| 12 | Não há visão geral nem marcadores; desempenho em gravação longa não medido. |
| nomes | "Cursor" quer dizer a agulha em uns textos e o mouse em outros; o mesmo botão é "Adicionar zoom do mouse" no tooltip e "Adicionar zoom no cursor" no menu; texto velho no balão do zoom ("Clique com o botão direito…"). Controles desligados em vez de escondidos (Apagar com 1 trecho, Dividir no cursor, Limpar zoom, Editar todas as frases). |

Limites conhecidos no código (`// shortcut:`): borda ou zoom que salta ao passar por uma junção com trechos fora de
ordem (`ZoomTrack.swift`, `CaptionTrack.swift`); frase de trecho duplicado aparece uma vez; número fixo de miniaturas.

## 5. Decisões antigas que a evidência manda rever

- **"O que é de um item se edita no próprio item, com um balão ao clicar."** Fica, mas o balão deixa de abrir em todo
  clique na faixa Gravação: lá o clique escolhe o trecho e leva a agulha, e as opções vêm por um caminho explícito.
- **"O ícone à esquerda vale para a faixa inteira."** A regra de quem ganha (trecho, depois faixa, depois regra global)
  fica; o que muda é a porta: cabeçalho com nome e estado à vista, no lugar de um ícone mudo.

## 5b. Onde cada ajuste mora no mercado (pesquisa conferida na web, 1/12/2026)

"Pares" são os gravadores de tela (Screen Studio, Cap, Tella, CleanShot); "clássicos" são CapCut, Final Cut, Descript,
Camtasia, Resolve e iMovie. O que não foi conferido: a Cut page do Resolve, o cabeçalho de faixa de Screen Studio, Tella,
CleanShot e iMovie; o código lido do Cap é o porte novo, que pode diferir do app publicado.

- **Ícone no cabeçalho da faixa que abre um balão: 0 de 6** produtos com evidência. Quando o cabeçalho tem controle
  (Camtasia, CapCut, Resolve [T]), ele age no clique: olho, mudo, trava, solo. O Cap tem só ícone e nome, sem clique [L].
- **Balão sobre o item no clique simples: 0 de 10.**
- **Ajustes do item escolhido:** num painel lateral que muda com a seleção em 8 produtos (os 6 clássicos, mais Screen
  Studio e Tella no zoom e o Cap nos trechos que não são clipe) [L/T]. Clicar num zoom abre os ajustes dele "no lado
  direito do editor" no Screen Studio [L, guia manual-zoom], no painel Effect do Tella [L] e na barra lateral do Cap [L].
- **Velocidade e volume do clipe:** botão direito nos pares (Screen Studio "Set speed" e "Set volume" [L], Cap [L],
  Tella para mudo [T], Camtasia "Clip Speed" [T]); painel da seleção nos clássicos.
- **Som (fontes, volumes, remover ruído):** os 4 pares têm aba ou painel de áudio lateral, valendo para o vídeo todo
  (Tella com a exceção "desligar só neste clipe" [L]); os clássicos aplicam por clipe no painel da seleção.
- **Fade do som:** alças no canto do próprio clipe (Final Cut, iMovie, Camtasia [T/L]); não confirmado nos pares.
- **Zoom de todos:** nível padrão e gerar numa seção lateral (CleanShot "Apply Zoom Level to All" [L], Tella Generate
  [L]); "Reset all zooms" no ⋯ da barra da timeline do Tella [L].
- **Texto da legenda:** um botão no painel de legendas abre o editor (Screen Studio "Edit transcript" [L], Cap [L],
  Tella [L]); duplo clique na frase edita (Final Cut, CapCut [T]).

Fontes principais: screen.studio/guide (set-volume, speeding-up-the-video, adding-editing-zooms, manual-zoom, captions),
tella.com/help/editing (add-a-zoom, edit-a-video) e tella.com/docs (studio-voice-audio-enhancement), cap.so/changelog e
github.com/CapSoftware/Cap, support.apple.com/guide/final-cut-pro e /guide/imovie, help.descript.com,
techsmith.com/learn/tutorials/camtasia.

**O que isso decide para o Foca:**
1. O balão do ícone da faixa sai: nenhum produto faz assim.
2. As opções do item escolhido passam a aparecer no inspetor, que muda com a seleção (o padrão de 8 produtos), e as
   ações rápidas (dividir, duplicar, velocidade, apagar) ficam no botão direito. Isso revê a decisão "o inspetor é só do
   projeto inteiro": sem nada escolhido ele continua sendo do projeto; com um item escolhido, mostra o item.
3. Uma aba Som no inspetor recebe som da tela, microfone, os volumes, remover ruído e a entrada e saída suave.
4. O zoom ganha casa no inspetor: ampliação padrão e gerar de novo; "limpar todos" numa ação da barra ou do menu.
5. "Editar todas as frases…" vai para a aba Legenda.

## 5c. O que o dono disse no meio do caminho e a segunda crítica (1/12/2026)

O dono: prioridade a funcionalidades úteis de verdade, depois UX, depois UI; o Foca é para ser intuitivo e visualmente
explicativo, "quase como um editor de vídeo para celular"; as abas do inspetor (Cena, Cursor, Teclas, Apresentador,
Legenda, Silêncios) estão como ele quer e não se mexe nelas; o que incomoda é não achar as funções da linha do tempo. O
exemplo dele: não sabia que existia "cortar já apagando a parte da frente ou de trás" (eram só os atalhos Q e W).

A segunda crítica olhou o inspetor que muda com a seleção. Adotado: o painel do item ganha seta de voltar e título com
número e tempo ("Zoom 3 de 48 · 0:24.1 a 0:27.0"); vários itens escolhidos mostram estado misto e agem em todos; o
trecho escolhido aparece numa faixa fina no topo do inspetor, com a porta para as opções dele; as exceções ganham uma
redação só e um botão que escolhe os trechos; o zoom ganha "Ampliação própria" e o foco com volta; frases com anterior,
próxima, dividir e juntar; velocidades 1,25× e 1,5×; transição também no painel do trecho e no menu; apagar antes e
depois da agulha como botões na barra. Recusado, porque o dono quer as abas como estão: renomear Silêncios para Ritmo e
reordenar as abas. Em aberto: atalhos ⌥⌘1…8 para as abas; a contagem de frases que conta as de trechos cortados.

## 5d. Terceira crítica: as rodadas 1 e 2 contra a régua (1/12/2026)

| Princípio | Situação depois das rodadas 1 e 2 |
|---|---|
| 1 Layout mínimo, interação explícita | Em parte: as faixas têm nome e a faixa vazia some; a barra só tem ícones e o gesto do intervalo não tinha pista. |
| 2 Três caminhos | Em parte: botão direito em todo item e no intervalo; o menu Vídeo ainda não espelhava tudo, e os menus não mostravam os atalhos. |
| 3 Um clique, uma coisa | Em parte: o clique escolhe e leva a agulha em toda faixa; o painel abre no clique para zoom, frase e áudio, e não para o trecho (decisão mantida); ⌘B com frase escolhida cortava o vídeo. |
| 4 Estado à vista | Atende, faltando mudo e volume por trecho à vista. |
| 5 Cortar um intervalo em um passo | Atende, com atrito: as alças de aparar e o botão da emenda ficavam por cima da banda da onda. |
| 6 Apagar fecha o buraco | Atende. |
| 7 A voz se vê | Em parte: na gravação longa ajustada à janela a onda vira um código de barras e as pausas não aparecem. |
| 8 Retorno em todo gesto | Em parte: falta o tempo ao aparar um trecho, o começo do item ao arrastar e a borda vermelha no fim da mídia. |
| 9 Corte revisável | Em andamento (rodada 3). |
| 10 Editar pelo texto | Em andamento (rodada 4). |
| 11 Atalhos | Em parte: I, O e X entraram e ⇧ + clique estende; faltam ⌘C, ⌘X e ⌘V, ⌘D fora de trecho, empurrar com `,` e `.`, ⌥ + arrastar e M. |
| 12 Gravação longa | Não atende: sem visão geral nem marcadores. |
| 13 Lê de relance | Em parte: blocos e contornos passam; o intervalo quase sumia no escuro e o item escolhido no vídeo de 8 min não se acha em 2 s. |

**Fila que a crítica deixou, na ordem dela** (o que já entrou está riscado no texto das rodadas abaixo; o resto é a próxima sessão):
1. A onda mostra as pausas: normalizar pelo pico da gravação e pintar o que fica abaixo do limiar do Silêncios.
2. A banda livre: alças e emenda fora da banda da onda; o clique dentro do intervalo só leva a agulha.
3. Tesoura e lixeira entendem o intervalo e a seleção, com uma regra só nos três caminhos.
4. Tocar só o intervalo com uma tecla, para conferir antes de apagar.
5. Copiar, colar, duplicar qualquer item e empurrar com `,` e `.`.
6. Ampliar a linha do tempo até a seleção ou o intervalo.
7. Os menus ensinam os atalhos e o menu Vídeo fica completo.
8. Somar intervalos com ⇧ e apagar todos de uma vez.
9. Visão geral e marcadores (M) na gravação longa.
10. Barra em grupos e ícones sem dois sentidos.

O "pronto quando" que continua sem medir: três pessoas que nunca abriram o Foca acharem, sem dica, o remover ruído, a velocidade de um trecho e a transição.

## 6. Plano em rodadas

Cada rodada: implementar, desenhar a timeline em imagem com gravações reais (uma curta e uma de 8 minutos, janela larga
e estreita, tema claro e escuro, um item de cada tipo escolhido), e passar por um crítico independente que compara com
esta régua. Cada rodada leva junto o comando `foca`, as traduções, os docs marcados como próxima versão e os testes.

1. **Clareza e consistência**, em dois lotes (a ordem veio da primeira crítica: o modelo de clique antes dos textos,
   porque os textos de ajuda dependem dele).
   - **Lote A, o gesto:** (1) clique simples escolhe o item e leva a agulha ao ponto clicado, igual em toda faixa; o
     balão de opções abre no duplo clique, no Return e por "Opções…" no botão direito; arrasto a partir de 3 pt em todo
     item; o clique na frase não espera o duplo clique. (2) Menu de botão direito nativo por tipo de item, espelhado no
     menu Vídeo (com Gerar e Limpar zooms, Transição, Velocidade, Editar todas as frases). (3) "Agulha" em todo texto;
     os textos de ajuda reescritos para o clique novo; esconder em vez de desligar; um retorno de falha só. (4) A linha
     do ímã também ao arrastar a régua e a agulha; o tempo à vista ao arrastar a agulha e ao mudar a ordem. (5) Contraste
     e seleção do princípio 13. (6) Ícones sem dois sentidos: o adicionar zoom sem a seta do mouse, as miniaturas no
     menu Visualização, o rótulo do zoom só quando difere da faixa. (7) Legendas numa pista só. (8) Limpeza: a linha de
     adicionar áudio só ao arrastar um arquivo, as alças das pontas só ao passar o mouse ou com o trecho escolhido, a
     duração que some quando não cabe, o rótulo da régua sob a cabeça da agulha.
   - **Lote B, a porta dos ajustes** (desenho fechado pela pesquisa da seção 5b): o cabeçalho da faixa mostra o nome e,
     no máximo, chaves que agem no clique (o olho na Legenda, mudo no Áudio), sem balão; o inspetor passa a mostrar as
     opções do item escolhido; a aba Som recebe as fontes de som, os volumes, remover ruído e as entradas e saídas
     suaves; o zoom ganha casa no inspetor; "Editar todas as frases…" vai para a aba Legenda.
   *Pronto quando:* dá para levar a agulha clicando na gravação sem abrir nada; toda ação de item existe no botão
   direito e no menu; cada cabeçalho de faixa mostra nome e estado; o mesmo gesto faz o mesmo em toda faixa; as medidas
   do princípio 13 passam nas 20 imagens; e três pessoas que nunca abriram o Foca acham, sem dica, o remover ruído, a
   velocidade de um trecho e a transição.
   A crítica recusou a ressalva do Screen Studio no princípio 3 (lá as opções do zoom abririam num painel lateral, não
   num balão sobre a timeline [M, não confirmado]): fica o mesmo gesto em toda faixa.
2. **Cortar mais rápido.** O desenho:
   - **A voz se vê:** cada trecho da faixa Gravação mostra, na parte de baixo, a forma de onda da voz (do microfone; sem
     ele, do som da tela), com as miniaturas em cima. Silêncio é linha reta.
   - **Intervalo:** arrastar na banda da onda marca um intervalo (o ponteiro muda ali; arrastar nas miniaturas continua
     mudando a ordem do trecho); I e O marcam o começo e o fim na agulha, e X marca o trecho sob ela. O intervalo aparece
     como uma faixa de destaque atravessando a régua e as faixas, com alças para ajustar (com ímã) e a duração à vista.
     Com um intervalo marcado: Delete apaga e fecha o buraco; uma barrinha de ações presa ao intervalo, na régua, oferece
     Apagar, Manter só isto, Velocidade e Zoom aqui; o botão direito oferece as mesmas; Esc limpa; com Repetir ligado,
     a reprodução fica dentro dele. Intervalo e seleção de item não convivem: um limpa o outro.
   - **Copiar, colar, duplicar e empurrar:** ⌘C, ⌘X e ⌘V em zoom, frase e áudio (cola na agulha); ⌘D duplica qualquer
     item escolhido; ⌥ + arrastar copia; `,` e `.` empurram o item escolhido um quadro (com ⇧, dez), e uma série de
     empurrões vira um passo só de desfazer.
   - **Retorno:** o começo e a duração à vista ao arrastar qualquer item; a borda vermelha quando o aparo chega ao fim da
     mídia gravada.
   *Pronto quando:* tirar um erro do meio leva um arrasto e uma tecla, e dá para achar onde a fala para só olhando.
3. **Limpeza revisável na timeline.** Os silêncios aparecem marcados na própria timeline, um a um; mostrar os cortes
   esmaecidos e restaurar cada um; "manter só este trecho".
4. **Editar pelo texto.** Apagar palavras ou frases corta o vídeo, com revisão antes de aplicar.
5. **Gravação longa.** Visão geral do vídeo inteiro, marcadores, ampliar até a seleção, desempenho medido com uma hora
   de gravação e centenas de cortes.

## 7. Estado em 1/12/2026, fim da sessão

O que entrou (na pasta de trabalho, com os testes passando; quase nada foi conferido com mouse e teclado de verdade, e
cada lote deixou um roteiro de cliques em `docs/revisao.md`):

- **Rodada 1, clareza e consistência:** um clique escolhe e leva a agulha, igual em toda faixa; menu de botão direito
  nativo, com os atalhos ao lado de cada ação; as opções do item escolhido no inspetor, com seta de voltar, número e
  tempo, anterior e próximo; abas Som e Zoom; nome nas faixas e o olho na Legendas; contraste medido nos dois temas; a
  barra em grupos, com apagar antes e depois da agulha e a lixeira ao lado da tesoura; o menu Vídeo espelhando o botão
  direito.
- **Rodada 2, cortar mais rápido:** a forma de onda da voz na faixa Gravação, com as pausas em linha reta; o intervalo
  (arrastar na onda, I, O e X; Delete; a barrinha com Apagar, Manter só isto, Velocidade e Zoom aqui; a tesoura corta
  nas duas pontas; `/` toca só ele); copiar, recortar, colar e duplicar zooms, frases e áudios; empurrar com `,` e `.`;
  o tempo à vista e a borda vermelha ao aparar; ampliar até a seleção (⌥⇧Z); velocidades 1,25× e 1,5×.
- **Rodada 3, limpeza revisável:** os silêncios marcados na própria timeline, um a um, com poupar no clique; cada corte
  com "N s cortados aqui" e Restaurar no painel da emenda.
- **Rodada 4, editar pelo texto (primeira versão):** "Cortar pelo texto…" na aba Legenda e no menu Vídeo: a transcrição
  em texto corrido, com as pausas de 1 s ou mais no meio, e Delete cortando do começo da primeira palavra ao começo da
  seguinte.

O que falta, na ordem de valor:

1. **Conferir no app** o que só o uso mostra: o arrasto na onda contra o mudar de ordem, o Tab entre frases, o menu de
   botão direito na tela, ⌘Z com a folha do texto aberta, o desempenho com gravação de uma hora.
2. **Rodada 5, gravação longa:** visão geral do vídeo inteiro e marcadores (M).
3. Somar intervalos com ⇧ e apagar todos de uma vez; a barrinha do intervalo fora da régua; a alça do intervalo sem
   cobrir a cabeça da agulha.
4. Editar pelo texto: destacar a palavra que está tocando, tirar vícios de fala com revisão, e o `foca cut --words`.
5. Paridade do comando `foca`: o intervalo no `foca context`, "Ampliação própria" e "Segue o mouse" de um zoom só.
6. Limpar do catálogo as chaves de texto que ficaram sem uso (os lotes deixaram algumas para o `make strings` marcar).
7. O teste que a régua pede e ninguém fez: três pessoas que nunca abriram o Foca acharem, sem dica, o remover ruído, a
   velocidade de um trecho e a transição.
8. Limpeza que a revisão da junção apontou: as ações do intervalo têm dois nomes ("Manter só isto" e "Zoom aqui" na
   barrinha e no botão direito, "Manter só o intervalo" e "Zoom no intervalo" no menu Vídeo); "Apagar intervalo" e
   "Dividir frase" no menu Vídeo repetem o ⌫ e o ⌘B. A mesma revisão apontou três defeitos de "o intervalo ganha do item
   escolhido" que não acontecem: intervalo e seleção nunca convivem (`EditorModel.selected` e `EditorModel.range` limpam
   um ao outro).


## 8. A última crítica da sessão: o que mais se nota ao usar (por imagem, 1/12/2026)

1. As marcas de silêncio tomam a altura toda da faixa Gravação: nos 8 minutos viram um código de barras sobre as
   miniaturas, e nada avisa que os zooms e as frases dentro do silêncio saem junto. Pintar só na banda da onda e dizer no
   painel o que vai junto ("e 5 zooms").
2. Cortar pelo texto não deixa rastro: a palavra cortada some. Deixá-la riscada e apagada no texto, voltando com um
   clique (o mesmo Restaurar da emenda).
3. "Cortar 2 palavras · 10,4 s" esconde que a pausa vizinha vai junto. Separar no botão ("2 palavras + pausa de 8,9 s").
4. Ícones com dois sentidos na barra: a seta da prévia ao passar o mouse e a de ajustar à janela; o "1×" da reprodução
   contra a velocidade do trecho.
5. A barrinha do intervalo cobre os rótulos da régua, "0:58.5" pode ser duração ou posição, e "Manter só isto" não se
   entende sem tooltip. Pôr a barrinha abaixo da régua e escrever "58,5 s".
6. Apagar antes e depois da agulha ainda pede adivinhação no tamanho real. Desenhar a metade que sai com a mesma hachura
   vermelha dos silêncios: "listrado sai" valendo no app inteiro.
7. A onda da voz é fina demais: dar a ela uns 40% da altura da faixa e deixar as pausas como vão vazio.
8. Com um trecho só, escolher o trecho tinge o vídeo inteiro e o painel diz "Trecho 1 de 1"; dizer "Vídeo inteiro" e
   manter as miniaturas.

Ficou bom, segundo a mesma crítica: "N s cortados aqui · Restaurar" na emenda; o cabeçalho do item com número e tempo
junto do traço na régua; o silêncio poupado tracejado no meio dos que saem.

Já entraram dessa lista, no fim da sessão: a duração do intervalo em segundos abaixo de um minuto ("58,5 s", item 5) e
o painel dizendo "Vídeo inteiro" quando só existe um trecho (item 8); "Duplicar" também no botão direito de zoom, frase
e áudio. O resto da lista fica para a próxima sessão.

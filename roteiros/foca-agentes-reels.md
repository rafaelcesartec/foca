# Roteiro: "Uma IA gravou esse tutorial" (Reels e Shorts)

**Premissa em um fôlego:** eu pedi um tutorial numa frase, e a IA gravou, conferiu, editou e colocou o meu avatar
narrando, usando o Foca.

**Plataforma, duração, idioma:** Reels e Shorts, 9:16, cerca de 29 s, português. Narrador: Rafael, a cerca de 168
palavras por minuto. Objetivo: download do Foca (link na bio).

**Do que depende:** do vídeo de lançamento gravado pelo agente (`docs/lancamento-agentes.md`). O avatar com a cara e a voz
do Rafael é gerado numa ferramenta externa, escolhida e paga por ele. Sem avatar, a cena 4 mostra a câmera real do Rafael
e a fala muda (ver "Plano B" no fim).

## 1. Histórias consideradas

| # | Lente | História | Fica? | Por quê |
|---|---|---|---|---|
| 1 | Resultado primeiro | Abre no tutorial pronto, com avatar, e volta para mostrar como a IA fez | Sim | O resultado é incomum e o "como" é o produto |
| 2 | Restrição | Gravar um tutorial sem tocar no mouse nem no editor | Sim | Mostrável: mãos fora do teclado, cursor andando sozinho |
| 3 | Duvidoso | "IA não sabe fazer vídeo." Pedi um tutorial para ela | Não | O duvidoso seria inventado |
| 4 | Teste com resposta escondida | Eu contra a IA: quem faz o tutorial melhor? | Depois | Bom, mas exige gravar duas versões. Fica para o segundo vídeo |
| 5 | Transformação | Uma frase digitada vira um tutorial editado | Sim, como mecânica | É o meio do vídeo |
| 6 | Mistério | "Quem gravou esse vídeo?" | Não | A resposta chega rápido demais e esvazia |

## 2. Pacotes de gancho

Banco: as 14 famílias do reel-runbook. O `hooks.json` do instagram-agent não está instalado neste Mac, então as fórmulas
do studio-script (`references/hooks.md`) entraram no lugar. Nota /14 do reel-runbook e /10 do studio-script nos três
primeiros.

| # | Família | Frase falada | Quadro 1 | Texto na tela | Prévia (1-2,5 s) | /14 |
|---|---|---|---|---|---|---|
| 1 | Resultado primeiro | "Uma IA gravou esse tutorial." | O tutorial pronto, avatar em cima e app embaixo | FEITO POR IA | o terminal com o pedido | 12 |
| 2 | Restrição | "Fiz um tutorial sem tocar no mouse." | Rafael de braços cruzados, cursor andando sozinho na tela atrás | 0 CLIQUES MEUS | o tutorial pronto | 11 |
| 3 | Pagamento rápido | "Uma frase. Um tutorial pronto. Olha." | O pedido digitado no terminal | 1 FRASE | o tutorial pronto | 10 |
| 4 | Contrário | "Não grave mais tutorial. Peça." | Rafael para a câmera | PEÇA | o tutorial pronto | 9 |
| 5 | Pergunta específica | "Uma IA consegue gravar a própria tela?" | Cursor andando sozinho | ? | o quadro de conferência | 8 |
| 6 | Chamado | "Se você adia todo tutorial, olha isso." | Rafael para a câmera | — | o tutorial pronto | 8 |
| 7 | Número de prova | "Zero cliques meus nesse vídeo." | Contador "0" sobre a tela | 0 | o tutorial pronto | 9 |
| 8 | Transformação | "Isso virou isso, sem eu editar." | Terminal à esquerda, vídeo à direita | ANTES / DEPOIS | o tutorial pronto | 9 |
| 9 | Meio da ação | "...e agora ela tá gravando sozinha." | Ponto vermelho de gravação e cursor em movimento | GRAVANDO | o tutorial pronto | 10 |
| 10 | Mandar para um amigo | "Manda pro amigo que odeia editar vídeo." | Rafael apontando | — | o tutorial pronto | 7 |

Régua de 10 do studio-script nos três melhores:
- **#1:** específico 2, tensão 2, viewer 1, rápido 2, verdadeiro 2 = **9/10** (o ponto fraco é que fala de mim. A frase 2 traz a pessoa).
- **#2:** específico 2, tensão 2, viewer 1, rápido 2, verdadeiro 1 = **8/10** (só é verdade se ninguém tocar no mouse durante a gravação).
- **#9:** específico 1, tensão 2, viewer 1, rápido 2, verdadeiro 2 = **8/10**.

**Escolhido: #1**, porque o quadro 1 já é a prova: um tutorial bonito, com uma pessoa falando, e o texto diz que foi uma
IA. Mudo, ele funciona. A promessa é paga com o próprio vídeo. **Reserva: #2.**

**Testes no escolhido:**
- Cortar o primeiro segundo: perde a frase, o que confirma que não há aquecimento.
- Mudo: o quadro e o texto contam a história.
- Um fôlego: são 5 palavras.
- Estranho: entende sem conhecer o Foca.
- Pagável: o vídeo de lançamento existe.
- Troca: o gancho não serve para outro vídeo.

## 3. Espinha da história

| | |
|---|---|
| Quem | Rafael, que faz o Foca e precisa de tutorial a cada função nova |
| Quer | Um tutorial pronto sem gravar nem editar |
| Porque | {{por que o tutorial pesa para ele: confirmar com o Rafael}} |
| Restrição | Só uma frase de pedido. A mão fica longe do mouse |
| Mecânica | Contador de 4 passos na tela (1/4 Grava, 2/4 Confere, 3/4 Edita, 4/4 Apresenta) |
| Pagamento | O tutorial pronto, com o avatar do Rafael narrando |

## 4. Roteiro de cenas

| Tempo | Cena | Imagem | Voz | Texto na tela | Rehook |
|---|---|---|---|---|---|
| 0,0 | Quadro 1 | Tutorial pronto (avatar em cima, app embaixo) | | FEITO POR IA | Quem fez e como? |
| 0,0-1,8 | Gancho | Igual | "Uma IA gravou esse tutorial." | FEITO POR IA | |
| 1,8-3,0 | Pedido | Terminal: o pedido sendo enviado. Rafael de braços cruzados | "Eu só pedi numa frase." | | O que ela fez depois? |
| 3,0-6,8 | Passo 1 | O cursor andando sozinho, ponto vermelho na barra de menus | "Um: ela abriu o app e começou a gravar." | 1/4 GRAVA | |
| 6,8-10,7 | Virada | Close no monitor com duas janelas abertas | "Mas como ela sabe que tá gravando a tela certa?" | | Pergunta dita |
| 10,7-14,4 | Passo 2 | O quadro de conferência aparecendo no terminal | "Dois: ela olha o que tá entrando no vídeo." | 2/4 CONFERE | |
| 14,4-17,3 | Passo 3 | Editor do Foca: corte, legenda, troca para 9:16 | "Três: corta, legenda e deixa na vertical." | 3/4 EDITA | |
| 17,3-20,2 | Virada | O tutorial pronto, mas sem ninguém falando | "Mas faltava uma coisa: a minha cara." | | Obstáculo dito e mostrado |
| 20,2-23,6 | Passo 4 | Roteiro por cena no terminal | "Quatro: ela escreve a fala de cada cena." | 4/4 APRESENTA | |
| 23,6-26,8 | Pagamento | O avatar entra no tutorial, já falando | "Meu avatar narra e entra no tempo certo." | | O pagamento responde ao gancho |
| 26,8-28,6 | Fim seco | Volta ao mesmo enquadramento do quadro 1 | "Chama Foca. É grátis e roda no seu Mac." | foca.rafaelcesar.com | Emenda visual com o quadro 1 |

**Maior trecho sem pergunta nova:** nenhum passa de 10 s. Viradas faladas em 6,8 s e 17,3 s. O contador 1/4 a 4/4
reabre a pergunta "e o próximo?" a cada 3 ou 4 s.

## 5. Texto falado

```text
Uma IA gravou esse tutorial.
Eu só pedi numa frase.
Um: ela abriu o app e começou a gravar.
Mas como ela sabe que tá gravando a tela certa?
Dois: ela olha o que tá entrando no vídeo.
Três: corta, legenda e deixa na vertical.
Mas faltava uma coisa: a minha cara.
Quatro: ela escreve a fala de cada cena.
Meu avatar narra e entra no tempo certo.
Chama Foca.
É grátis e roda no seu Mac.
```

Leitura pelo `readability.py`:
- 80 palavras, Flesch-Kincaid 4,9, cerca de 28,6 s a 168 palavras por minuto. A frase do gancho leva 1,8 s.
- O alerta REHOOK_GAP (10,7 a 25,6 s) é falso: o script só reconhece viradas em inglês. "Mas faltava uma coisa", aos 17,3 s, e o contador na tela cobrem esse trecho.

## 6. Quadro 1

- **Assunto, posição:** o tutorial pronto em 9:16. O avatar do Rafael ocupa a metade de cima e o app a de baixo, como
  sai do Foca.
- **Pista de contexto:** a janela do app com a ação em andamento e o cursor do Foca visível.
- **Texto:** FEITO POR IA, em caixa alta, grosso, branco com sombra, entre 35% e 45% da altura. Fica fora da faixa de
  baixo, onde o app põe a legenda e os botões.
- **Contraste:** texto sobre a divisão entre avatar e tela, onde há mais escuro.
- **Rosto:** sim, é o avatar. O rosto é o "uau": a pessoa vê alguém falando e lê que foi uma IA.

## 7. Tomadas

| # | Tempo | Tomada | Enquadramento | Saída e por quê |
|---|---|---|---|---|
| 1 | 0,0-1,8 | Tutorial pronto, de um trecho bom do avatar | 9:16 cheio | Corte seco no fim da frase |
| 2 | 1,8-3,0 | Terminal com o pedido e Rafael de braços cruzados ao lado | Câmera no Rafael, terminal na tela | Corte na ação do Enter |
| 3 | 3,0-6,8 | Tela gravada pelo Foca: cursor sozinho, ponto vermelho | Zoom do Foca | Corte no clique |
| 4 | 6,8-10,7 | Monitor com duas janelas | Plano aberto | Corte na pergunta |
| 5 | 10,7-14,4 | `foca record preview` abrindo a imagem | Tela | Corte para o editor |
| 6 | 14,4-17,3 | Editor: corte, legenda e troca para 9:16, acelerado | Tela | Corte seco para o vídeo sem rosto |
| 7 | 17,3-20,2 | Tutorial sem apresentador | 9:16 | Corte para o terminal |
| 8 | 20,2-23,6 | JSON do `foca narration` rolando | Tela | Corte quando o avatar entra |
| 9 | 23,6-28,6 | Tutorial com o avatar narrando, igual ao quadro 1 | 9:16 cheio | Fim seco que emenda no quadro 1 |

**Emenda do loop:** a tomada 9 termina no mesmo enquadramento da 1. No replay, "Uma IA gravou esse tutorial" cai em
cima do mesmo vídeo.

Legenda gerada pelo próprio Foca, palavra por palavra. Nenhum texto de tela repete a legenda.

## 8. Revisão no papel

| Dimensão | Nota | Risco |
|---|---|---|
| Quadro 1 | 8 | Depende de o avatar ficar convincente na miniatura |
| Gancho | 8 | "Tutorial" é palavra difícil para quem não grava. Teste "esse vídeo" |
| História | 7 | O motivo ainda é genérico. Falta o porquê pessoal do Rafael ({{}}) |
| Mecânica | 8 | O contador 1/4 a 4/4 sustenta o meio |
| Final | 7 | "Chama Foca" é uma chamada leve. Pode virar sinal de saída e perder o replay |

**Total no papel:** cerca de 76, contra a barra de 80 de canal novo. Fica no limite. O que sobe a nota é o porquê
pessoal na frase 2 e um avatar bom no quadro 1.

**Melhoria que o studio-script aponta:** o ponto "Viewer" ficou em 1. A frase 2 passou de "Pedi numa frase pro meu
agente de IA" para "Eu só pedi numa frase", mais curta e com o "só", que diminui o esforço.

**Conferir no primeiro corte:**
- Se o avatar parece real na miniatura.
- Se a sequência acelerada do editor fica legível.
- O áudio. Não ouvi nada: só existe no papel.

## Plano B: sem avatar

- Na cena 4, a fala vira "Quatro: ela escreve a fala de cada cena, e eu só leio."
- No pagamento, entra a câmera real do Rafael lendo o roteiro gerado.
- O gancho continua verdadeiro: a IA gravou e editou.

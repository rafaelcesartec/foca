# Lançamento: o Foca para agentes de IA (versão 0.5.0)

Marketing das funcionalidades da branch `foca-agentes`, já na `main`: a IA grava, confere, edita e traz o
apresentador. Decisões do dono em 16/12/2026: sai **junto com a versão** (prepara agora, publica quando a 0.5.0 chegar
a todo mundo), em site nos 5 idiomas, post de lançamento, roteiro de Reels/Shorts e README. O vídeo de lançamento é
**gravado e editado por um agente** usando o próprio Foca.

## 1. Mensagem central

**Promessa:** Peça o tutorial. Seu agente grava, edita e entrega.
**Em inglês:** Ask for the tutorial. Your agent records, edits and ships it.

**Para quem:** quem já usa o Claude Code ou o Codex e grava demo, tutorial ou vídeo de produto no Mac: dev, fundador,
criador. É quem lê o README e o X.

**O que essa pessoa faz hoje:** grava na mão e edita no editor de vídeo. Ou põe um agente para usar o computador, mas
alguém ainda precisa apertar gravar, escolher a janela e torcer para os cliques dele aparecerem no vídeo.

**Os quatro passos, nesta ordem (é a história de todo material):**

| Passo | O que acontece | Prova que temos |
|---|---|---|
| 1. Grava | O agente escolhe a janela, começa, confere o quadro bruto que está entrando, marca cada cena e para | Teste com dois monitores, janela trocando de tela, pausa; parada pela barra de menus |
| 2. Anota | Cliques e teclas do agente entram na gravação e o zoom automático acompanha | Teste no VS Code com o Computer Use do Codex: 0 de 3 cliques antes, 3 de 3 depois |
| 3. Edita | Corta, legenda, deixa na vertical, organiza a biblioteca, salva estilos | Dois ensaios completos, da gravação à exportação, com reabertura |
| 4. Apresenta | Roteiro por cena para a ferramenta de avatar e voz; o vídeo volta como clipe, e a voz dele substitui o microfone só ali | Ensaio horizontal e vertical com robô de demonstração e voz do macOS |

**A frase que só o Foca pode dizer:** o Foca sabe onde estava o mouse e em que botão o agente clicou, porque gravou isso.
Por isso o vídeo sai com zoom no lugar certo, sem ninguém editar.

**O que dá confiança (usar em toda peça, pelo menos uma linha):**
- O Foca não tem IA própria. Quem pensa é o seu agente, com a conta dele.
- Tudo roda no Mac. O Foca não envia imagem nem voz a nenhum serviço.
- Câmera, microfone e som do Mac começam desligados quando o agente grava. Você para pela barra de menus quando quiser.
- Grátis e de código aberto.

**O que não dizer (ainda não é verdade ou não foi testado):**
- Nome de outra ferramenta de Computer Use além do Codex. Skydive, Claude e mouse físico ainda não foram validados.
- "O Foca gera o seu avatar" ou "clona a sua voz". Quem gera é a ferramenta que a pessoa escolher.
- Número de usuários, downloads ou depoimentos.
- Comparação com concorrente pelo nome.

## 2. Site

### Já pronto no repositório

- **Notas da versão 0.5.0** nos 5 idiomas, no topo de Lançados (`site/public/roadmap/index.html`, chaves
  `changelog.v0-5-0.*`). Ficam escondidas (`hidden`) até o `make promote`.
- **Página Recursos:** `docs/funcionalidades/ia/gravar-com-agente.md` (Sua IA grava a demonstração) e
  `docs/funcionalidades/ia/apresentador.md` (Apresentador feito por IA), com status `próxima versão`, mais as marcas de
  próxima versão em `ia/index.md` e `ia/agentes-de-ia.md`. Não aparecem no site até a promoção.

### Página inicial: seção de IA (aplicar na promoção)

Troca o texto de `home.ai.*` e os comandos dos quatro pares em `site/public/index.html` (o HTML tem o inglês). O
layout continua o mesmo: título, frase, os dois logos e quatro pares de pedido e comando.

| Chave | pt-br | en |
|---|---|---|
| home.ai.h2 | Peça o tutorial. Seu agente grava e edita. | Ask for the tutorial. Your agent records and edits it. |
| home.ai.lead | O Claude Code ou o Codex escolhe a janela, grava a demonstração, confere o que entrou no vídeo e edita pelo comando foca. Você assiste no editor e ajusta o que quiser. | Claude Code or Codex picks the window, records the demo, checks what made it into the video and edits it with Foca commands. You watch it in the editor and change anything you want. |
| home.ai.q1 | Grave um tutorial do relatório na janela do Chrome. | Record a tutorial of the report in the Chrome window. |
| home.ai.q2 | Corte os silêncios. | Cut the silences. |
| home.ai.q3 | Prepare o roteiro da narração. | Write the narration script. |
| home.ai.q4 | Coloque o vídeo do meu avatar no começo. | Put my avatar video at the start. |

| Chave | es | fr | zh |
|---|---|---|---|
| home.ai.h2 | Pide el tutorial. Tu agente lo graba y lo edita. | Demandez le tutoriel. Votre agent l’enregistre et le monte. | 只要说出想要的教程，智能体就会录制并剪辑。 |
| home.ai.lead | Claude Code o Codex elige la ventana, graba la demostración, revisa lo que entró en el vídeo y lo edita con el comando foca. Tú lo ves en el editor y ajustas lo que quieras. | Claude Code ou Codex choisit la fenêtre, enregistre la démo, vérifie ce qui est entré dans la vidéo et la monte avec la commande foca. Vous la regardez dans l’éditeur et ajustez ce que vous voulez. | Claude Code 或 Codex 会选择窗口、录制演示、检查画面是否录进视频，并用 foca 命令完成剪辑。你可以在编辑器里查看，并随意调整。 |
| home.ai.q1 | Graba un tutorial del informe en la ventana de Chrome. | Enregistre un tutoriel du rapport dans la fenêtre de Chrome. | 在 Chrome 窗口里录一段报表教程。 |
| home.ai.q2 | Corta los silencios. | Coupe les silences. | 剪掉静音片段。 |
| home.ai.q3 | Prepara el guion de la narración. | Prépare le script de la narration. | 准备旁白脚本。 |
| home.ai.q4 | Pon el vídeo de mi avatar al principio. | Mets la vidéo de mon avatar au début. | 把我的数字人视频放在开头。 |

Comandos dos pares, iguais em todos os idiomas:

```text
q1  foca record start --window 4821 --countdown 3
q2  foca cut-silences last
q3  foca narration last
q4  foca add-presenter last avatar.mp4 0
```

Se o vídeo de lançamento ficar pronto, ele entra logo abaixo dessa seção como vídeo real, com a legenda "Este vídeo foi
gravado e editado por uma IA usando o Foca". Sem o vídeo, a seção sai só com o texto.

## 3. README

A abertura do `README.md` e do `README.pt-BR.md` ganhou uma frase com o ângulo dos agentes e o link para a seção
"Grave e edite com seu agente de IA", que já descreve gravar, roteiro e apresentador. O GitHub mostra o README da `main`
assim que ele vai para o GitHub, então o push dessa frase espera a promoção.

## 4. Post de lançamento

Publicar no dia da promoção, com o vídeo de lançamento anexado. Perfil: @rafaelcesartec.

### X (português)

> Pedi um tutorial para o meu agente de IA. Ele abriu o app, gravou a tela, conferiu se a janela certa estava entrando, editou e
> exportou. Eu não toquei no gravador.
>
> O vídeo abaixo foi gravado e editado assim, pelo Foca.
>
> O Foca é um gravador de tela para Mac, grátis e de código aberto. Na versão 0.5.0, o Claude Code e o Codex controlam
> ele do começo ao fim:
>
> 1. Gravam: escolhem a janela, conferem o quadro que está entrando no vídeo e marcam cada cena.
> 2. Anotam: os cliques do agente entram na gravação, e o zoom vai para o lugar certo sozinho.
> 3. Editam: cortam silêncios, legendam, deixam na vertical.
> 4. Apresentam: o agente escreve a narração por cena, você gera o seu avatar na ferramenta que quiser e o vídeo
>    volta ao Foca já no tempo.
>
> O Foca não tem IA própria. Quem pensa é o seu agente. Tudo fica no seu Mac.
>
> foca.rafaelcesar.com

### X (inglês)

> I asked my AI agent for a tutorial. It opened the app, recorded the screen, checked that the right window was being
> captured, edited the video and exported it. I never touched the recorder.
>
> The video below was made that way, with Foca.
>
> Foca is a free, open-source screen recorder for Mac. In version 0.5.0, Claude Code and Codex can run it from start to
> finish:
>
> 1. Record: pick the window, check the frames going into the video and mark each scene.
> 2. Capture: the agent's clicks land in the recording, so the zooms go to the right place on their own.
> 3. Edit: cut silences, add captions, make it vertical.
> 4. Present: the agent writes the narration scene by scene, you make your avatar in any tool you like, and the clip
>    comes back to Foca already in sync.
>
> Foca has no AI of its own. Your agent does the thinking. Everything stays on your Mac.
>
> foca.rafaelcesar.com

### Instagram (legenda, com o Reels da seção 5)

> Pedi um tutorial para a IA e não toquei no gravador. 🦭
>
> O agente abriu o app, gravou, conferiu se a tela certa estava entrando, editou e exportou. Esse Reels foi feito assim.
>
> O Foca é um gravador de tela para Mac, grátis e de código aberto. Agora o Claude Code e o Codex controlam ele do começo
> ao fim, e ainda encaixam um apresentador com a sua cara e a sua voz, feito na ferramenta que você escolher.
>
> Tudo roda no seu Mac. Link na bio.
>
> #mac #ia #claudecode #codex #tutorial

## 5. Roteiro de Reels e Shorts

Em `roteiros/foca-agentes-reels.md`.

## 6. Checklist do dia da promoção

1. `make release VERSION=0.5.0` (exige estas notas no topo de Lançados e as chaves nos 5 idiomas, já feitas). Confira
   a data das notas: está 16/12/2026.
2. Quando a 0.5.0 chegar a todo mundo: em `docs/funcionalidades/ia/`, troque `próxima versão` por `disponível` e
   `since: 0.5.0`, apague as marcas de próxima versão, rode `node site/recursos.mjs`, traduza as chaves novas e rode os
   dois testes do site.
3. Aplique a seção de IA da página inicial (seção 2).
4. `git push`: publica o site e o README.
5. Poste no X e no Instagram com o vídeo.

## Para preencher

- Nos posts, troque "meu agente de IA" pelo nome do agente que gravou o vídeo de lançamento, se for um só.

- {{link do vídeo de lançamento}}, quando o agente terminar de gravar.
- Data real da 0.5.0, se não sair em 16/12/2026.

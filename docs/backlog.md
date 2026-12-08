# Backlog

Recursos pedidos e ainda não planejados para implementar. Cada item diz o problema, o comportamento esperado, como a
pessoa e a IA ajustam (todo automático tem um caminho no editor e um no comando `foca`), o que muda nos arquivos e
o que ainda está em aberto.

As ferramentas do Foca (as 8 decididas e as que ainda estão em avaliação) e a ordem delas ficam em
`docs/multiferramenta.md`.

---

## Antes do lançamento: gravar, editor e teclas

Levantado em 26/11/2026, das faltas do Foca diante do CleanShot X e do que apareceu ao
fazer as teclas. Na ordem combinada:

1. ~~**Teclas na tela:** atalho do modo ao vivo, o sumiço com duas casas, o círculo ao vivo.~~ Feito; o modo ao vivo
   depois saiu (26/11/2026): as teclas ficam só no vídeo.
2. ~~**Esconder o cursor enquanto digita**, depois de 2 teclas seguidas, voltando quando o mouse mexe (os eventos de
   tecla já existem).~~ Feito.
3. **Bugs do teste no app** do Inspector novo, das teclas, das opções do KeyCastr e da aura.
4. **Gravar:** barra de controles flutuante e móvel (parar, pausar, reiniciar, tempo), fora do vídeo; reiniciar a
   gravação sem cancelar; gravar o clique do botão direito, para o menu de contexto ganhar zoom.
5. **Editor:** desfoque de movimento no zoom e no cursor, como padrão sutil sem controle; exportar em GIF (~960 px,
   15 fps, para README e PR); igualar o volume da voz (~−16 LUFS); medir o tempo da exportação antes de prometer.
   O GIF entra no balão novo de exportar (27/11/2026). **JXL animado** como segunda opção do GIF ("mais leve, abre
   em navegadores novos"), decidido esperar: o macOS só lê JXL (às vezes só o 1º quadro) e não grava, então exigiria
   embutir o `cjxl` (libjxl, BSD) compilado, assinado e autenticado com o app, quebrando o zero dependências; e GitHub,
   Slack, Notion, Discord, WhatsApp e e-mail não aceitam JXL animado. Voltar quando o ImageIO gravar JXL (sai sem
   dependência) ou quando esses serviços aceitarem. Nunca com o nome GIF num arquivo que não é GIF.
6. **Lançamento:** ver "Lançamento pago", acima. Com o repositório privado, o e-mail pessoal no histórico deixa de
   ser público.

---

## Depois do lançamento

Pedidos em 27/11/2026, para depois de lançar (não antes):

- ~~**Telemetria de uso.** Saber o que as pessoas e os agentes mais usam: quais botões, painéis e comandos `foca`,
  quanto se exporta, onde se desiste (permissões, primeira gravação).~~ Feito em dezembro de 2026: na primeira abertura
  o Foca pergunta se a pessoa aceita; sem o aceite nada é coletado nem enviado. Dados de uso vão para o PostHog e
  falhas e travamentos para o Sentry (SDKs deles, as duas primeiras dependências externas); a escolha muda em
  Ajustes > Privacidade, e a política de privacidade explica a coleta. A frase "sem telemetria" saiu do site, sem
  substituto. Fica para depois: o uso do comando `foca` (comandos de agentes) e mais acontecimentos (onde se desiste).
- **Links do autor no app.** O GitHub e o site do Rafael em algum lugar do app (Início, editor, Sobre ou Ajustes:
  decidir), para o Foca divulgar quem o fez. Junto: "Contrate quem fez". (A doação, "Apoiar o Foca", saiu com o
  lançamento pago.)
- **Domínio e marca próprios.** Fica em `foca.rafaelcesar.com` até o Foca crescer; se o nome já tiver dono como
  marca, troca o nome. Sem gasto agora.

---

## Corte da tela gravada

Pedido em 26/11/2026 junto com o seletor de proporção no topo do preview (o "Corte" do Screen Studio), e deixado para
depois. Recortar uma parte da tela gravada arrastando um retângulo no preview, para o vídeo mostrar só ela. Vale o
vídeo todo (é do inspetor pela regra de onde cada ajuste mora, mas o botão fica ao lado da proporção, no topo do
preview, como no Screen Studio). Em aberto: como o zoom automático e o cursor se comportam fora do corte, e o
comando `foca` equivalente.

---

## Gravar várias telas, mostrando a tela onde o mouse está

**Problema.** Quem trabalha com mais de um monitor (ex.: o do MacBook e dois externos) hoje grava uma tela só. Ao
levar o mouse para outro monitor, a ação some do vídeo, e o `events.json` só registra que o mouse saiu da área
gravada (`x`/`y` fora de 0…1).

**Comportamento automático.**

- No modo Tela, a pessoa escolhe uma ou mais telas para gravar. Cada tela é gravada inteira, em arquivo próprio.
- O vídeo mostra uma tela por vez: a tela onde o mouse está. Quando o mouse passa para outra tela, o vídeo troca
  para ela.
- **Visita rápida não troca.** Se o mouse vai para outra tela e volta em pouco tempo (limite configurável, ex.: 1,5 s)
  sem clique, tecla nem cursor de texto lá, o vídeo continua na tela de antes. Isso cobre o "fui sem querer" sem
  precisar cortar nada, então a fala daquele momento fica.
- A troca é uma transição curta (corte seco ou dissolver), a mesma escolha das emendas entre trechos.
- Zoom automático, cursor, câmera desviando do mouse, enquadramento vertical seguindo o mouse e "só você quando a tela
  para" passam a valer por tela: cada um olha os eventos da tela que está aparecendo.

**Ajuste pela pessoa e pela IA.**

- **Editor:** no próprio trecho da linha do tempo, escolher qual tela aparece ("Automática", "Tela 1", "Tela 2"…),
  como hoje se liga e desliga tela e câmera por trecho.
- **Comando:** `foca display <gravação> auto|<tela> [início fim]…` para fixar uma tela num trecho ou voltar ao
  automático.
- **Tirar a ida à outra tela:** fica com as ferramentas que já existem. Se o trecho estava em silêncio, a IA ou a
  pessoa corta (`foca cut`, ou o corte de silêncios, que já não corta onde há fala). Se havia fala, fixa a tela de
  antes naquele trecho em vez de cortar.

**Arquivos e formato (sem quebrar gravações antigas).**

- `screen.mov` continua sendo a primeira tela. As outras vão para `screen-2.mov`, `screen-3.mov`…, todas começando
  no mesmo instante, como já acontece com `camera.mov`.
- `recording.json` ganha a lista de telas (`displays: [{file, pixelWidth, pixelHeight, frame}]`, com `frame` em
  coordenadas globais). Sem o campo, é a gravação de uma tela de hoje.
- `events.json` ganha `display` em cada evento (índice da tela) e `x`/`y` passam a ser relativos àquela tela.
  Sem o campo, vale a tela 1 com as coordenadas de hoje.
- `edits.json` ganha as escolhas por trecho no mesmo formato de `off` (exceções em segundos da gravação, seguindo os
  cortes). Sem o campo, tudo é automático.

**Por camada.**

- `Recording`: um stream do ScreenCaptureKit e um gravador por tela; eventos com a tela de cada um.
- `Model`: os campos acima, com padrão; a regra pura de "qual tela aparece em cada instante" (tela do mouse, visita
  rápida não troca, exceções da pessoa), com testes.
- `Render`: compositor lê a tela da vez; zoom, cursor e câmera calculados por tela; telas de tamanhos e proporções
  diferentes encaixadas no quadro com o fundo nas sobras.
- `Editor`/`App`: escolha das telas antes de gravar, contorno em todas as telas gravadas, escolha da tela no trecho.
- Comando `foca` e guia: `foca display`, e `foca events`/`foca frame` dizendo a tela.

**Em aberto.**

- **Custo:** três telas são três codificações HEVC ao mesmo tempo e três vezes o espaço em disco (uma tela 4K grava
  cerca de 1,2 GB a cada 10 minutos hoje). Medir CPU, temperatura e quadros perdidos num MacBook com três telas antes
  de prometer.
- **Telas de tamanhos diferentes:** trocar de um monitor ultrawide para o do MacBook muda a proporção da imagem.
  Decidir se a troca anima o tamanho ou corta seco.
- **Gravar só a tela ativa** (um stream que muda de tela) gastaria menos, mas perderia a liberdade de escolher outra
  tela depois. A proposta acima grava todas.
- **Concorrência:** conferir se algum gravador do mercado já troca a tela pelo mouse antes de usar "ninguém tem"
  na copy.

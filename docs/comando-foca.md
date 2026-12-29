---
name: foca
description: Usar o Foca no Mac para gravar tela ou janela, conferir a captura ao vivo, criar tutoriais com Computer Use, preparar roteiro de narração, importar voz ou vídeo de apresentador, verificar sincronia e editar, revisar ou exportar projetos. Use também para buscar, duplicar, renomear e mover projetos para o Lixo, configurar preferências, salvar estilos, cortar pausas ou repetições, reordenar trechos, criar versões verticais, ajustar zoom, legendar, trocar fundos, cursores ou efeitos de clique e mudar os ajustes de câmera, teclas, áudio e exportação.
---

# Comando `foca` (para agentes e scripts)

O Foca não tem IA própria: quem pensa é o agente (Claude Code, Codex), e o Foca é a ferramenta. O mesmo
binário do app, chamado com um subcomando, lê, edita e exporta gravações sem abrir janela. Se a gravação estiver
aberta no editor, cada mudança aparece lá na hora, e a pessoa pode desfazer pelo botão Desfazer.

## Instalar

Na primeira abertura ou em Ajustes › Agentes, escolha onde instalar este guia. O Claude Code usa
`.claude/skills/foca/SKILL.md`. Codex, Antigravity e Grok Build podem ler a mesma skill em
`.agents/skills/foca/SKILL.md`. A pasta fica na sua pasta pessoal ou na pasta de gravações.
Na segunda opção, abra o agente na pasta das gravações. Uma instalação anterior em `.codex`
continua disponível até a troca. Abra uma nova conversa e peça “Use o Foca para listar minhas gravações”.

O comando fica em `~/.local/bin/foca`. A opção “Não instalar” tira também o link do comando.
O app Foca Dev só gerencia `foca-dev`. O alvo de desenvolvimento `make cli` instala a skill
`foca-dev`, que lê este guia do código-fonte e usa o comando `foca-dev`.

Sem o `foca` no PATH, use o caminho direto: `/Applications/Foca.app/Contents/MacOS/Foca <comando>`.

## Comandos

Respostas em JSON na saída padrão; mensagens e erros em português na saída de erro; código de saída 1 em erro.
`<gravação>` é o nome da pasta (`2026-11-17T140229`, não o título), o caminho da pasta `.foca`, ou `last` para a mais recente.
Tempos são **segundos da gravação original** (não do vídeo já cortado). As exceções são `foca timeline`, `foca marker`, `foca narration` e os clipes
importados (`sounds`, incluindo `add-audio`, `add-presenter`, `media` e `split` de um clipe), que vivem no tempo
**do vídeo editado**.

O projeto começa com uma gravação do Foca. Um vídeo externo pode entrar como apresentador ou fundo.

Use os comandos em vez de reescrever o `edits.json`: eles chamam as mesmas regras do editor (cortar e reordenar
empurram as músicas, um zoom mexido vira `manual`, frases e zooms não invadem os vizinhos). O JSON na mão fica para
os ajustes simples listados em "O que continua no JSON".

Rode um comando que muda a gravação de cada vez, nunca dois em paralelo: os dois leem o mesmo `edits.json` e o último a gravar apaga a mudança do outro.

### Preparar a gravação

- `foca permissions` consulta os acessos **do processo da CLI** sem abrir pedidos do sistema.
  Retorna `process` (`cli`), `screen`, `accessibility`, `microphone` e `camera`. Acesso liberado vale
  `granted`. Para tela e acessibilidade, `unavailable` pode significar que o acesso ainda não foi pedido.
  Para microfone e câmera, `denied` ou `notDetermined`. O app e o terminal podem ter permissões diferentes.
- `foca sources` precisa de acesso à tela. Lista `displays` (id, nome, largura e altura em pontos),
  `windows` (id, app, título), `microphones` e `cameras` (id e nome). Confira a janela pelo app
  e título. IDs valem para a consulta atual. Não envie a lista a serviços de terceiros.

### Gravar uma demonstração

O agente usa o computador para demonstrar o produto. O Foca cuida da captura. Use o comando
da instalação escolhida (`foca-dev` para testar o Dev). Os comandos `record` abrem o app em
segundo plano se necessário. A gravação permanece ativa entre comandos. Evite exibir o terminal,
as instruções e os dados de login. Prepare uma conta de exemplo antes da tomada.

1. Consulte `foca record status` e `foca record sources`. Esses dois consultam **o app que grava**.
   Confira em `permissions` se `screen` vale `granted`. Acessibilidade permite registrar teclas e o
   cursor de texto. Se faltar uma permissão necessária, oriente a pessoa a abrir Permissões no Foca.
   Se já houver uma sessão, não interfira sem pedido. Selecione o alvo pelo ID, conferindo app
   e título. Em caso de ambiguidade peça a escolha. Prefira uma janela. Use tela inteira só se
   for o escopo autorizado, por exemplo para mostrar vários apps.
2. Use `foca record start --window ID --countdown 3` ou `foca record start --display ID`.
   A contagem aceita 0 (padrão), 3 ou 5 segundos. Por padrão grava só a imagem. Acrescente
   `--camera ID`, `--microphone ID` ou `--system-audio on` apenas quando a pessoa pedir.
   Para gravar só a câmera, use `--camera-only ID` no lugar do alvo, sem som do Mac.
   Com câmera, `--mirror on|off` controla a prévia local. Com tela inteira, `--show-foca on|off`
   inclui ou exclui as janelas do Foca. O espelho da câmera fica fora do vídeo.
   Para preservar mais detalhes de uma tela ou janela, use `--maximum-quality on` (padrão `off`).
   A captura usa menos compressão, ocupa mais espaço e o MP4 abre com a mesma escolha. A câmera e o áudio não mudam.
   `record status` informa `maximumQuality` durante a captura. Em `foca info`, `maximumQuality` indica a captura e
   `output.maximumQuality` indica a exportação em MP4.
   As escolhas valem para esta tomada. Espere `status: recording` e `ready: true` antes de agir.
   Guarde o identificador `session` da resposta. O alvo vem em `target` como `window:ID` ou
   `display:ID`. Se houver erro ou demora, consulte o estado antes de repetir.
3. Com `foca record preview SESSÃO saída.png`, veja o último quadro bruto aceito. Use um caminho
   novo em uma pasta temporária privada. A resposta traz `file`, `session`, `paused` e `time`
   em segundos gravados. Confira a primeira imagem, o resultado da primeira ação e mudanças
   de janela ou diálogo. Uma janela separada pode ficar de fora. Tela parada pode manter
   o mesmo quadro. A prévia não inclui efeitos, cursor redesenhado nem câmera sobreposta.
   Remova as prévias temporárias ao terminar.
4. Para marcar o que acabou de mostrar, use `foca record mark SESSÃO "Relatório gerado"`.
   A resposta traz `time` em segundos da gravação, descontadas as pausas, e `text`.
   Use uma linha de até 80 caracteres e 1024 bytes em UTF-8. Use uma descrição curta, sem dados sensíveis.
   Marque só enquanto estiver gravando. A marca aparece na régua do editor com o texto ao passar
   o mouse e em `foca timeline`. Uma anotação descreve a intenção do agente. Confirme o resultado na prévia.
5. Entre etapas, `foca record status` informa o tempo útil (`elapsed`), as fontes e os avisos.
   `activity_outside_capture` indica dois cliques consecutivos fora da área nos últimos 5 s,
   `microphone_silent` indica microfone silencioso, `camera_stalled` indica câmera sem imagem há 3 s
   (desconectada, por exemplo) e `interrupted` indica interrupção.
   Confira o conteúdo antes de prosseguir. Em caso de alvo errado, pause e preserve a tomada.
   Não amplie o escopo por conta própria.
6. `foca record pause SESSÃO` pausa e `foca record resume SESSÃO` retoma. Repetir a mesma ordem
   mantém o estado. Respeite pausas e paradas manuais. Se a sessão mudar, pare de agir.
   `foca record cancel SESSÃO` cancela a contagem (obtenha o ID por `status`).
   Com a gravação em curso, só use `cancel SESSÃO --discard` se a pessoa confirmar o descarte.
7. Termine com `foca record stop SESSÃO`. Espere `status: saved`, confira `foca info` com o
   caminho `folder` devolvido e diga que a gravação terminou. Para editar, use esse caminho ou
   `recording`, nunca deduza o projeto por `last`. O editor só abre se você pedir com `foca open`.

Com Acessibilidade, o Foca pode registrar eventos enviados diretamente ao aplicativo, mesmo
com o ponteiro físico em outra tela. Ações feitas pela árvore de acessibilidade podem mudar
a interface sem produzir clique ou tecla. Uma colagem pode produzir só o atalho. Não invente
eventos para completar o roteiro. Se o mesmo aplicativo tem várias janelas, prefira trabalhar
com uma só durante a tomada. Nem toda tecla traz o identificador da janela.

### Roteiro para uma ferramenta de voz ou apresentador

1. Termine os cortes e ajustes de velocidade. Rode `foca narration <gravação>`. O JSON traz
   `duration`, `language` quando houver legenda, `scenes` e `presenters`. Cada trecho ou marca
   inicia uma cena. `start`, `end` e `duration` são segundos do vídeo editado. `originalStart`
   e `originalEnd` indicam onde buscar a imagem bruta. A cena inclui `mark` quando houver
   anotação, `text` das legendas e `clicks` com tempo e posição. Uma frase que cruza uma marca
   fica na cena em que aparece por mais tempo. Um mesmo trecho repetido tem cenas distintas.
2. Confira o resultado de cada ação com `foca frame <gravação> tela.png <segundoOriginal> --raw`.
   Se não houver legenda, use as marcas, os passos executados e a tela para escrever a fala.
   O agente escreve o roteiro. Agrupe intervalos curtos quando necessário. Registre idioma,
   fala, pausas e ações que precisam coincidir com palavras. Use `foca timeline` para tempos
   das palavras e dos zooms. Reserve tempo para ler a tela.
3. Use só o modelo de voz e imagem autorizado pela pessoa. Com autorização, envie ao fornecedor
   escolhido apenas o texto e os tempos necessários. Comece por uma cena e meça a duração do
   resultado. Se a fala passar do intervalo, encurte o texto ou ajuste a edição.
4. Para só voz, use `foca add-audio <gravação> fala.m4a <inícioEditado>`. Esse comando mistura
   o áudio com o microfone. Para substituir a fala gravada, silencie a fonte no intervalo
   original com `foca source <gravação> microphone off <início> <fim>`. Confira repetições antes.
5. Para vídeo, use `foca add-presenter <gravação> rosto.mp4 <inícioEditado> --audio on`.
   A imagem e o som ficam no mesmo clipe. Por padrão, se houver áudio, ele substitui o microfone
   e a dublagem só durante o clipe. `--audio off` mantém a voz anterior e traz apenas a imagem.
   Não adicione a mesma fala também com `add-audio`. O som do Mac e as músicas continuam.
6. Confira o resultado com `foca frame` sem `--raw`. Para uma cópia específica de um trecho
   repetido, use `foca export` com `--start` e `--end` em tempo editado. Verifique se o apresentador
   cobre controles ou legendas. Ajuste `camera.position`, `camera.shape`, `camera.size` e, no
   vertical, `frame.verticalLayout split` ou `bubble` com `foca set`. A câmera gravada e os
   apresentadores compartilham o visual. Uma câmera gravada oculta continua oculta.
7. Após novos cortes, consulte `presenters` em `timeline` ou `narration`. Cada item tem `path`,
   `file`, `start`, `end`, `audio` e `needsSync`. Quando `needsSync` for verdadeiro, confira a cena,
   ajuste o clipe e só depois rode `foca media <gravação> 'sounds[0]' --sync` com o índice correto.
   A confirmação registra a referência atual. Ela não estica a voz nem sincroniza os lábios.

No editor, use **Apresentador → Importar apresentador** ou o menu Vídeo. Posicione a agulha
antes de importar. Mova e apare o bloco pela régua. O inspetor permite alternar a voz e confirmar
a sincronia. Durante as lacunas, vale a câmera original, se gravada. O acompanhamento automático
do rosto usa apenas a câmera original. Para o vídeo externo, use o recorte manual.

### Preferências permanentes

Rode `foca settings` para ler os padrões do painel e dos atalhos. `recordingsFolder` é só leitura.
Use `foca settings set <chave> <valor> [<chave> <valor>…]` só quando a pessoa pedir uma mudança
permanente. Por exemplo, `foca settings set countdown 3 showsMirror off`. Valida o conjunto antes
de gravar e devolve os valores salvos. Os comandos `record start` continuam exigindo o alvo
e as fontes explícitas. A tomada atual e os projetos salvos não mudam.

| Chaves | Valores |
|---|---|
| `countdown` | `0`, `3` ou `5` |
| `lastTarget` | `display:ID` ou `window:ID`, com o ID de `foca record sources` |
| `camera`, `microphone` | ID do aparelho ou `default` para seguir o sistema (retorna string vazia). Escolher o aparelho não liga a fonte. |
| `maximumQuality` | `on` ou `off` (padrão). Vale para a tela ou janela pelo painel e pelos atalhos. |
| `recordsMac`, `cameraOn`, `microphoneOn`, `systemAudio`, `showsFoca`, `showsMirror` | `on` ou `off`. Ao desligar o Mac, a câmera liga e vice-versa. Confira o resultado antes de gravar. |
| `appearance`, `showsInDock` | `system`, `light` ou `dark` para a aparência e `on` ou `off` para o Dock, com efeito imediato. |

A pessoa controla permissões, consentimento, instalação da skill, canal de atualização e
mudanças da pasta das gravações no app. Para ajustar o vídeo aberto use `foca set` ou o comando
específico da edição. Para mudar o visual dos próximos vídeos use `foca styles default`.

### Ver e achar

| Comando | O que faz |
|---|---|
| `foca list [--search texto] [--period all\|week\|month] [--sort created\|edited\|name] [--reverse]` | A busca considera título, data e ID. O período usa a última edição (7 ou 30 dias). A ordenação pode ser invertida. Gravações da página Início (`~/Movies/Foca`, ou a pasta que a pessoa escolheu nos Ajustes), com `title` e `exportedAt` quando houver. |
| `foca info <gravação>` | Duração, tamanho, câmera/microfone, título, última exportação e resumo das edições. `output` é o `format`, o tamanho e o fps do arquivo exportado; nas animações só o `format`, porque o Foca escolhe o tamanho e o fps ao exportar (veja `foca export`). |
| `foca transcript <gravação> [idioma]` | Frases da legenda com `start`, `end`, `text`, `source` (`microphone`: quem apresenta; `system`: o som da tela; falta em legenda de antes da fonte, marque com `foca captions <gravação> sources`) e, quando a frase veio da transcrição, `words` `[{text, start, end}]`: cada palavra com o tempo dela na gravação. É com as palavras que se acha gagueira, repetição e frase recomeçada e se corta no ponto exato. Se ainda não há legendas, transcreve no Mac (macOS 26) e guarda; sem `[idioma]`, o Foca descobre o idioma da fala testando os idiomas preferidos do Mac (até 3) nos primeiros 20 s de fala, e com `[idioma]` (`pt-BR`, `en-US`, `es-ES`…) usa o que você mandou. Frase sem `words`: frase escrita à mão ou texto mudado direto no edits.json. O `[idioma]` só vale quando ainda não há legendas. Para refazer palavra por palavra (frases sem `words`): tire `captions` do `edits.json` (leia com `foca edits`, grave sem o campo e rode `foca edits <gravação>` para o editor ver) ou peça "Apagar legendas" no editor, e rode `foca transcript <gravação> <idioma>`. As correções somem: avise a pessoa antes. Vídeo de mais de uns 5 min: leia a transcrição em duas etapas (receita no passo 1 de "Editar o vídeo inteiro"). Uma frase do microfone e uma do som da tela podem estar no ar ao mesmo tempo: aparecem as duas, cada uma no seu lugar (no horizontal, a do som da tela em cima, em itálico); duas da mesma fonte, nunca. |
| `foca events <gravação> [início] [fim]` | Responde `[{t, kind, x, y, role?, clicks?, extent?, menu?}]`, com `kind` igual a `click`, `key` ou `caret`; numa `key` de uma janela, `x`/`y` são a última posição observada do mouse; `x` ou `y` fora de 0…1 é fora da área gravada (outro monitor). Cliques (`click`), digitação sem os atalhos de ⌘ ou ⌃ (`key`) e cursor de texto (`caret`) com tempo e posição (0…1, origem em cima). `extent`, nas gravações novas com Acessibilidade: no clique, o tamanho do controle sob o mouse; no `caret`, o do card em volta do texto (folha, diálogo, pop-over); em fração da área gravada, o lado maior. Nos cliques gravados com Acessibilidade, `role` é o que estava sob o mouse (`AXButton`, `AXTextField`, `AXStaticText`…) e `clicks` aparece no duplo (2) e no triplo (3). `menu` `{x, y, extent}`, nas gravações novas com Acessibilidade: o menu de contexto que o clique (botão direito ou ⌃-clique) abriu, com o meio e o lado maior. O zoom automático só vale para clique que abre um menu de contexto (mostra o menu inteiro, centrado nele), clique num controle (botão, campo, seletor, menu, slider, caixa de marcar, link), clique que abre um cursor de texto, seleção de texto arrastando (do clique até soltar) ou clique triplo; gravações sem `role` contam todos os cliques. |
| `foca timeline <gravação>` | Fala, cliques e zooms **no tempo do vídeo editado** (o do MP4 exportado), para conferir tempos no vídeo final: `duration`; `clips` `[{start, end, speed, sources, originalStart, originalEnd}]` (os dois últimos campos são os limites na gravação original); `markers` `[{t, original, text?}]` (tempo editado, segundo original e anotação quando houver, incluindo cada repetição; os dois tempos sem arredondamento); `words` `[{text, start, end}]` (as palavras da legenda mostrada; a frase inteira quando ela não tem palavras, como numa tradução); `clicks` `[{t, x, y}]` (só os dentro da área gravada; clique em outro monitor fica de fora); `zooms` `[{start, end, x, y, scale}]`. `x`/`y` são fração da tela gravada (0…1, origem em cima), não do vídeo final. O que caiu num corte some. |
| `foca frame <gravação> <saída.png> <segundo>… [--raw]` | PNG do quadro final nesses instantes (vários segundos: um arquivo por segundo). `--raw`: a tela gravada, sem edição. Um segundo cortado fica de fora, com aviso na saída de erro; só dá erro se todos foram cortados (`--raw` mostra a tela crua nesse segundo). |
| `foca edits <gravação>` | O `edits.json` inteiro (cria o arquivo se faltar). |

### Trechos

`<trecho>` é o índice em `keep` (0 é o primeiro a tocar). Todos respondem `keep` (os trechos na ordem em que tocam),
`speeds` (a velocidade de cada trecho, na ordem de `keep`) e `duration` (do vídeo editado). Cortar, apagar, aparar e duplicar puxam ou empurram a música
que vem depois, para continuarem sobre o mesmo conteúdo (detalhes em `sounds`: o que cairia fora do vídeo ou encavalaria muda de `start` ou `lane`).

Para passar um segundo `t` do vídeo editado (o que a pessoa vê) para a gravação: ache em `foca timeline` o `clips[i]` com `start <= t < end`; o segundo da gravação é `clips[i].originalStart + (t − clips[i].start) × clips[i].speed`.

| Comando | O que faz |
|---|---|
| `foca keep <gravação> <início> <fim> [<início> <fim>…]` | Deixa só esses trechos, **tocando na ordem dada**: `foca keep g 40 95 0 12` põe 40–95 antes do que foi dito no começo. O que já foi cortado dentro de cada um continua cortado; os intervalos não podem se sobrepor. A música vai junto com o conteúdo em que começa. |
| `foca cut <gravação> <início> <fim> [<início> <fim>…]` | Tira esses pedaços de onde eles aparecerem (todas as cópias, se um trecho foi duplicado), como apagar um pedaço no editor: para gagueira, repetição, frase recomeçada, silêncio ou cena ruim. Pode cair em dois trechos. Recusa se não sobrar nada. |
| `foca cut-silences <gravação> [pausa] [--ignore-activity]` | Corta silêncios maiores que `pausa` (padrão 0,8 s). Sem `--ignore-activity`, silêncios com clique, digitação, mouse andando, som da tela ou tela mudando ficam. Responde `keep`, `duration`, `before` e `cuts` (os silêncios achados na gravação inteira, inclusive os que já estavam cortados). |
| `foca auto-camera <gravação> on\|off` | Liga ou desliga a regra da câmera automática, que vale para o vídeo todo (a seção Apresentador do inspetor, no editor). Não analisa na hora: a análise de tela parada (sem clique, tecla, mouse andando, imagem mudando nem som da tela; o microfone não conta, nem o mouse fora da área gravada, como noutro monitor) roda sozinha, uma vez, e fica em `still.json`. Mínimo fixo de 15 s, com meio segundo de folga em cada ponta. Uma mexida de menos de 1 s sem clique, tecla nem som (o mouse triscado sem querer) não tira a câmera. Só age onde tela e câmera estão ligadas na faixa; precisa de câmera e do mouse gravado, e numa gravação só da câmera é recusado (ela já é o vídeo inteiro). Com a tela parada já medida, cada ponto vira um trecho de verdade em `keep`, marcado `still` (os cortes entram uma vez só; depois valem os trechos), e a resposta traz `still`: `[{clip, start, end, text}]`, com o que foi falado em cada um. Um trecho com escolha própria de tela ou câmera ganha da regra. Ver "Fontes por trecho". |
| `foca move <gravação> <trecho> <posição>` | Muda a ordem: o trecho passa a ser `keep[posição]`. Como arrastar o trecho no editor, a música fica onde está (para ela ir junto, use `foca keep` com vários trechos). |
| `foca split <gravação> <segundo>` | Divide em dois o trecho que mostra esse segundo, como ⌘B no editor (para mover ou apagar só uma parte). |
| `foca split <gravação> <segundo> sounds[i]` | Divide esse áudio nesse segundo **do vídeo editado**. |
| `foca duplicate <gravação> <trecho>` | Repete o trecho logo depois dele; responde `copy`, o índice da cópia. |
| `foca trim <gravação> <trecho> <início> <fim>` | Novas pontas para o trecho (segundos da gravação). Pode crescer de volta sobre o que foi cortado. |
| `foca speed <gravação> <velocidade>` | A velocidade da faixa: todo trecho que não teve a dele mudada toca nela, como Vídeo › "Velocidade do vídeo" no editor. O trecho com velocidade própria fica com a dele. |
| `foca speed <gravação> track` | A exceção: todos os trechos voltam à velocidade da faixa, inclusive os mudados à mão (Vídeo › Velocidade do vídeo › "Todos os trechos nesta velocidade" no editor). |
| `foca speed <gravação> <trecho> <velocidade>` | Só esse trecho (ganha da faixa; `ownSpeed` no `edits.json`). O trecho toca em 0.1, 0.25, 0.5, 1, 1.25, 1.5, 2, 4, 8 ou 20 vezes (1 = normal), como "Velocidade" no painel do trecho (duplo clique nele) ou o botão direito > Velocidade no editor: acelere a espera de um build ou carregamento, desacelere um detalhe. O vídeo editado encurta ou alonga e a música anda junto, e as que começam dentro do trecho continuam sobre o mesmo ponto do conteúdo. O som do trecho continua, com o tom preservado (para calar, desligue `system`/`microphone` nesse trecho com `foca source`). Legenda, karaokê, zoom e cursor seguem o conteúdo: num trecho a 4× passam 4× mais rápido. Dividir, duplicar, mover e cortar dentro dele mantêm a velocidade; `trim` e `split <segundo>` continuam em segundos da gravação. Música importada não acelera. |
| `foca delete <gravação> <caminho>…` | Apaga itens pelo caminho do `edits.json`, todos de uma vez (os índices são os de antes de apagar): `keep[1]`, `zoom[3]`, `sounds[0]`, `captions.tracks["pt-BR"][5]` (uma frase da legenda). Sempre sobra pelo menos um trecho. |
| `foca marker <gravação> add <segundo> [nome]`, `name <segundo> <nome>`, `remove <segundo>` | Marcadores da régua, pelo segundo do **vídeo editado**: `add` põe um (com nome, se vier), `name` dá ou troca o nome do que está nesse segundo (`""` tira o nome) e `remove` o tira. O segundo vai de 0 ao fim do vídeo editado; negativo, além do fim ou não numérico (`nan`, `inf`) dá erro sem mudar nada. `add` aceita instantes distintos sem distância mínima. Para `name` e `remove`, o segundo pode ter até 0,05 s de diferença do marcador: o segundo exato ganha, e dois marcadores diferentes nessa folga sem um exato dão erro, sem tirar nem nomear nenhum. Os tempos e os nomes estão em `markers` do `foca timeline`, sem arredondamento, para separar marcadores vizinhos num trecho acelerado. O nome dado aqui ou no editor ganha do texto do `foca record mark`. Responde `markers` `[{t, original, text?}]`, como o `foca timeline`. No editor: **M**, botão direito no marcador › **Nome do marcador…** (⇧M na agulha), e ⇧↑ / ⇧↓ pulam entre eles. |

### Zoom, legenda e mídia

| Comando | O que faz |
|---|---|
| `foca zoom <gravação> add <segundo> [opções]` | Cria um zoom nesse segundo da gravação, focado onde o mouse estava (2,7 s por padrão, ou até o próximo zoom; com menos de 0,5 s até ele, recua para caber 0,5 s). Recusa se já há zoom ali. |
| `foca zoom <gravação> <n> [opções]` | Muda o zoom `zoom[n]`. Opções: `--start s`, `--end s` (segundos da gravação; não invade os vizinhos, mínimo 0,5 s), `--x 0…1`, `--y 0…1` (o foco; tira as panorâmicas do texto), `--scale 1.25…4` (ampliação só desse zoom, que passa a ter ampliação própria). Todo zoom mexido fica `manual`, e gerar de novo não o troca. |
| `foca zoom <gravação> generate` | Refaz os zooms a partir dos cliques e da digitação, mantendo os manuais. |
| `foca zoom <gravação> clear` | Apaga todos os zooms. |
| `foca zoom <gravação> scale <v> [--all]` | A ampliação da faixa (1,25…4; padrão 1,5), usada pelos zooms sem ampliação própria. `--all` vale também para os ajustados à mão. |
| `foca caption <gravação> <n> [--text "…"] [--start s] [--end s]` | Corrige a frase `n`: (`n` é o índice da frase no `edits.json`, de 0, como em `foca transcript`; o "Frase 4 de 9" do painel do editor conta a partir de 1 só as frases que aparecem no vídeo editado, na ordem dele, e por isso pode não bater) o texto (corrija só a grafia e deixe as palavras que saíram do áudio: cada palavra guarda o tempo e a legenda segue os cortes sozinha) e o tempo (segundos da gravação, sem invadir as vizinhas). `--start`/`--end` esticam o tempo das palavras: use só quando a frase entra cedo ou sai tarde. |
| `foca caption <gravação> add <segundo> --text "…" [--end s]` | Frase nova (até 2 s, sem invadir a seguinte; com menos de 0,3 s até ela, recua para caber 0,3 s). Sem legendas, cria em `pt-BR`. |
| `foca caption <gravação> split <n> <segundo>` | Divide a frase `n` em duas nesse segundo da gravação (a pelo menos 0,3 s de cada ponta), como "Dividir na agulha" no editor: cada metade fica com as palavras que começam do seu lado, e o karaokê continua batendo; frase sem `words` reparte o texto pelo tempo. As traduções alinhadas dividem junto. Responde `index`, `language` e `captions` com as duas frases. |
| `foca caption <gravação> join <n>` | Junta a frase `n` com a próxima da mesma fonte (as do microfone com as do microfone; as do som da tela com as do som da tela), como "Juntar com a próxima" no editor: o texto e as palavras emendados, do começo de uma ao fim da outra, também nas traduções alinhadas. Responde `index`, `language` e `captions` com a frase juntada. Sem a próxima, dá erro. |
| `foca captions <gravação> on\|off` | Mostra ou esconde as legendas. |
| `foca captions <gravação> clear` | Apaga as frases (a legenda não volta a ser gerada sozinha), como a lixeira do painel Legenda. |
| `foca captions <gravação> style classic\|box [inverted]` | O estilo da legenda, como as miniaturas fixas do painel Legenda: `classic` (letra branca com borda preta) ou `box` (letra branca numa caixa escura). Com `inverted` as cores trocam: letra preta com borda branca, ou letra preta numa caixa branca; sem ele, o estilo sai no jeito normal. Troca o visual inteiro (`textColor`, `strokeColor`, `hasBox`, `boxColor`, `serif`, `font`, `weight`, `uppercase`, `highlightBox`): a fonte, o peso e as maiúsculas de um estilo próprio voltam ao padrão. O destaque da palavra falada (`captions.karaoke`) não é estilo e vale em qualquer um, e o tamanho, a cor do destaque e o lugar ficam. Responde `{"style": "…", "inverted": true|false}`. |
| `foca captions <gravação> style` | Só lê o estilo de agora. Num fixo, `{"style": "classic"\|"box", "inverted": …}`; num estilo da galeria, `{"style": n, "look": {…}}` (`n` é o "Estilo n" do editor); num visual que não é fixo nem da galeria (o "Estilo próprio" do editor, feito com `foca set` ou guardado e depois tirado da galeria), `{"style": "custom", "look": {…}}`. `look` traz os campos do visual, como no `edits.json`. |
| `foca captions <gravação> style <n>` | Aplica o estilo `n` da galeria da pessoa (o "Estilo n" do painel, a partir de 1; veja `foca caption-styles`). Troca o visual inteiro, como um fixo. Responde como `style` sem nada. |
| `foca captions <gravação> style add` | Guarda o visual de agora da legenda na galeria da pessoa (o "Adicionar" do "Criar estilo" do editor): ele aparece no Estilo do painel Legenda, em todas as gravações. Monte o visual antes com `foca set` (`captions.font`, `weight`, `uppercase`, `textColor`, `strokeColor`, `hasBox`, `boxColor`, `highlightBox`). Como no editor, o campo que o desenho ignora volta ao do fixo (sem caixa, `boxColor`; com caixa, `strokeColor`) e fica assim também na gravação; um visual igual a um fixo dá erro e nada entra; um igual a um já guardado não entra duas vezes. Responde como `style` sem nada, com o número que ele ganhou. Um editor aberto só mostra a peça nova ao abrir o painel de novo. |
| `foca caption-styles [remove <n>]` | Os estilos de legenda da pessoa, `[{style, look}]`, numerados como no editor ("Estilo 1", "Estilo 2"…, do mais velho ao mais novo). Ficam em `captions/gallery.json`, na pasta das gravações. `remove <n>` tira o `n` da galeria (o "×" do editor) e responde a lista que ficou, com os números andando; os vídeos que usam esse visual ficam como estão (cada um guarda os campos dele). |
| `foca captions <gravação> generate [idioma]` | Gera de novo, transcrevendo a fala (como `foca transcript` com `[idioma]`). As correções somem: avise a pessoa antes. |
| `foca captions <gravação> sources` | Marca a `source` de cada frase da legenda que já existe, sem transcrever de novo (para legenda de antes da fonte; as correções ficam). Responde `{"microphone": n, "system": m}`. |
| `foca srt <gravação> export <idioma> <saída.srt>` | Grava a legenda do `idioma` (uma chave de `captions.tracks`, o da fala; `foca info` lista) em .srt, **nos tempos do vídeo editado**: cada frase vira uma deixa por pedaço que aparece (trecho duplicado = a frase duas vezes; frase cortada some). Responde `file`, `language`, `cues`. O .srt é só saída: a fonte da verdade é o `edits.json`. |
| `foca denoise <gravação> on\|off` | Tira o ruído de fundo da voz gravada, com o isolamento de voz do macOS (ligado por padrão), ou devolve a voz original. Ligar faz o `microphone-clean.m4a` na hora, se ainda não existir (uns 3 s por minuto). |
| `foca add-audio <gravação> <arquivo> [segundo] [volume]` | Copia uma música ou efeito para `media/` e toca a partir desse segundo **do vídeo editado** (padrão 0), até o fim do arquivo ou do vídeo. Volume de 0 a 1. Para um vídeo use `add-presenter`. |
| `foca narration <gravação>` | Retorna as cenas para preparar o roteiro, com tempos de origem e edição. |
| `foca add-presenter <gravação> <vídeo> [segundo] [--audio on\|off] [--length segundos]` | Copia o vídeo para `media/`, no tempo editado (padrão 0). Devolve `path` e `clip`. Exige tela ou janela. Recusa sobreposição ou excesso de duração. Use `--length` para trazer só o início do arquivo quando esse corte for intencional. |
| `foca media <gravação> sounds[i] [--audio on\|off] [--sync]` | Escolhe se usa a voz do vídeo e permite confirmar a sincronia. `--file` troca pelo vídeo novo inteiro. Para remover o clipe use `foca delete <gravação> 'sounds[i]'`. |
| `foca media <gravação> sounds[i] [--start s] [--from s] [--to s] [--volume v] [--file <arquivo>]` | `--start` move o clipe inteiro; `--from` e `--to` aparam o começo e o fim (sem passar das pontas do arquivo nem do fim do vídeo). Os três param ao encostar no clipe vizinho da mesma faixa. Segundos **do vídeo editado**. Volume de 0 a 1. `--file` troca o arquivo no mesmo lugar, faixa e fades; o arquivo antigo fica em `media/` para o Desfazer. |
| `foca fade <gravação> audio\|sounds[i] <entrada> <saída>` | Segundos em que o som sobe no começo e desce no fim; `audio` é o som da gravação no começo e no fim do vídeo. |

### Formato e visual

| Comando | O que faz |
|---|---|
| `foca aspect <gravação> auto\|16:9\|1:1\|4:5\|9:16` | A proporção do vídeo (abaixo): `auto` (ou `original`) é o tamanho da tela gravada (numa janela, o do monitor); `16:9` YouTube e X; `1:1` post do Instagram; `4:5` retrato do Instagram; `9:16` Reels, TikTok, Shorts e Stories. Os nomes em disco (`wide`, `square`, `portrait`, `vertical`) também valem; `classic` (4:3) saiu e dá erro. |
| `foca source <gravação> screen\|camera\|system\|microphone on\|off` | Liga ou desliga a fonte na **faixa inteira**. |
| `foca source <gravação> <fonte> on\|off <início> <fim> [<início> <fim>…]` | Escolha dos **trechos** nesses intervalos (segundos da gravação; divide os trechos nas bordas). |
| `foca source <gravação> <fonte> track` | Usa a da faixa em todos os trechos (apaga as escolhas de trecho dessa fonte), como "Igualar ao vídeo" no editor (aba Apresentador para tela e câmera, aba Som para som da tela e microfone). Ver "Fontes por trecho". |
| `foca styles` | Estilos salvos (visual reaproveitável: fundo, moldura, cursor, câmera, exportação) e o que os vídeos novos usam. Ficam em `styles.json`, na pasta das gravações (`~/Movies/Foca`, ou a escolhida nos Ajustes). Lá também fica `lastExport`, a última exportação escolhida no editor: o vídeo novo abre com ela (por cima do estilo dos vídeos novos), e uma resolução maior que a gravação vira `original`. |
| `foca styles save <id do projeto> <nome>` | Salva o visual atual num estilo novo, com uma cópia do fundo: apagar o projeto de origem não afeta o estilo, e apagar o estilo apaga a cópia. `foca styles` lista os IDs em `items`. |
| `foca styles default <id do estilo>` | Define o estilo de novos vídeos. Use `foca` no lugar do ID para voltar ao padrão do app. |
| `foca styles rename <id do estilo> <nome>` | Troca o nome preservando o ID. |
| `foca styles replace <id do estilo> <id do projeto> --confirm` | Atualiza o estilo com o visual do projeto. |
| `foca styles remove <id do estilo> --confirm` | Apaga o estilo e desfaz o padrão se ele estava selecionado. Os projetos salvos ficam intactos. |
| `foca style <gravação> <estilo>` | Aplica um estilo pelo ID ou nome; `"Padrão do Foca"` volta ao visual original. Não liga nem desliga a câmera nem troca o layout (isso é de cada trecho: `foca source`). |
| `foca set <gravação> <caminho> <valor> [<caminho> <valor>…]` | Muda qualquer campo do `edits.json` pelo caminho (`frame.blur`, `cursor.size`, `'keep[2].transition'`), como o controle do inspetor: passa pelas mesmas regras de leitura (limites e padrões), grava e avisa o editor aberto. O valor é JSON (`2.4`, `true`, `null`, `'["#FFC48A","#E2562B"]'`); o que não é JSON vira texto (`ripple`). Vários pares numa chamada valem de uma vez. Responde o valor que ficou gravado em cada caminho. Caminho que não existe dá erro; os que têm comando próprio (`frame.aspect`, pontas e `speed` dos trechos, `zoom`, `zoomScale`, `sounds`) dão erro dizendo qual usar. Ver "Mudar o visual e os ajustes". |
| `foca background <gravação> color <#RRGGBB> \| gradient <#cor> <#cor> [<#cor>…] [--angle <graus>] \| image <arquivo> \| video <arquivo> \| default` | Troca o fundo da Cena como a galeria do editor: a cor, o degradê (2 a 5 cores, ângulo como no CSS, padrão 135), a imagem ou o vídeo entram na galeria da pessoa (aparecem na Cena) e a gravação passa a usar; imagem e vídeo são copiados para `media/` dela. `default`: o fundo das gravações novas (o papel de parede da gravação). O `#` é opcional. Responde `background` (como o `edits.json` grava) e `recording`. |
| `foca backgrounds` | A galeria de fundos da pessoa: `colors`, `gradients` (`colors`, `angle`), `images` e `videos` (caminhos). |
| `foca cursor add <pasta> [<gravação>]` | Instala um pacote de cursor (abaixo) na biblioteca (`cursors/`, ao lado das gravações), trocando o de mesmo nome. `<pasta>` também pode ser um PNG ou SVG solto. Com a `<gravação>`, copia o pacote para `media/cursors/<nome>/` dela e grava `cursor.pack`: cada papel que o pacote traz troca o cursor gravado, e o que ele não traz continua o gravado. Pacote inválido dá erro dizendo o que falta e nada é instalado. Responde `pack` (a pasta, o valor de `cursor.pack`), `name`, `folder` e, com a gravação, `recording`. Confira com `foca frame`. |
| `foca click add <arquivo-ou-pasta> [<gravação>]` | Instala um efeito de clique próprio (abaixo) na biblioteca (`clicks/`, ao lado de `cursors/`), trocando o de mesmo nome. `<arquivo-ou-pasta>` é a animação solta (JXL, WebP ou PNG animado) ou a pasta com ela e o `click.json`. Com a `<gravação>`, copia o pacote para `media/clicks/<nome>/` dela, grava `cursor.clickPack` e liga `cursor.clickEffect`: a cada clique toca a animação inteira no ponto do clique, no lugar do `clickStyle`. Pacote inválido, ou animação que o macOS abre parada (um quadro só), dá erro dizendo o que fazer e nada é instalado. Responde `pack`, `name`, `folder` e, com a gravação, `recording`. Confira com `foca frame` num instante logo depois de um clique. |

### Editor aberto (mostrar à pessoa)

| Comando | O que faz |
|---|---|
| `foca context` | O que está aberto no editor agora, um item por janela (a usada por último primeiro): `recording`, `folder`, `playhead` (segundo da gravação; `playheadEdited` é o do vídeo editado), `playing` e `selection` com `path` e `value` do item selecionado no `edits.json` (`zoom[3]`, `keep[1]`, `captions.tracks["pt-BR"][5]`, `sounds[0]`). A fonte de um trecho se lê no `keep[i]` (`sources`); mude com `foca source`. Lista vazia: nenhum editor aberto. |
| `foca open <gravação>` | Abre a gravação no editor do Foca (abre o app se ele estiver fechado) e espera carregar; responde o mesmo que o `foca context` daquele editor. |
| `foca seek <gravação> <segundo> [--play]` | Põe a agulha do editor nesse segundo da gravação (pausa; `--play` toca dali). Se o segundo foi cortado, vai para a emenda onde ele estaria. Erro se a gravação não está aberta. |
| `foca select <gravação> <caminho>` | Seleciona no editor o item desse caminho (o formato do `foca context`: `keep[1]`, `zoom[3]`, `sounds[0]`, `captions.tracks["pt-BR"][5]`), para a pessoa ver de qual você fala. Para apontar uma fonte num trecho, selecione o trecho, `keep[<clip>]`. |

### Projeto

Para `project`, use o campo `name` de `foca list` ou `recording` devolvido por `record stop`.
O ID é o nome da pasta sem a extensão. Use aspas quando houver espaços. O título pode se repetir.
Nunca use `last`, caminho ou título para descartar um projeto. Só passe `--confirm` após a pessoa
autorizar o descarte ou substituição do item exato. Não feche um projeto por conta própria para
contornar a proteção. Espere cópias e exportações concluírem antes de mover o original.

| Comando | O que faz |
|---|---|
| `foca project duplicate <id>` | Duplica o projeto fechado, incluindo as edições. Continue na cópia usando o novo `name`. Para duplicar só um trecho, use `foca duplicate`. |
| `foca project rename <id> <título>` | Renomeia e atualiza o Início. O ID não muda. |
| `foca project reveal <id>` | Mostra a pasta do projeto no Finder. |
| `foca project close <id>` | Volta ao Início apenas se o projeto indicado estiver aberto. |
| `foca project trash <id> --confirm` | Move um projeto fechado para o Lixo do Mac. A confirmação é obrigatória mesmo se a pergunta estiver desligada na interface. |
| `foca rename <gravação> <título>` | Dá um título à gravação no Início (vazio volta a mostrar a data). A pasta não muda de nome. |
| `foca export <gravação> <saída.mp4\|saída.gif\|saída.jxl> [--resolution original\|720\|1080\|1440\|2160] [--fps 24\|30\|60] [--codec h264\|hevc] [--maximum-quality on\|off] [--aspect auto\|16:9\|1:1\|4:5\|9:16] [--loop on\|off] [--start <s> --end <s>]` | Exporta com as edições atuais e marca a gravação como exportada no Início. No MP4, `--maximum-quality on` reduz a compressão e aumenta o arquivo. Quando a tela ou janela ultrapassa o tamanho original, o Foca usa Lanczos em sRGB aos poucos conforme o zoom se estabiliza. Com `off` usa a taxa normal. Sem essa opção vale `export.maximumQuality` do projeto. A resposta do MP4 inclui `maximumQuality`. O H.264 vai até 4096 × 2304 (em pé, 2304 × 4096): acima disso o MP4 sai em HEVC, e `--codec h264` é recusado. **A extensão da saída decide o formato**: `.mp4` (vídeo com som), `.gif` ou `.jxl` (animações sem som). O JPEG XL animado usa até 720p a 15 fps. O tamanho depende do conteúdo. Alguns apps só mostram o primeiro quadro. A opção `--loop` vale para os dois formatos. Sem `--resolution`, vale o do `edits.json`, que por padrão é `original` (o tamanho da gravação: reduzir borra o texto da tela). `--loop` só vale no `.gif` (`--loop off` toca uma vez). No `.gif` o Foca escolhe o tamanho e o fps sozinho, sem opção: grava uma amostra do trecho e fica com a primeira de 720p a 15 fps, 720p a 10 fps ou 480p a 10 fps cujo peso estimado cabe em 90% de 10 MB (o lado menor nunca passa do da gravação); se nenhuma cabe, usa a mais leve e avisa na saída de erro (encurte o trecho com `--start` e `--end`, ou use MP4). `--start` e `--end` (sempre juntos, em segundos) exportam só esse pedaço, **no tempo do vídeo editado**, o de `foca timeline`: divide nas duas pontas e fica com o que cai dentro (música, zooms e legendas acompanham; começo e fim ficam dentro do vídeo, com o começo antes do fim). `--aspect` e todas as opções valem só para esta exportação, numa cópia das edições: nada é salvo e o editor aberto não muda. A resposta diz a `captions` (idioma da legenda que aparece, ou nulo), o `aspect` e o `format` usados, e `start` e `end` quando vieram; no `.gif`, `gif` com o `shortSide` (lado menor) e o `fps` escolhidos, o `bytes` real do arquivo, o `estimatedBytes` e `fits` (falso: passou do que cabe em 10 MB). No `.jxl`, a resposta traz `jxl` com `shortSide`, `fps` e `bytes`. A saída tem de ser um arquivo `.mp4`, `.gif` ou `.jxl` (pasta ou outra extensão dá erro); um arquivo que já existia só é trocado quando a exportação termina. |
| `foca version` (ou `-v`, `--version`) | A versão deste executável, em texto: `foca 0.2.1`. |

### O que continua no JSON

Prefira `foca set` (ver "Mudar o visual e os ajustes"): ele valida, prende no intervalo e avisa o editor. Sem regra de tempo nem de vizinho, estes também se mudam direto no `edits.json` (leia antes com `foca edits`, grave o
arquivo inteiro e rode `foca edits <gravação>` de novo: é ele que avisa o editor aberto; sem isso, a próxima edição da pessoa grava por cima): a cena: fundo, desfoque do fundo, margem, recorte, cantos e sombra (`frame.*`, menos `aspect`, que
é do `foca aspect`; os campos estão em `frame`, mais abaixo); transição de cada emenda (`keep[n].transition` e `keep[n].transitionDuration`); cursor (`cursor.*`); teclas na tela (`keystrokes.*`); bolha da câmera (`camera.*`); volume do som da tela e da voz
(`audio.systemVolume`, `audio.microphoneVolume`); faixa de um clipe (`lane`);
karaokê, cor do destaque, tamanho, lugar, cor da letra, borda, caixa, fonte, peso e maiúsculas da legenda (`captions.karaoke`, `highlight`, `size`, `position`, `textColor`, `strokeColor`, `hasBox`, `boxColor`, `serif`, `font`, `weight`, `uppercase`, `highlightBox`); apagar
as legendas inteiras (`captions` fora); formato, resolução, fps, codec e repetição da animação (`export.*`). Para salvar, renomear e escolher estilos para
os vídeos novos, use `foca styles`.

## Pacote de cursor

Uma pasta com **uma imagem PNG ou SVG por papel** e, opcional, um `cursor.json`. O nome do papel é o do CSS (`cursor: pointer`) e
é também o nome do arquivo. Dá para fazer só um cursor (a mãozinha, `pointer.svg`) ou um conjunto: o Foca troca, em cada instante,
o cursor gravado pelo do pacote com o mesmo papel; o que o pacote não traz continua o gravado.

Papéis: `default` (a seta), `pointer` (a mãozinha), `text`, `grab`, `grabbing`, `crosshair`, `context-menu`, `not-allowed`, `copy`,
`alias`, `vertical-text`, `col-resize`, `row-resize`, `n-resize`, `s-resize`, `e-resize`, `w-resize`. `ew-resize` e `col-resize` valem um pelo
outro, e `ns-resize` e `row-resize` também (um pacote com só `ew-resize` troca o `col-resize` gravado). `help` é aceito, mas o macOS
não grava esse cursor: ele nunca aparece.

```json
{"name": "Meu cursor", "author": "opcional",
 "cursors": {"default": {"file": "default.svg", "hotspot": [0.1, 0.1], "height": 24},
             "pointer": {"file": "pointer.svg", "hotspot": [0.4, 0.2]}}}
```

- `file`: a imagem, dentro da pasta (sem subpastas). Só `cursors` é obrigatório; papel que o Foca não conhece é ignorado.
- `hotspot`: o ponto de clique, em fração da imagem de 0 a 1 (origem em cima à esquerda): `[0.5, 0.5]` é o meio. Sem ele: `[0, 0]`
  em `default`, `context-menu`, `copy`, `alias` e `help`; `[0.5, 0.5]` nos outros.
- `height`: a altura em pontos (a largura segue a proporção da imagem). Sem ela, a altura do cursor do macOS daquele papel, para o
  pacote ter o tamanho dos gravados; o tamanho do vídeo todo ainda se ajusta em `cursor.size`.
- Desenhe o SVG com um `viewBox` justo ao cursor, sem margem: o hotspot é fração da imagem inteira.
- Sem `cursor.json`: o papel sai do nome do arquivo (`pointer.png`); um nome que não é papel vira `default` (o primeiro, se houver
  vários), com o hotspot padrão acima. O nome do estilo é o da pasta (ou do arquivo).
- Erros em português: pasta sem PNG nem SVG, `cursor.json` inválido ou sem nenhum papel conhecido, arquivo que falta, hotspot ou
  `height` fora do intervalo.

No editor, o "+" do Estilo, na aba Cursor, traz uma pasta ou imagens soltas; o "×" ao passar o mouse tira da biblioteca (os vídeos
que o usam guardam a cópia deles). Escolher Sistema, Moderno ou Ponto volta ao desenhado (`cursor.pack` some).

## Pacote de efeito de clique

Um efeito de clique próprio: uma **animação com transparência** que o Foca toca inteira, uma vez, a cada clique, no ponto do
clique (um clique duplo toca duas, uma por clique). Faça em qualquer ferramenta (ChatGPT, Claude, After Effects…): por exemplo a
palavra "クリック" colorida subindo e sumindo. O Foca **lê** o arquivo (ImageIO) e só grava ao juntar quadros PNG soltos.

Formatos, nesta ordem de preferência: **JPEG XL animado (`.jxl`)**, **WebP animado (`.webp`)** e **PNG animado (`.png`, APNG)**.
Sem GIF, MP4 ou Lottie. O macOS pode ler só o primeiro quadro de um JXL: o Foca confere ao importar e recusa o arquivo de um quadro
só ("Este JXL abriu parado…"); aí exporte em WebP ou PNG animado.

O pacote é um arquivo solto (o nome do efeito sai do nome do arquivo), uma pasta com o arquivo e um `click.json` opcional,
ou uma pasta de quadros PNG parados que o Foca junta ao instalar (*Criar um efeito do zero*, abaixo):

```json
{"name": "Clique anime", "file": "clique.jxl", "anchor": [0.5, 0.5], "size": 0.2}
```

- `file`: a animação, dentro da pasta. Sem ela, o primeiro arquivo `.jxl`, `.webp` ou `.png` da pasta, nessa ordem.
- `anchor`: o ponto da animação que fica sobre o clique, em fração da imagem de 0 a 1 (origem em cima à esquerda). Padrão `[0.5, 0.5]`,
  o centro. Para algo que sobe a partir do clique, use `[0.5, 1]` (a base da imagem no clique).
- `size`: a altura da animação em fração do lado menor do vídeo. Padrão `0.2`. A animação acompanha o zoom como os efeitos desenhados.
- O tempo de cada quadro vem do próprio arquivo; sem tempo, 1/30 s. A animação dura a soma deles.
- O Foca lê até 120 quadros (4 s a 30 por segundo), de no máximo 512 px no lado maior (o resto é descartado): mantenha a
  animação pequena.
- `fps` (só para uma pasta de quadros PNG soltos): quadros por segundo ao juntar, de 1 a 60; padrão 30.
- `tint` (padrão `false`): `true` quando a animação é desenhada em **branco** (ou em cinzas, para sombra e brilho). O Foca a pinta
  com a cor do efeito (`cursor.clickColor`, a grade de cores do painel): o branco vira a cor e o cinza um tom mais escuro dela;
  a transparência fica. Sem `tint`, a animação traz as próprias cores e a grade de cores fica travada. Para um efeito que a
  pessoa vai querer em várias cores, faça em branco com `"tint": true`. Exemplo: `docs/exemplos/clique-branco`.
- Erros em português: pasta sem animação, `click.json` inválido, arquivo que falta ou de outro formato, `anchor` ou `size` fora do
  intervalo, animação de um quadro só.

No editor, a fileira do desenho do efeito (aba Cursor) começa com o "+", que traz o arquivo ou a pasta; os pacotes ficam depois dos
três desenhados, com um quadro da animação (ao passar o mouse ela toca) e o "×" que tira da biblioteca (os vídeos que o usam guardam
a cópia). Escolher Ondas, Ponto ou Faíscas volta ao desenhado (`cursor.clickPack` some).

**Criar um efeito do zero** (para o agente): não escreva código de animação. Desenhe os quadros em PNG com fundo
transparente (SVG convertido, CoreGraphics, Pillow, o que tiver), todos do mesmo tamanho e no máximo 512 px no lado maior,
numa pasta com o nome do efeito, numerados na ordem (`001.png`, `002.png`…; a ordem é a natural do nome, então `2` vem antes
de `10`). Ponha um `click.json` com `fps` (de 1 a 60, padrão 30) e, se precisar, `anchor`, `size` e `tint`. Rode
`foca click add <pasta> <gravação>`: o Foca junta os quadros num PNG animado (`<pasta>.png`, e o `click.json` passa a apontar
para ele), instala na biblioteca e escolhe na gravação. Quadros de tamanhos diferentes, mais de 120 ou `fps` fora do
intervalo dão erro dizendo qual, e nada é instalado. Confira com `foca frame` logo depois de um clique; para mudar, refaça os
quadros e rode o `click add` de novo (o de mesmo nome é trocado). Um efeito curto e leve lê melhor: 10 a 20 quadros, 0,3 a 0,6 s.

## Formato

A proporção é a única escolha de formato, e são cinco (no editor, o botão no topo do vídeo; o 4:3 saiu): Automático, 16:9, 1:1, 4:5 e 9:16. O 9:16 é o layout do celular; as outras quatro usam o layout do Original, com a tela inteira encaixada no quadro e o fundo (`background`, com `blur`) nas faixas que sobram. O que aparece em cada trecho vem das fontes por trecho (abaixo).

| | Tela e câmera ligadas | Só a tela | Só a câmera |
|---|---|---|---|
| Automático, 16:9, 1:1, 4:5 (`auto`, `wide`, `square`, `portrait`) | A tela, com você numa bolha no canto. | A tela. | Você, ocupando o vídeo todo. |
| Vertical (`vertical`, 9:16) | Depende de `frame.verticalLayout` e `frame.fillsScreen`. `split`: você num bloco de `cameraShare` da altura (em cima, ou embaixo com `cameraOnTop` falso) e a tela no resto; a legenda na emenda. `bubble` (padrão): você numa bolha sobre a tela. Com `fillsScreen` (padrão), a tela cobre a área da margem (ou o resto do bloco) e desliza atrás do mouse; sem ele, a tela inteira, sem corte, centrada nessa área, e os zooms aproximam dentro dela. | A tela cobrindo a área da margem (`fillsScreen`) ou inteira no meio dela; o fundo (`background`) na margem e, sem `fillsScreen`, também em volta da tela. | Você, com o corte seguindo o seu rosto. |

No Original, o vídeo tem o tamanho da tela gravada; numa gravação de janela, o do **monitor** onde ela estava: a
janela entra encaixada no quadro (com `spacing`, 25% por padrão) e em volta aparece o fundo, nada além do app. Uma
gravação de janela de antes, sem o tamanho do monitor (`recording.json` sem `displayPixelWidth`), segue no tamanho da
janela. Nas outras proporções a tela guarda os mesmos pixels do Original: o quadro cresce no lado em que ela encosta
(gravação 2940×1912 a 1080: Automático 1660×1080, 16:9 1920×1080, 1:1 1660×1660, 4:5 1660×2076; o 9:16 continua 1080×1920),
e o lado menor nunca passa de 2160. Um `edits.json` ou estilo com `classic` (4:3), ou qualquer valor desconhecido, abre no Automático.

No vertical a tela desliza para os lados atrás do mouse e também aproxima nos zooms, como no Original. Gravação nova começa no Original. Cortes, legendas e zooms feitos à mão ficam ao trocar a proporção: grave uma vez, exporte para o
YouTube e depois para os shorts.

## Fontes por trecho

Tela, câmera, som da tela e microfone são gravados separados e se ligam ou desligam: só você para apresentar, só a
tela, sem o som do sistema, sem a sua voz. Tudo começa ligado. Quando duas regras discordam, vale a mais forte (a
lista vai da mais forte para a mais fraca):

1. **Inegociáveis** (sempre ligadas, sem controle): o cursor é redesenhado na renderização (o vídeo nunca grava o
   cursor; o estilo sistema, moderno ou ponto se escolhe) e a bolha da câmera sai da frente do cursor.
2. **Trecho**: a escolha de um trecho (`foca source <gravação> <fonte> on|off <início> <fim>`) ganha de tudo abaixo.
   Fica em `keep[i].sources` e segue o trecho nos cortes.
3. **Faixa com a fonte desligada** (`foca source <gravação> <fonte> off`, sem tempos): a fonte sai de `shown` no `edits.json`.
4. **Câmera automática** (`foca auto-camera <gravação> on|off`): regra do vídeo todo, que desliga a tela onde ela fica
   parada e deixa só você. Só age quando tela e câmera estão ligadas na faixa. Cada ponto é um trecho de verdade,
   marcado `still` em `keep` (`foca info` lista os índices em `still`): para desligá-la num ponto só, ligue a tela nele
   (`foca source <gravação> screen on <início> <fim>`); no editor, é a chave **Tela** no painel do trecho (duplo clique nele). Desligar a
   regra não desfaz os cortes: os trechos ficam e mostram a tela.
5. **Padrão da faixa**: tudo ligado.

- Tela desligada com a câmera ligada: só você, no lugar da tela. Câmera desligada: só a tela. As duas ligadas: o
  jeito da proporção (bolha no horizontal, câmera em cima no vertical). A troca entre esses planos é um dissolver curto.
- Tela e câmera nunca somem juntas: desligar uma (na faixa ou no trecho) liga a outra; se mesmo assim as duas ficarem
  desligadas num instante, sobra a tela.
- Em todo instante aparece a tela ou a câmera. A aparência do apresentador (`camera.look`) é a regra do vídeo todo:
  `hidden` e `orb` tiram a câmera, abaixo do trecho e da faixa desligada (um trecho com `camera` ligado à mão a mostra;
  desligar a tela num trecho, ou na faixa, liga a câmera ali) e a câmera automática não age. Do mais forte ao mais fraco:
  o trecho, a faixa com a fonte desligada, a aparência, a faixa ligada. Com `hidden` ou `orb` e a tela ligada na faixa,
  `foca source <gravação> camera on` na faixa é recusado (não teria o que ligar). O orbe nunca aparece sozinho: vai sobre a tela, no lugar da câmera. Sem
  câmera gravada, a tela não se desliga (`foca source` recusa `screen` e `camera`), e só valem `orb` (`standard` e `soft`
  também viram o orbe) e `hidden`. Gravada só a câmera, ela é o vídeo o tempo todo, em qualquer aparência.
- **Igualar ao vídeo:** `foca source <gravação> <fonte> track` apaga as escolhas dos trechos para essa fonte, e
  todos voltam a seguir a faixa. No editor, a chave da fonte (aba Apresentador ou Som) mostra "N trechos com escolha própria" quando há escolhas.
- Som desligado entra e sai em 30 ms, sem estalo.
- Um trecho duplicado divide o liga/desliga com o original (são o mesmo tempo da gravação).
- Exemplo de short: `foca source <gravação> screen off 0 6` deixa só você no gancho (a câmera enche o quadro); depois a tela entra. Numa gravação sem câmera isso não existe: a tela é o vídeo.
- Tela parada: sem clique, tecla, mouse andando, imagem mudando nem som da tela, por pelo menos 15 s (o microfone não
  conta: falar para a câmera é quando ela deve aparecer). A câmera automática liga com `foca auto-camera <gravação> on`
  (vem ligada em gravação nova com câmera; num `edits.json` antigo vem desligada). Para mostrar a tela num
  momento em que a fala a aponta, religue só ali: `foca source <gravação> screen on <início> <fim>`.

## Como trabalhar

### Pedidos comuns

Para o que a pessoa pede sempre, o processo já está decidido: siga-o em vez de inventar outro. **O `foca` primeiro:**
ele faz o trabalho mecânico na hora e sem gastar tokens (transcrever, cortar silêncios); o seu trabalho é
revisar e decidir. Faça só a pergunta da coluna do meio, e só se o pedido ainda não respondeu.

| Quando a pessoa pede | Pergunte antes | O processo |
|---|---|---|
| "corta os silêncios", "tira as pausas" | nada | `foca cut-silences <gravação>` (0,8 s); "mais seco", "mais agressivo": `0.5`. Diga quanto o vídeo tinha e quanto ficou. |
| "gera a legenda", "legenda isso" | nada | `foca transcript <gravação>` (transcreve se ainda não há), depois *Corrigir a legenda*. |
| "corrige a legenda" | nada | *Corrigir a legenda*. |
| "edita o vídeo inteiro", "deixa pronto" | nada | *Editar o vídeo inteiro*. |
| "faz um short", "passa pra vertical" | "Escolho o trecho ou você já tem um?" | *Achar shorts num vídeo longo*; só vertical: `foca aspect <gravação> 9:16` e `foca frame` para conferir. |
| "revisa os zooms", "esse zoom tá errado" | nada | *Revisar os zooms* (com "esse", `foca context` primeiro). |
| "exporta" | nada | `foca export <gravação> <saída.mp4>`; para o vertical, `--aspect 9:16`. |
| "faz um gif" | nada | `foca export <gravação> <saída.gif>`; o GIF sempre cabe em 10 MB (o Foca escolhe tamanho e fps), então para um trecho curto, use `--start` e `--end` (abaixo). |
| "faz um JPEG XL animado de 0:12 a 0:20" | nada | `foca export <gravação> <saída.jxl> --start 12 --end 20`. Para tocar uma vez, acrescente `--loop off`. |
| "faz um GIF de 0:12 a 0:20" | nada | `foca export <gravação> <saída.gif> --start 12 --end 20`: é o tempo do **vídeo editado**; veja os tempos com `foca timeline`. O GIF vai até 20 s (o editor não deixa mais) e tem de caber em 10 MB: diga o tamanho, o fps e o peso que a resposta trouxe em `gif`, e se `fits` vier falso, proponha um trecho menor ou MP4. |
| "esse", "aqui", "daqui pra frente" | nada | `foca context` (abaixo) e então o pedido. |

### Mudar o visual e os ajustes

Tudo o que a pessoa ajusta no inspetor do editor se ajusta daqui. **Nunca invente um formato:** para fundo, cursor e
efeito de clique há um comando e um padrão (abaixo); para o resto, `foca set` no campo da tabela. Depois de mudar,
confira com `foca frame <gravação> <rascunho>/v.png <segundo>` e diga à pessoa o que mudou.

| Quando a pessoa pede | Pergunte antes | O processo |
|---|---|---|
| "fundo vermelho", "põe a cor #1E1E2E" | nada | `foca background <gravação> color '#RRGGBB'` (nome de cor vira o hex mais comum dela). |
| "faz um degradê de roxo pra azul" | nada | `foca background <gravação> gradient '#…' '#…' [--angle 135]`, de 2 a 5 cores. |
| "usa essa imagem / esse vídeo de fundo" | nada | `foca background <gravação> image <arquivo>` ou `video <arquivo>` (o vídeo toca em loop, mudo). |
| "volta o fundo de antes", "fundo padrão" | nada | `foca background <gravação> default`. |
| "cria um cursor novo", "um cursor de mão roxa" | "Só a seta ou também a mão e o texto?" | *Criar um cursor*, abaixo. |
| "cria um efeito de clique" | nada | *Criar um efeito de clique*, abaixo. |
| "desfoque em 30%", "margem 25%", "cursor maior", qualquer controle | nada | `foca set <gravação> <campo> <valor>`, pela tabela abaixo; vários pares numa chamada. |
| "legenda em Georgia, maiúscula, letra amarela" | nada | `foca set <gravação> captions.font Georgia captions.uppercase true captions.textColor '#FFD133'` (os campos de "Criar estilo", abaixo) e `foca frame` para conferir. |
| "guarda esse estilo de legenda", "usa o estilo 2" | nada | `foca captions <gravação> style add` guarda o visual de agora na galeria; `foca caption-styles` lista; `foca captions <gravação> style 2` aplica. |

**Como a interface mostra cada valor.** Onde a tabela diz %, o valor do JSON é o número da tela dividido por 100
(Suavidade 60% = `0.6`). O Desfoque do fundo vai de 0 a 8 na tela: "desfoque em 30%" é 30% do máximo, `2.4`.
Fique nos valores da tabela: alguns campos o Foca prende no intervalo, outros aceitam o que vier; a resposta do
`foca set` diz o que ficou gravado. No zsh, ponha entre aspas simples o caminho com colchetes (`'keep[0].transition'`) e a cor
com `#` (`'#FF0000'`).

| Na interface | Campo | Valores |
|---|---|---|
| Cena › Desfoque do fundo | `frame.blur` | 0 a 8 |
| Cena › Margem (os 4 lados juntos) | `frame.spacing.top`, `.bottom`, `.left`, `.right` | % (1 = 100%); mude os quatro e `frame.spacingLinked` `true` |
| Cena › Margem › um lado | `frame.spacing.<lado>` e `frame.spacingLinked` `false` | % |
| Cena › Cantos | `frame.radius` | % do lado menor, 0 a 0,5 |
| Cena › Sombra | `frame.shadowStrength` | %, 0 desliga |
| Cena › Recortar | `frame.crop.top`, `.bottom`, `.left`, `.right` | % do lado, 0 a 0,5 |
| Cena › Fundo | desligado: `frame.spacing` zerado no `auto` (ver `frame.backgroundLayout`); ligar é pôr a margem de volta (padrão 25%: `0.25` nos quatro lados). Gravação nova nasce desligada, com o papel de parede da gravação em `frame.background` | |
| Proporção, no topo do vídeo | `foca aspect` | |
| 9:16 › Tamanho da câmera / Câmera em cima | `frame.cameraShare` / `frame.cameraOnTop` | 0,25 a 0,5 / `true`, `false` |
| Cursor › Mostrar cursor | `cursor.visible` | `true`, `false` |
| Cursor › Estilo | `cursor.shape` (e `cursor.pack` `null` para sair de um pacote) | `system`, `modern`, `dot` |
| Cursor › Tamanho | `cursor.size` | 1 a 3 (×) |
| Cursor › Suavidade | `cursor.smoothing` | % |
| Cursor › Esconder quando parado / enquanto digita | `cursor.hideWhenIdle` / `cursor.hideWhileTyping` | `true`, `false` |
| Cursor › Inclinar ao mover | `cursor.tilts` | `true`, `false` |
| Cursor › Efeito de clique | `cursor.clickEffect` | `true`, `false` |
| Cursor › desenho do efeito | `cursor.clickStyle` (e `cursor.clickPack` `null` para sair de um pacote) | `ripple` (Ondas), `dot` (Ponto), `burst` (Faíscas) |
| Cursor › Tamanho do efeito | `cursor.clickSize` | 0,5 a 2 (×) |
| Cursor › cor do efeito | `cursor.clickColor` | `#RRGGBB` |
| Teclas › Mostrar teclas | `keystrokes.visible` | `true`, `false` |
| Teclas › Tamanho / Distância da borda | `keystrokes.size` / `keystrokes.edgeDistance` | × / % |
| Teclas › Mostrar cliques junto com as teclas | `keystrokes.showClicks` | `true`, `false` |
| Teclas › Juntar repetidas, Tempo na tela, Tempo para sumir | `keystrokes.lineBreakDelay`, `.linger`, `.fadeDuration` | segundos |
| Teclas › Posição | `keystrokes.position` | `topLeft`, `topCenter`, `topRight`, `middleLeft`, `middleCenter`, `middleRight`, `bottomLeft`, `bottomCenter`, `bottomRight` |
| Teclas › Cor | `keystrokes.bezelColor` e `keystrokes.textColor` | `#RRGGBBAA` |
| Apresentador › Aparência | `camera.look` | `standard` (Padrão), `soft` (Esfumada), `hidden` (Ocultar), `orb` (Orbe) |
| Apresentador › Posição / Forma / Tamanho | `camera.position` / `camera.shape` / `camera.size` | `topLeft`, `topCenter`, `topRight`, `middleLeft`, `middleCenter`, `middleRight`, `bottomLeft`, `bottomCenter`, `bottomRight` / `circle`, `square`, `wide`, `tall` / % do lado menor, 0,1 a 0,5 |
| Apresentador › Recortar | `camera.crop.top`, `.bottom`, `.left`, `.right` | fração da imagem da câmera que sai de cada lado, 0 a 0,45 |
| Apresentador › Distância da borda | `camera.edgeDistance` | 0 a 2 (0 encosta a bolha na borda, 1 é a margem de sempre, 2 o dobro) |
| Apresentador › Espelhar, Diminuir durante o zoom | `camera.mirror`, `camera.shrinkWhenZoomed` | `true`, `false` |
| Apresentador › Acompanhar o rosto (Desligado, Suave, Fixo) | `camera.followFace` / `camera.centersFace` | Desligado: `followFace` `false`; Suave: `followFace` `true` e `centersFace` `false`; Fixo: os dois `true` |
| Apresentador › Tamanho no vertical / Cores do orbe | `camera.soloSize` / `camera.auraColors` | % / `["#RRGGBB","#RRGGBB"]` |
| Câmera automática | `foca auto-camera` | |
| Áudio › Volume da voz / do som da tela | `audio.microphoneVolume` / `audio.systemVolume` | % |
| Áudio › Tirar ruído | `foca denoise` | |
| Áudio › Normalizar áudio | `audio.normalize` | `true`, `false` |
| Legenda › Mostrar / Tamanho | `foca captions on\|off` / `captions.size` | × |
| Legenda › Destacar a palavra falada / Cor do destaque | `captions.karaoke` / `captions.highlight` | `true`, `false` / `#RRGGBB` |
| Legenda › Estilo e Inverter | `foca captions <gravação> style` | `classic`, `box`, com `inverted` para trocar as cores; `<n>`, um estilo da galeria |
| Legenda › Estilo › Criar estilo › Fonte | `captions.font` (e `captions.serif` na do sistema) | o nome da família instalada, como no Catálogo de Fontes (`Helvetica Neue`, `Georgia`; maiúsculas não importam); `null` volta à do sistema ("Sistema"; já na do sistema, `null` dá erro e a chamada inteira não grava: mande só o que muda), e aí `captions.serif` `true` é "Sistema com serifa". Fonte que não está no Mac dá erro |
| Criar estilo › Peso / Maiúsculas | `captions.weight` / `captions.uppercase` | `regular` (Normal), `semibold` (Negrito, padrão), `heavy` (Pesado); outro dá erro com os três / `true`, `false` |
| Criar estilo › Letra | `captions.textColor` | `#RRGGBB` (o `#` é opcional; o Foca grava em maiúsculas). As cores da legenda (`textColor`, `strokeColor`, `boxColor`, `highlight`) aceitam também `#RRGGBBAA`; outro formato dá erro |
| Criar estilo › Fundo da frase | `captions.hasBox` | `false` (Borda), `true` (Caixa) |
| Criar estilo › Borda automática / Cor da borda | `captions.strokeColor` | `null` (automática, padrão: a oposta à letra; já automática, `null` dá erro como na fonte) ou `#RRGGBB`; só vale sem caixa |
| Criar estilo › Cor da caixa e Opacidade da caixa | `captions.boxColor` | `#RRGGBB` (opaca) ou `#RRGGBBAA` (o alfa no fim: `CC` é 80%); só vale com caixa |
| Criar estilo › Destaque da palavra | `captions.highlightBox` | `false` (Cor: a palavra muda para `captions.highlight`), `true` (Caixa: a palavra numa caixa de `captions.highlight`, com a letra em `captions.textColor`); aparece com `captions.karaoke` ligado |
| Criar estilo › Adicionar / Estilo n / × | `foca captions <gravação> style add` / `style <n>` / `foca caption-styles remove <n>` | |
| Legenda › Gerar legendas / Apagar | `foca captions <gravação> generate [idioma]` / `foca captions <gravação> clear` | |
| Zoom › Ampliação da faixa | `foca zoom <gravação> scale` | 1,25 a 4 |
| Emenda › Transição / Duração | `keep[n].transition` / `keep[n].transitionDuration` | `none` (Corte), `dissolve`, `fadeBlack` (Preto), `fadeWhite` (Branco), `slide` (Deslizar), `wipe` (Varredura), `zoom`, `blur` (Desfoque) / 0,2 a 1 s (o painel oferece 0,3, 0,5 e 1) |
| Exportar › Formato e codificação da animação | `export.format` | `mp4`, `gif`, `jxl` |
| Exportar › Qualidade máxima | `export.maximumQuality` | `true` ou `false`, só para MP4. Para preservar os detalhes da tela, prefira Original, 60 fps e HEVC. |
| Exportar › Resolução, fps, codec | `export.resolution`, `export.fps`, `export.codec` | `0` (`original`: o tamanho da gravação, padrão), `720`, `1080`, `1440`, `2160` / `24`, `30`, `60` (padrão `60`) / `h264`, `hevc` (padrão) |
| Exportar › GIF › Repetir sem parar | `export.gif.loops` | `true` (padrão), `false`. Vale para GIF e JPEG XL. |

Campo que a tabela não traz: leia `foca edits <gravação>` e a lista de campos em "A pasta da gravação". O `foca set`
recusa os campos que têm comando próprio (proporção, pontas e velocidade dos trechos, zooms, áudios) e diz qual usar.

**Criar um cursor.** Siga o formato de "Pacote de cursor" à risca:

1. Pergunte só se o pedido não disse: a seta (`default`) basta, ou também a mão (`pointer`) e o texto (`text`)?
2. Numa pasta de rascunho com o nome do estilo (ex.: `<rascunho>/Neon`), escreva um SVG por papel, com o nome do papel
   (`default.svg`, `pointer.svg`), `viewBox` justo ao desenho, sem margem, contorno que se veja em fundo claro e escuro.
3. Escreva o `cursor.json` com o `hotspot` de cada um (a ponta da seta, a ponta do dedo) e, se quiser, `height` em pontos
   (a seta do macOS tem cerca de 24).
4. `foca cursor add <rascunho>/Neon <gravação>`: instala na biblioteca (aparece no Estilo da aba Cursor) e escolhe nela.
5. `foca frame` num instante com o cursor parado e num com clique; ajuste e rode o `cursor add` de novo (o de mesmo nome é trocado).

**Criar um efeito de clique.** Siga "Pacote de efeito de clique": desenhe os quadros em PNG transparente, todos do mesmo
tamanho (até 512 px no lado maior), e entregue a pasta deles; o resto está em *Criar um efeito do zero*, no fim daquela seção.

**"Este", "aqui", "agora".** Quando a pessoa fala do que está vendo sem dizer a gravação ou o segundo ("esse zoom
tá errado", "corta daqui pra frente"), rode `foca context`: a seleção diz qual item é e onde mudar no `edits.json`,
e `playhead` diz o segundo. Sem seleção nem editor aberto, pergunte.

**Achar shorts num vídeo longo.** `foca transcript`, escolha trechos de 15 a 60 s que se sustentam sozinhos
(começo que prende, uma ideia completa, fim claro) e proponha à pessoa antes de mudar. Depois: `foca keep`,
`foca cut-silences`, `foca aspect <gravação> vertical` e `foca frame` em
alguns instantes para conferir.

**Revisar os zooms.** O zoom automático segue cliques e digitação; ele erra quando o clique não era o
importante, quando o zoom começa tarde ou acaba cedo, ou quando a ampliação esconde o contexto. Para cada
zoom de `foca edits` (`<rascunho>`: qualquer pasta, como /tmp):

1. `foca events <gravação> <início-2> <fim+2>`: o que a pessoa fez ali.
2. `foca frame <gravação> <rascunho>/z.png <segundo> --raw`: a tela inteira, para ver o que foi clicado ou digitado.
3. `foca frame <gravação> <rascunho>/z.png <segundo>`: o resultado com o zoom.
4. Corrija com `foca zoom <gravação> <n> --x … --y … --start … --end … --scale …` (1,5 a 3 costuma bastar),
   apague com `foca delete <gravação> 'zoom[n]'` ou crie um que faltou com `foca zoom <gravação> add <segundo>`.
   O comando marca o zoom como manual, e o automático não o troca mais.

Confira com `foca frame` de novo depois de mudar. Explique à pessoa o que mudou e por quê.

## Editar o vídeo inteiro

Quando a pessoa pedir "edita o vídeo inteiro para mim", siga este roteiro. Os tempos são todos da gravação, menos
os de áudio e vídeo importados. Trabalhe numa cópia se a pessoa quiser comparar: os comandos mudam o `edits.json`
na hora, e no editor aberto cada mudança vira um passo do Desfazer.

1. **Ler.** `foca info` (duração, câmera, cortes que já existem) e `foca transcript` (frases com `words`). Sem
   legendas, o `transcript` transcreve antes. Anote o assunto, o começo e o fim de cada ideia.
   Num vídeo de mais de uns 5 min a resposta passa do limite de saída; leia em duas etapas. As frases com o
   índice:

   ```
   foca transcript <gravação> | jq -r 'to_entries[] | "\(.key) [\(.value.start)-\(.value.end)] \(.value.text)"'
   ```

   Depois as palavras de um bloco de frases, com o índice:

   ```
   foca transcript <gravação> | jq -r 'to_entries[100:200][] | "\(.key): " + ([.value.words[]? | "\(.text)|\(.start)"] | join(" "))'
   ```

   O índice da frase é o que `foca caption N` e `foca delete` pedem; por isso não serve `.[100:200]`, que o perde.
2. **Achar o que sai**, palavra por palavra nas `words`:
   - gagueira e palavra repetida ("o o", "eu, eu"): corte da primeira até o começo da que fica;
   - frase recomeçada ("então a gente… então o que a gente faz é"): corte a tentativa inteira, do começo dela
     até o começo da frase boa;
   - muleta solta ("é…", "tipo", "né") entre ideias e silêncio longo: `foca cut-silences` resolve a maior parte;
     o resto, à mão;
   - cena ruim: erro na tela, espera de carregamento, janela errada, coisa privada aparecendo. Confira com
     `foca events` e `foca frame --raw` antes de cortar.
3. **Cortar no ponto exato.** `foca cut <gravação> <início> <fim> [<início> <fim>…]`, todos de uma vez. Corte no fim
   da última palavra boa (`end`) até o começo da próxima boa (`start`); deixe uns 0,05 s de folga para não comer
   o começo de uma sílaba. Prefira poucos cortes certos a muitos no limite. Antes, rode `foca cut-silences` se a
   pessoa não pediu para manter as pausas.
4. **Reordenar, se ajudar.** Se algo dito no começo funciona melhor no fim (um aviso, um "inscreva-se", uma
   conclusão adiantada), monte a ordem com `foca keep <gravação> <a> <b> <c> <d>…` (os trechos na ordem final;
   os cortes já feitos dentro deles continuam) ou mova um trecho com `foca move` (use `foca split` antes para
   separar a parte). Só reordene quando o resultado fica claramente melhor, e conte à pessoa.
5. **Câmera automática.** Confira em `foca info` se a regra está ligada (`autoCamera`) e, havendo câmera, ligue com
   `foca auto-camera <gravação> on`. Onde a fala aponta para a tela ("olha aqui", "esse código", "nesse botão"), religue
   a tela só ali: `foca source <gravação> screen on <início> <fim>`. Tela parada nem sempre é tela sem importância; a
   escolha do trecho ganha da regra. Para voltar à regra, `foca source <gravação> screen track`.
6. **Revisar cada zoom** como em "Revisar os zooms": contra `foca events` (o clique ou a digitação que ele mostra) e
   contra `foca frame` com e sem `--raw`. Corrija foco, começo, fim e ampliação com `foca zoom` (a ampliação de todos, com `foca zoom <gravação> scale <v>`); apague o que não
   ajuda e crie o que faltou. Um zoom que caiu num corte some sozinho.
7. **Corrigir a legenda.** A legenda segue os cortes sozinha: a palavra cortada sai da frase, a frase toda cortada
   não aparece e desfazer o corte a devolve. Não reescreva frase para tirar repetição, não apague frase que caiu num
   corte e não mude `--start`/`--end` para esconder palavra cortada. `foca transcript` mostra o texto inteiro com as
   `words`; o que aparece no vídeo está em `foca timeline` (`words`). Corrija nomes, marcas e termos com
   `foca caption <gravação> <n> --text "…"`; ajuste o tempo com `--start`/`--end` só se a frase aparece cedo ou
   some tarde.
8. **Formato e áudio**, se a pessoa pediu: `foca aspect`, `foca source` (só você no gancho), `foca add-audio` com
   `foca fade` e `foca media --volume` para a música ficar embaixo da voz.
9. **Conferir o resultado.** `foca frame` em alguns segundos do vídeo final (começo, cada emenda reordenada, cada
   zoom). Se a pessoa estiver com o Foca aberto, mostre lá: `foca open`, depois `foca seek <gravação> <segundo>
   --play` numa emenda ou `foca select <gravação> 'zoom[n]'` num zoom que você mudou.
10. **Resumir para a pessoa**: quanto o vídeo tinha e quanto ficou (`before` e `duration` das respostas), quantos
   cortes e de quê, o que mudou de ordem e por quê, quais zooms mudaram, o que mudou na legenda, e o que você deixou
   de propósito. Diga que o Desfazer do editor volta cada passo.

Sem palavras (legenda criada antes desta versão ou frase escrita à mão), `words` traz uma frase por item; veja em `foca transcript`, na tabela de comandos, como refazer palavra por palavra.

**Corrigir a legenda.** A transcrição erra nomes, marcas e termos técnicos. Leia `foca transcript`, veja o que
aparece na tela (`foca frame`) para acertar a grafia, e corrija com `foca caption <gravação> <n> --text "…"`.
Corrija só a grafia; a legenda acompanha os cortes sozinha. Diga à pessoa o que trocou.

**Legenda em .srt para outro player.** `foca srt <gravação> export pt-BR pt.srt` (tempos do vídeo editado). No editor,
Exportar salva o vídeo, só o .srt ou os dois.

## A pasta da gravação (`.foca`)

| Arquivo | Conteúdo | Muda? |
|---|---|---|
| `screen.mov` | A tela (ou a câmera, na gravação só da câmera), HEVC, com o áudio do sistema. | Nunca |
| `camera.mov`, `microphone.m4a` | Câmera e microfone, quando gravados. Começam junto com a tela. | Nunca |
| `microphone-clean.m4a` | O microfone sem o ruído de fundo, usado no vídeo com `audio.denoise`. Feito do `microphone.m4a` na primeira abertura ou exportação; apagar faz de novo. | Na primeira abertura |
| `microphone-normalized.m4a`, `microphone-clean-normalized.m4a` | A voz (a original ou a sem ruído) no mesmo volume do começo ao fim, usada no vídeo com `audio.normalize`. Feita ao ligar a opção (ou na exportação), menos de 1 s por minuto; apagar faz de novo. | Ao ligar a opção |
| `faces.json` | Onde o rosto está na câmera, 5 vezes por segundo (`{points: [{t, x, y}]}`), para o corte do Só eu vertical ir atrás dele. Feito na primeira abertura; apagar faz analisar de novo. | Na primeira abertura |
| `events.json` | Mouse, cliques, teclas e cursor de texto (`foca events` mostra o que importa). As teclas digitadas vão com o rótulo (`keyLabel`, ex. `K`, `↩`, `F5`) e os modificadores (`modifiers`, ex. `⌘`, na ordem `⌃⌥⇧⌘`), para as teclas na tela; nada é guardado em campo de senha (entrada segura), e gravação antiga sem rótulo não mostra teclas. Não escreva à mão. | Nunca |
| `desktop.heic` | O papel de parede como estava na tela ao começar a gravar (o dinâmico de noite fica de noite), para o fundo do vídeo. É o fundo padrão; sem ele (gravação antiga), vale o papel de parede de agora. A tela gravada continua com o papel de parede dela. | Nunca |
| `recording.json` | Anotações da tomada (`marks` com `t` e `text`), duração, tamanho em pixels, o que foi gravado (`kind`: `screen`, a tela inteira, `window`, uma janela, ou `camera`, só a câmera: `screen.mov` repete os quadros de `camera.mov`, e `foca source` recusa `screen` e `camera`) e as imagens dos cursores. | Nunca |
| `still.json` | Os trechos de tela parada da câmera automática (`{ranges: [{start, end}]}`, segundos da gravação). Feito na primeira abertura ou exportação com câmera; apagar faz de novo. Serve para cortar e marcar os trechos uma vez (`still` em `keep`); depois disso quem vale são os trechos. | Na primeira abertura |
| `media/` | Músicas, efeitos e vídeos de apresentador importados e as cópias dos fundos; `media/cursors/<nome>/` guarda o pacote de cursor em uso (`cursor.pack`). | Ao importar |
| `library.json` | `title` e `exportedAt` (ISO 8601, `2026-11-17T14:02:29Z`), para a página Início. Campo faltando = sem título / nunca exportada. | Pelo `foca rename`, pela página de projetos e ao exportar |
| `edits.json` | Tudo que se edita. Edite este JSON direto (escrita inteira, não parcial, e depois `foca edits <gravação>`) ou pelos comandos. | Sim |

Campos de `edits.json` (leia com `foca edits` antes e mantenha os campos que não for mudar):

- `keep`: trechos mantidos `[{start, end, speed?, sources?, still?, transition?, transitionDuration?}]` (`still: true`: a tela ficou parada ali, e a câmera automática mostra só a câmera nesse trecho enquanto a regra está ligada e o trecho não escolhe a tela em `sources`) (`speed` só aparece quando o trecho não toca em 1×: mude com
  `foca speed`, que empurra a música; `transition` e `transitionDuration` só aparecem quando a emenda tem
  efeito: valem na emenda **onde o trecho começa**, entre ele e o de antes, então o primeiro trecho não tem emenda, e um
  trecho que continua direto o de antes na gravação também não. `transition` é `none` (corte, o padrão), `dissolve`, `fadeBlack` (preto), `fadeWhite` (branco), `slide` (deslizar), `wipe`
  (varredura), `zoom` ou `blur` (desfoque); `transitionDuration` são segundos centrados na emenda, de 0,2 a 1, padrão 0,5. O vídeo
  não fica mais longo. Um `frame.transition` de edits.json antigo ainda é lido e espalhado em todas as emendas, e não se grava mais),
  **na ordem em que tocam**. `sources` (`{screen?, camera?, system?, microphone?}`, cada um `true` ou `false`) é a escolha do trecho para essas fontes; falta quando o trecho segue a faixa (mude com `foca source`). `volumes` (`{system?, microphone?}`, de 0 a 1) é o volume do som da tela e da voz só naquele trecho, por cima de `audio.systemVolume` e `audio.microphoneVolume`; falta quando segue a faixa (no editor, o painel do trecho no inspetor; o do vídeo todo fica na aba Som). Um trecho pode vir antes de outro que veio
  antes na gravação, e o mesmo trecho pode aparecer duas vezes. Cortar é abrir um buraco aqui; `foca cut`,
  `foca keep` e `foca cut-silences` cortam todas as cópias de um trecho repetido. Mude pelos comandos de trechos:
  na mão, a música não acompanha.
- `zoom`: `[{start, end, x, y, scale, pans, manual, ownScale, fit}]`; `scale`, `pans`, `manual`, `ownScale` e `fit` podem faltar (`[]`, `false`, `1`). `scale` é a ampliação; sem `ownScale`, vale `zoomScale` × `fit`. `fit` é quanto o zoom automático amplia além da faixa para trazer o foco ao meio da tela: só com o tamanho do elemento gravado (`extent` em `foca events`), sobe (até 1,45) com o foco perto da borda e com um botão pequeno, sem cortar o elemento, e desce quando o card em volta do texto (folha, diálogo) não caberia; sem tamanho, fica 1 (só o grupo de cliques que não caberia o baixa). `zoomScale` é a ampliação da faixa (padrão 1,5; `foca zoom scale`).
- `shown`: as fontes ligadas na faixa inteira (`screen`, `camera`, `system`, `microphone`; padrão: as quatro; `foca source` sem tempos liga e desliga; `foca info` (em `edited`), `foca source` e `foca context` devolvem `shown`). `autoCamera`: a regra da câmera automática (`foca auto-camera`).
- `frame`: a Cena do editor (o painel Cena do inspetor mexe exatamente nestes campos).
  - `background`: o fundo. Uma destas formas: `{"gradient":{"_0":"default"}}` (degradê ou arte do Foca, pelo id), `{"color":{"_0":"#RRGGBB"}}`, `{"custom":{"_0":["#RRGGBB","#RRGGBB"],"angle":135}}` (degradê próprio: de 2 a 5 cores igualmente espaçadas e o ângulo em graus, como no CSS: 0 para cima, 90 para a direita, 135 do canto de cima à esquerda ao de baixo à direita), `{"image":{"_0":"file:///…"}}` (imagem) e `{"video":{"_0":"file:///…"}}` (vídeo: em loop, sempre mudo, no tempo do vídeo editado, igual no editor e na exportação; sem o arquivo, ou se ele não abre, aparece um cinza escuro). Ponha a imagem ou o vídeo na pasta `media/` da gravação e aponte para lá: o fundo continua valendo se o arquivo original sair de onde estava. Exceção: o vídeo pode apontar direto para um papel de parede animado do Mac já baixado (`~/Library/Application Support/com.apple.wallpaper/aerials/videos/<UUID>.mov`, ~300 MB: não copie); se o arquivo sumir, o fundo vira o cinza escuro. As galerias da pessoa ficam na pasta `backgrounds/` ao lado das gravações (imagens em `images/`, vídeos em `videos/`, cores e degradês em `gallery.json`).
  - `blur` ("Desfoque do fundo" no painel): o desfoque do fundo (nunca do vídeo gravado), de 0 a 8: o raio num quadro de 640 de largura, escalado para a largura real. Padrão 2.
  - `aspect`: `auto` = Automático, `wide` = 16:9, `square` = 1:1, `portrait` = 4:5, `vertical` = 9:16 (use `foca aspect`); `classic` e valores desconhecidos abrem como `auto`.
  - `verticalLayout` ("Layout" no botão ao lado da proporção, só no 9:16): `bubble` = Flutuante (a câmera numa bolha sobre a tela), `split` = Dividido (a câmera e a tela empilhadas). Padrão `bubble`; valor desconhecido abre como `bubble`; sem o campo (gravação de antes dos layouts), `split` com `fillsScreen` verdadeiro, o visual de antes. Os valores de antes abrem como `fit` = `bubble` com `fillsScreen` falso, `fill` = `bubble` e `split` = `split`, os dois com `fillsScreen` verdadeiro.
  - `fillsScreen` ("Preencher" na chave do botão de layout, só no 9:16): verdadeiro, a tela cobre a área que a margem deixa (no Dividido, o resto do bloco da câmera) e desliza atrás do mouse; falso, a tela inteira cabe nessa área, centrada (padrão), com o fundo em volta, e os zooms aproximam dentro dela sem invadir a câmera. Margem 0 encosta nas bordas (sem fundo) só com `fillsScreen`; sem ele o fundo sempre aparece, e a chave "Fundo" não aparece.
  - `cameraOnTop` (só no `split` com câmera gravada): a câmera em cima (padrão `true`) ou embaixo (`false`). `cameraShare` ("Tamanho da câmera"): a fração da altura útil que ela ocupa, de 0,25 a 0,5 (padrão 1/3; fora da faixa é preso nela). O vão entre as duas partes é a média dos quatro lados da margem.
  - `spacing` ("Margem" no painel; os lados: Em cima, Embaixo, Esquerda, Direita): `{"top","bottom","left","right"}`, o vão entre o vídeo e a borda do quadro. 1 = 100% = 20% do quadro de saída naquele lado (esquerdo e direito sobre a largura, superior e inferior sobre a altura); `left` e `right` vão de 0 a 1, `top` e `bottom` de 0 a 2,5. O vídeo encolhe na área que sobra, sem mudar de proporção, centrado nela. `top` e `bottom` acima de 1 não crescem a margem (ela fica em 100%): viram a posição vertical, o centro mais (`top` − `bottom`) / 2,5 da metade do espaço livre (`top` maior desce o vídeo, `bottom` maior sobe). Padrão: 0,25 nos quatro lados; 0 numa gravação nova da tela ou da câmera, que vai inteira. Numa janela (`kind: window`) o fundo ocupa o monitor inteiro no Original, e a margem é o tamanho dela sobre ele. `spacingLinked` ("Mesma margem nos 4 lados"; padrão `true`, ou `true` quando os quatro são iguais): o painel mostra um slider só; desvinculado, quatro.
  - `crop` ("Recortar" no painel): `{"top","bottom","left","right"}`, de 0 a 0,5: quanto se corta de cada lado da tela gravada antes de ela entrar no quadro (o vídeo mostra só o que sobra; zoom, cursor e cliques seguem a tela recortada). Os dois lados juntos deixam pelo menos 10%. Não vale na gravação só da câmera. Padrão: tudo 0.
  - `radius` ("Cantos" no painel): os cantos do vídeo à mostra, fração do lado menor dele, de 0 a 0,5 (metade: uma pílula); cantos contínuos; 0 quando o vídeo enche o quadro inteiro. Padrão 0,03.
  - `shadowStrength`: a sombra preta do vídeo gravado, de 0 a 1 (padrão 0,6; 0 desliga), em duas camadas, uma larga e uma justa. Vale para toda gravação (tela, janela e câmera), desde que o vídeo não encha o quadro.
  - `backgroundLayout`: a proporção e a margem de quando a chave "Fundo" do painel estava ligada (`{"aspect","spacing","linked"}`), que voltam quando ela liga de novo. "Fundo" desligado é `spacing` zerado no `auto`, ou no `vertical` com `fillsScreen` verdadeiro; para o agente, basta gravar os dois. Com o fundo desligado, `blur`, `radius` e `shadowStrength` ficam travados no painel e fora do vídeo, mas guardam o valor: não zere esses campos.
  - Um `edits.json` de antes da Cena, com `backgroundBlur`, `padding`, `cornerRadius` e `shadow`, abre com o mesmo visual: `padding` (fração do lado menor) vira `spacing` por lado (supondo o quadro de 16:9 no Original), `cornerRadius` vira `radius`, `shadow` vira `shadowStrength`, e `backgroundBlur` (0 a 1, fração do lado menor) vira `blur`. O Foca grava só os campos novos.
- `cursor`, `camera`, `export`: estilo do cursor (o padrão das gravações novas: `size` `1.5`, seta moderna, `smoothing` `0.6`, `hideWhenIdle`, `hideWhileTyping` e `tilts` ligados e as faíscas cinza em 1×; efeito de clique: `clickEffect` liga e desliga; `clickStyle`, o desenho: `ripple` (um anel fino que se abre), `dot` (um disco que cresce e some) ou `burst` (padrão: oito faíscas que disparam do centro para fora); todos crescem de dentro para fora, e cada clique toca o efeito inteiro, então um clique duplo mostra dois e um triplo, três; `clickColor`, a cor em `#RRGGBB` (padrão `#B4B4BA`, cinza; as da aba Cursor são cinza, `#FFFFFF`, `#0A84FF`, `#FF453A`, `#FFCC0A`, `#30D158`, `#BF5AF2`, `#FF6482`, `#40D6C0` e `#FF9F0A`, mas qualquer cor vale). O efeito aparece no lugar exato do clique, mesmo com `visible` desligado, e igual no editor e na exportação. Um `edits.json` de antes, com `clickEffect: true` (o disco) abre como `dot` cinza, com `clickRing: true` (o anel amarelo) como `ripple` `#FFCC0A`, e com os dois, `ripple`; o `target` (alvo) saiu e abre como `ripple`; o Foca grava só os campos novos, sem `clickRing`. Valor de `clickStyle` desconhecido volta a `ripple`. Um `edits.json` de antes de `clickEffect`, `clickStyle`, `hideWhenIdle` ou `tilts` abre com o que era: desligado e `ripple`. `pack`: o pacote de cursor em uso (o nome da pasta em `media/cursors/`, ver "Pacote de cursor"; falta = vale `shape`; `foca cursor add` escreve e copia a pasta). `clickPack`: o pacote de efeito de clique em uso (o nome da pasta em `media/clicks/`, ver "Pacote de efeito de clique"; falta = vale `clickStyle`; com ele a cor `clickColor` não se aplica; `foca click add` escreve e copia a pasta). `clickSize` ("Tamanho do efeito"): multiplica o tamanho do efeito de clique, desenhado ou de pacote, de 0,5 a 2; padrão `1`. `tilts` ("Inclinar ao mover"): o cursor inclina para o lado em que anda (o corpo fica para trás da ponta), mais quanto mais rápido, até 15°, e ao parar volta reto com um balanço curto; padrão `true`. `hideWhileTyping`: o cursor some depois de duas teclas de digitação seguidas, a menos de 1 s uma da outra, e volta quando o mouse anda de verdade ou clica; padrão `true` nas gravações novas, e um `edits.json` de antes do campo abre com `false`), bolha da câmera (`look`, a Aparência da seção Apresentador do inspetor: `standard` (padrão, a borda nítida), `soft` (a borda esfumada, que some aos poucos no fundo, sem sombra), `hidden` (sem a câmera no vídeo) ou `orb` (sem a câmera, com o orbe que pulsa com a voz do microfone sobre a tela, no lugar da bolha; só vale com microfone, e nunca numa gravação só da câmera). O orbe só enfeita: nunca aparece sozinho. É a regra do vídeo todo: não troque por trecho; ligar e desligar a câmera num trecho continua sendo `foca source <gravação> camera on|off <início> <fim>`, e o trecho ganha da regra. `position`: o lugar da bolha (e do orbe) numa grade 3×3, a 24 pt da borda; quando o mouse para sobre ela por 0,3 s (passar por cima ou o zoom arrastar o cursor por ela não conta), ela desliza para a borda oposta: do meio de um lado para o outro lado, do topo para baixo e de baixo para o topo, do centro para o topo, e do canto pelo lado mais curto do vídeo (cima ↔ baixo no 16:9 e no 1:1, esquerda ↔ direita no 4:5 e no 9:16). `shape`: `circle`, `square` (quadrado arredondado), `wide` (retângulo largo arredondado, 16:9 com a mesma área do quadrado) ou `tall` (retângulo alto arredondado, 9:16 com a mesma área). `crop`: a parte da imagem da câmera que vale na bolha, no vídeo só com a câmera e no 9:16 Dividido, em frações de cada lado (`top`, `bottom`, `left`, `right`, de 0 a 0,45; o que passa disso é preso), na imagem como foi gravada, sem espelhar; tudo 0 é a imagem inteira, o padrão. Um `edits.json` de antes abre assim: `show` (`camera`, `cameraAndAura` ou o `"aura"` mais antigo) vira `standard`, porque o contorno da aura em volta da câmera saiu (numa gravação sem câmera, `standard` é o orbe, que ela já mostrava); `corner` vira o `position` de mesmo nome; `roundedRect` vira `square`. Pedidos com o que saiu (`foca set` com `camera.show`, `camera.corner` ou `camera.shape roundedRect`) dão erro com o caminho novo. `auraColors`: as duas cores do degradê do orbe, `["#RRGGBB", "#RRGGBB"]`; `followFace`: na bolha e no vertical só com a câmera, o corte vai atrás do rosto, sem sair do `crop`, padrão `true`: o rosto balança à vontade dentro de metade do pedaço da câmera que aparece sem mexer o corte; passou disso, o corte anda junto (lê o rosto 0,25 s à frente, sem ficar para trás) e, quando o rosto para depois de andar, volta a centrá-lo; `centersFace` (o nível Fixo de "Acompanhar o rosto", só com `followFace`): o rosto fica no meio o tempo todo, sem folga, só sem o tremido da detecção, padrão `false`; `soloSize`: o tamanho da câmera quando só ela aparece no vertical (9:16), de 0 a 1, padrão `1`: 1 preenche o quadro; menos, ela encolhe até a largura do vídeo (16:9, no meio, cantos arredondados) sobre preto liso; `mirror` vale em todos e o Original não muda), exportação (`export`: `format` `mp4` (padrão) ou `gif`; `resolution` `0` = `original` (padrão), o lado menor da gravação, ou `720`, `1080`, `1440`, `2160`; `fps` `24`, `30` ou `60` (padrão `60`; um valor fora disso abre na escolha mais próxima); `codec` `h264` ou `hevc` (padrão); `gif`: só `loops`, `true` (padrão: repete sem parar) ou `false` (toca uma vez); o tamanho e o fps do GIF o Foca escolhe ao exportar, para caber em 10 MB, e um `size` ou `fps` de um `edits.json` de antes é ignorado; campo que falta abre com o padrão).
- `keystrokes`: as teclas apertadas, como uma pilha de até 3 pílulas por cima do vídeo (a mais nova na posição escolhida, as outras se afastando da borda, cada uma some no seu tempo). O que aparece é uma regra só, sem opção: atalho (com ⌘ ou ⌃, e o ⇧ junto: `⇧⌘A`, `⌃⇧C`) e tecla especial (⎋, ↩, ⌤, ⇥, ⌫, ⌦, Espaço `␣`, setas, ↖ ↘, ⇞ ⇟ e F1–F20, com ou sem modificador) aparecem sempre; letra, número e pontuação sem ⌘ nem ⌃ (com ou sem ⇧ ou ⌥) são texto num campo de texto e não aparecem (o zoom já acompanha o que se digita), mas fora de um campo são atalho do app e aparecem (`K` pausa o vídeo, `/` busca, `⌥E`). Campo de texto é o cursor de texto (`caret` no `events.json`) andar até 0,3 s depois da tecla ou ter sido lido até 3 s antes, ou outra tecla de texto a menos de 0,5 s (digitação seguida). Gravação sem nenhum `caret` nem `role` nos cliques (sem Acessibilidade) não diz onde se digitava: aí letra, número e pontuação nunca aparecem. A mesma pílula apertada de novo antes de `lineBreakDelay` sobe um contador (`⌫ ×10`, `⌘Z ×3`, `␣ ×4` no espaço entre palavras); o texto escondido não quebra a contagem. Modificador apertado sozinho (só ⇧) não aparece: a gravação não guarda. Campos: `visible` (padrão `true`), `size` (de 0,5 a 2; padrão `1`), `position` (a grade 3x3: `topLeft`, `topCenter`, `topRight`, `middleLeft`, `middleCenter`, `middleRight`, `bottomLeft` (padrão), `bottomCenter`, `bottomRight`), `edgeDistance` (de 0 a 2; padrão `0.25`: multiplica a distância da pílula até a borda do vídeo, 0 encosta nela, 1 é a distância de antes). Um `keystrokes` salvo antes deste padrão, sem `position` ou sem `edgeDistance`, abre onde estava: `bottomCenter` e `1`. Tempos, em segundos: `lineBreakDelay` ("Juntar repetidas", de 0,2 a 3; padrão `1`: o intervalo em que a mesma tecla de novo ainda sobe o contador), `linger` (de 0,5 a 5; padrão `1.5`: quanto a pílula fica depois da última tecla) e `fadeDuration` (de 0 a 1,5; padrão `0.3`: o sumiço; 0 some na hora). Cores em texto `#RRGGBBAA` (o alfa é opcional e o padrão é opaco): `bezelColor` (o fundo, padrão `#000000BF`, preto a 75%) e `textColor` (a letra, padrão `#FFFFFFFF`); para o tema claro de antes, `#FFFFFFE6` e `#000000FF`. `showClicks` (padrão `false`): os cliques do mouse também viram pílula ("Click", "Double Click", "⌘ Click", em inglês como os atalhos do macOS), com o mesmo contador; o efeito no lugar do clique é `cursor.clickEffect`. Um `edits.json` de antes, com `theme` (`light` vira o fundo branco e a letra preta), abre igual; `display`, `applyModifiers` e `onlyShortcuts`, de quando havia os modos "Mostrar" e "Aplicar modificadores", abrem e são ignorados, e `foca set` neles dá erro dizendo que a opção não existe mais. O Foca grava só os campos novos. A gravação guarda todas as teclas e cliques, então trocar qualquer um desses campos vale para o vídeo inteiro. Aparece igual no editor e na exportação; gravação sem teclas guardadas (antiga, ou digitada em campo de senha) não mostra nada, e as gravações de antes dos modificadores mostram os cliques sem eles ("Click", nunca "⌘ Click").
- `audio`: `systemVolume`, `microphoneVolume` (volume da voz), `denoise` (a voz gravada sem o ruído de fundo; padrão `true`), `normalize` (a voz no mesmo volume do começo ao fim, perto de −16 LUFS; ligada nas gravações novas e desligada nas de antes do campo; desligue com `foca set <gravação> audio.normalize false`), `fadeIn` e `fadeOut` (o som da gravação sobe no começo e desce no fim do vídeo).
- `sounds`: `[{file, start, offset, length, volume, lane, fadeIn, fadeOut, presenter?}]` (`fadeIn`/`fadeOut`: segundos em que o som sobe no começo e desce no fim): clipes de `media/` por cima do vídeo (com `presenter` quando há imagem, incluindo a escolha de voz e a referência de sincronia); `start` é o segundo **do vídeo editado** (cortar, apagar ou aparar trechos antes dele o puxa junto, para continuar sobre o mesmo conteúdo; o que ficaria no fim do vídeo ou depois dele vai para logo antes do fim, e o que passaria a encavalar com outro clipe da mesma faixa vai para a faixa livre seguinte (`lane` muda); mudar a ordem dos trechos não o move), `offset` é de onde do arquivo começa, `length` quanto toca e `lane` a faixa na linha do tempo (0, 1, 2…; faixas diferentes tocam juntas).
- `captions`: `visible`, `spoken` (idioma da fala), `language` (o mostrado, o mesmo de `spoken`), `size`, `karaoke` (destaca a palavra falada), `highlight` (a cor dela, `#RRGGBB`; padrão `#FFD133`, amarelo), `textColor` (a letra, `#RRGGBB`; padrão `#FFFFFF`), `strokeColor` (a borda fina em volta da letra, sem caixa, `#RRGGBB`; falta = automática, a oposta à letra), `hasBox` (a frase numa caixa no lugar da borda; padrão `false`), `boxColor` (a cor da caixa, `#RRGGBB` ou `#RRGGBBAA`; padrão `#000000CC`), `serif` (a letra do sistema com serifa; padrão `false`; não vale com `font`), `font` (a família instalada no Mac, como `Georgia`; falta = a do sistema; se a família sumir do Mac, a legenda sai na do sistema), `weight` (`regular`, `semibold` ou `heavy`; padrão `semibold`), `uppercase` (a frase em maiúsculas; padrão `false`), `highlightBox` (a palavra falada numa caixa da cor do destaque, no lugar de só mudar de cor; padrão `false`). Esses nove campos são o visual que um estilo guarda (`look` em `foca captions <gravação> style` e `foca caption-styles`); `position` (`{x, y}`, o centro da legenda no vídeo de 0 a 1 com origem em cima, para todos os formatos; sem ele, o lugar padrão de cada formato), `tracks` (`{idioma: [{start, end, text, words, source}]}`; `source` é `microphone` ou `system`, e falta em legenda de antes dela). `words` (`[{text, start, end}]`, tempo da gravação) vem da transcrição e pode faltar; sem `words`, ou quando as palavras juntas com espaço não são o `text`, o karaokê estima o tempo de cada palavra dividindo `start`–`end` pelo tamanho delas. `foca caption --text` ajusta as `words`; editando o JSON à mão, mantenha uma word por palavra do texto.
- Um `edits.json` feito em outra versão do Foca pode trazer legenda em outros idiomas (`captions.tracks`, `captions.language` diferente de `spoken`), `audio.voice` e `audio.voiceOffset`, e `language` nos `sounds` (voz dublada, com arquivos em `dubs/`). Esta versão guarda tudo isso como está: leia e grave de volta sem apagar nem mudar esses campos.

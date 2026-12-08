# Foca: fatos do produto para a copy do site

Levantado em 03/12/2026, só de leitura, a partir do repositório. Todo fato traz o arquivo de origem entre colchetes.
Os caminhos são relativos à raiz do repositório (`docs/…`, `site/…`).

AVISO que muda o jeito de ler os docs: os arquivos de `docs/funcionalidades/` ainda marcam 2 funcionalidades e dezenas de
trechos como "próxima versão", mas tudo isso JÁ ESTÁ lançado. Conferi nas tags do git: "Cortar pelo texto", "Duplicar",
"Aparência clara ou escura", "Ampliação própria" do zoom, "Criar estilo" de legenda, "Dividir na agulha", "Juntar com a
próxima", "Distância da borda" e "Restaurar" existem no código já na v0.3.0 (1º/12/2026), e o changelog da 0.3.0 e da
0.3.1 os cita. Trate "próxima versão" nesses docs como "lançado na 0.3.0 ou 0.3.1". Fonte: `git grep` nas tags v0.3.0 e
v0.4.1; `docs/funcionalidades/README.md`; `site/public/changelog/index.html`.

## 1. O que é

- Foca grava a tela do Mac e edita o vídeo com zoom automático. Só macOS, Swift nativo, SwiftUI + AppKit, zero
  dependências externas (só frameworks da Apple). [AGENTS.md]
- Frase do README: "Foca is a screen recorder and video editor for the Mac, built so your AI agent can edit the videos
  for you. Record, and the video comes out with zoom where you clicked, a smooth cursor, a nice background and
  captions." [README.md]
- Mecanismo que explica "por que este e não outro": enquanto grava, o Foca anota por onde o mouse andou e o que você
  clicou, digitou e falou; a edição vem dessas anotações. "Porque nenhum editor sabe onde estava o seu mouse nem em qual
  botão você clicou. O Foca sabe, porque gravou isso." [site/i18n/pt-br.json: home.three.lead, home.faq.a10]
- O vídeo bruto nunca é alterado: as edições vão num arquivo ao lado da gravação, então dá para voltar atrás sempre.
  Cada gravação é uma pasta `.foca` em Filmes/Foca. [README.md, AGENTS.md]
- Marca: a foca (animal) e, em português, "foco". Mundo visual: Ártico calmo, gelo, céu de amanhecer. Cores Gelo,
  Tinta do mar, Glaciar. [docs/site-design.md, docs/marca.html]
- Público pensado no plano de design do site: "devs, fundadores e criadores que ganham em dólar e euro e gravam demos,
  tutoriais e vídeos de produto". Esse trecho é de 28/11 e ainda fala em "criar a conta" (já não existe); trate só como
  pista de público. A revisão de copy diz que o público real não foi confirmado. [docs/site-design.md,
  docs/revisao-copy-site.md]

## 2. O que o Foca faz hoje, por ferramenta

Versão atual: 0.4.1. Cada linha: recurso, ganho, versão em que chegou, arquivo.

### Gravar (ferramenta "Gravador")
A foca mora na barra de menus; grava com um atalho; anota cliques e teclas para o editor. [docs/funcionalidades/gravador/index.md]

- Tela inteira, uma janela ou só a câmera, escolhidos pela imagem de cada uma; uma borda de luz marca na tela real o que
  vai entrar. Ganho: nada de gravar a tela toda com notificações quando só queria o navegador. Desde 0.1.0.
  [gravador/gravar-tela-ou-janela.md] Limite: não grava uma área desenhada à mão. Gravando uma janela, o Foca a segue se
  você a arrastar, e ela vem encaixada no monitor com o fundo em volta.
- Câmera, microfone e som do Mac gravados juntos, cada um em arquivo separado. Ganho: baixar a música sem baixar a voz
  depois. Câmera em 1080p. Desde 0.1.0. [gravador/camera-microfone-e-som.md]
- Atalho global: ⌥⇧⌘R começa e para, ⌥⇧⌘P pausa e continua, ⌘N grava de novo o que gravou da última vez. Um clique na foca
  também grava; o tempo gravado aparece ao lado dela. Ao parar, o vídeo abre no editor. Desde 0.1.0.
  [gravador/controles-de-gravacao.md; changelog 0.1.0]
- Contagem regressiva (sem contagem, 3 s que é o padrão, ou 5 s), também em tela externa, e prévia da câmera ao vivo que
  nunca entra no vídeo. Desde 0.1.0. [gravador/contagem-e-espelho.md; changelog 0.3.0]
- Prévia da câmera (só na Aurora, 03/12): lembra o tamanho, redimensiona pela borda mantendo a proporção, imagem de
  espelho, "x" para esconder. [git log 2026-12-03; Sources/Foca/App/CameraMirror.swift]
- Gravação protegida: avisa "Sem som" depois de 3 s de microfone mudo; se o Foca fechar no meio, recupera a gravação na
  próxima abertura; se parar sozinho, salva o que tinha e diz o motivo; com menos de 2 GB livres não começa a gravar.
  Desde 0.2.0. [gravador/gravacao-protegida.md; changelog 0.2.0]
- Permissões: só Gravação de Tela é obrigatória; Acessibilidade (para o zoom saber em que você clicou), Câmera e
  Microfone são opcionais. [README.md]

### Editor (abre sozinho depois de gravar)
"O vídeo abre já editado, com zoom e cursor suave, e você ajusta o resto numa linha do tempo simples."
[editor/index.md]

Zoom e cursor
- Zoom automático: aproxima nos botões, campos, seletores, menus, sliders, caixas e links em que você clica e segue o
  texto enquanto digita, só se movendo perto da borda. Clique solto no vazio não aproxima; clique triplo aproxima de
  propósito. Ganho: tira "uma hora de trabalho para um vídeo de dez minutos". Ampliação padrão 1,5×, de 1,25× a 4×. Funciona
  em vertical. Desde 0.1.0. Limite: precisa da permissão de Acessibilidade; sem ela todo clique conta e o zoom não segue
  a digitação. [editor/zoom-automatico.md]
- Cursor suave: redesenhado nítido em qualquer tamanho, desliza em vez de tremer, esconde ao digitar, inclina ao andar,
  estilo e tamanho à escolha. Desde 0.1.0. [editor/cursor-redesenhado.md; changelog 0.2.0]
- Efeitos de clique: onda, ponto ou faíscas, tamanho e cor à escolha. Desde 0.2.0. [editor/efeitos-de-clique.md]
- Seus cursores e efeitos: uma pasta de imagens vira cursor próprio ou animação de clique. Desde 0.2.0.
  [editor/cursores-e-efeitos-proprios.md]

Teclas, legendas e voz
- Teclas na tela: o Foca guarda as teclas ao gravar sem mostrar nada na sua tela; no editor aparecem como pílulas só os
  atalhos (⌘, ⌃, Esc, Return, setas, F1 a F20…), nunca o texto digitado; a mesma tecla repetida vira contador (⌫ ×10);
  tamanho, cor, posição em grade de nove, distância da borda. Nada guardado em campo de senha. Desde 0.2.0. Limite:
  gravações de antes do recurso não têm as teclas. [editor/teclas-na-tela.md; changelog 0.3.0]
- Legendas automáticas: escritas no Mac, sem internet, palavra por palavra, com a palavra falada em destaque; seguem os
  cortes sozinhas; estilos Clássica e Caixa, Inverter, e estilos próprios (fonte, cor, borda, caixa, destaque); arrastar
  muda o lugar; exporta .srt. Idioma da fala: Detectar, Português, Inglês ou Espanhol. A fala do som do Mac ganha legenda
  própria. Vêm desligadas e só são geradas quando a pessoa clica em Gerar legendas. Desde 0.1.0. Limite: exige macOS 26 ou mais recente. [editor/legendas-automaticas.md]
- Voz limpa: o ruído de fundo (ventilador, ar-condicionado, rua) sai da voz por padrão, com o isolamento de voz do macOS;
  a voz original fica guardada. Leva uns 3 s por minuto de gravação. Só vale para o microfone. Desde 0.2.0.
  [editor/voz-limpa.md]
- Volume da voz e do som do Mac separados, no vídeo todo ou num trecho, com entrada e saída suaves. Desde 0.1.0.
  [editor/volume-da-voz-e-do-som.md]
- Orbe da voz: sem câmera, uma esfera líquida pulsa com a voz sobre a tela. Desde 0.2.0. [editor/aura-da-voz.md]

Cortes e formato
- Cortar silêncios em um clique, sem tirar os momentos em que você mexe na tela; mostra quantos silêncios saem e quanto o
  vídeo encurta antes de cortar; cada silêncio aparece marcado na linha do tempo e um clique o poupa. Desde 0.1.0
  (prévia na timeline desde 0.3.0). Limite: o corte não é automático ao abrir. [editor/cortar-silencios.md; changelog 0.3.0]
- Cortar pelo texto: lê a fala como texto, apaga palavras e o vídeo corta junto, do começo da palavra ao começo da
  seguinte (sem meia sílaba); pausas longas aparecem como "· 1,8 s ·". Nada é apagado sozinho. Desde 0.3.0. Limite:
  precisa das legendas geradas (macOS 26). [editor/cortar-pelo-texto.md; changelog 0.3.0]
- Linha do tempo: abre preenchida; um clique escolhe o item e leva a agulha; botão direito com ações e atalhos; marcar um
  trecho arrastando na onda da voz, ou com I e O, e cortar com X; dividir, aparar, reordenar, duplicar; desfazer em tudo;
  faixa vazia some; forma de onda da voz. Desde 0.1.0, refeita na 0.3.0. [editor/linha-do-tempo.md; changelog 0.3.0]
- Transições entre trechos: oito efeitos (Corte, Dissolver, Preto, Branco, Deslizar, Varredura, Zoom, Desfoque), duração
  0,3 s, 0,5 s ou 1 s; cada peça toca o efeito ao passar o mouse; "N s cortados aqui" com Restaurar. Desde 0.1.0; os 5
  efeitos novos na 0.3.1. [editor/transicoes.md; changelog 0.3.1]
- Velocidade de 0,1× a 20× (e 1,25×, 1,5×) no vídeo todo ou num trecho, com o som no tom certo. Desde 0.2.0.
  [editor/velocidade.md]
- Fontes por trecho: ligar ou desligar tela, câmera, som do Mac e microfone no vídeo todo ou num trecho. Desde 0.1.0.
  [editor/fontes-por-trecho.md]
- Câmera automática: com a tela parada por 15 s (clique, tecla, mouse, imagem e som do Mac parados) o vídeo mostra só a
  câmera; mexeu, a tela volta; cada ponto vira um trecho que dá para desfazer. Desde 0.2.0 (era 4 s, passou a 15 s na
  0.3.0). [editor/camera-automatica.md; changelog 0.2.0 e 0.3.0]
- Câmera que sai da frente: a bolha desliza para o outro lado quando o mouse vai na direção dela e encolhe no zoom;
  aparências Padrão, Esfumada, Ocultar e Orbe; nove posições; círculo, quadrado arredondado, retângulo largo ou alto;
  recortar a imagem; espelhar; acompanhar o rosto. Desde 0.1.0. [editor/bolha-da-camera.md; changelog 0.3.0]
- Proporções: Automático, 16:9, 1:1, 4:5 e 9:16 num clique, mantendo cortes, zooms e legendas de cada versão. Desde
  0.1.0. [editor/proporcoes.md]
- Vertical para o celular (9:16): a tela segue o mouse e a câmera segue o rosto; câmera flutuante ou dividida (em cima ou
  embaixo, 25% a 50% da altura); destaque da palavra falada já ligado. Desde 0.1.0. [editor/formato-vertical.md]
- Música e sons: trilha ou efeito sonoro em faixas próprias, com volume, fade e forma de onda; arrastar o arquivo para a
  linha do tempo; acompanha os cortes. Só entra áudio. Desde 0.1.0. [editor/musica-e-sons.md]

Visual e exportação
- Fundos (painel Cena): cores, degradês (de 2 a 5 cores), suas imagens e vídeos, papéis de parede do Mac, até os animados;
  arrastar arquivos do Finder para a galeria. Desde 0.1.0 (painel Cena na 0.2.0). [editor/fundos.md; docs/cena.md]
- Margem, cantos arredondados, sombra, desfoque do fundo e recorte da tela por controle deslizante: a gravação "flutua"
  sobre o fundo. A tela é gravada como está, com o papel de parede real; os fundos do Foca só preenchem a margem.
  [editor/moldura.md; docs/cena.md; changelog 0.2.0]
- Estilos salvos: salve o visual uma vez e aplique em outros vídeos, ou em todas as gravações novas. [editor/estilos-salvos.md]
- Exportar MP4: 720p a 4K (Original, HD, Full HD, Quad HD, 4K), 24, 30 ou 60 fps (padrão 60), H.264 ou HEVC; mostra o
  tamanho e o peso estimado antes de começar; cartão no canto com andamento e Cancelar; legenda desenhada, ou .srt
  junto ou sozinho. Desde 0.1.0. [editor/exportar-video.md; changelog 0.2.0]
- Exportar GIF que sempre cabe em 10 MB (o limite do GitHub): trecho de 1 a 20 s, em loop ou uma vez; tenta 720p a 15
  fps, depois 720p a 10 fps e 480p a 10 fps. Sem som. Desde 0.2.0. [editor/exportar-gif.md]

### IA (comando `foca`)
- O Foca não tem IA própria. O Claude Code e o Codex editam as gravações pelo comando `foca`, que usa as mesmas
  ferramentas do editor: leem a transcrição palavra por palavra, os cliques e teclas com tempos, olham qualquer quadro,
  cortam, reordenam, ajustam zoom, corrigem legenda, trocam fundo, criam cursor, mudam qualquer ajuste do editor e
  exportam. Desde 0.1.0 (ampliado na 0.2.0). [ia/agentes-de-ia.md; changelog 0.1.0 e 0.2.0]
- Ao abrir, o Foca instala o comando `foca` e uma skill no Claude Code e no Codex (Ajustes › Agentes: em todas as pastas,
  só na pasta das gravações, ou não instalar). [ia/agentes-de-ia.md]
- Com a gravação aberta no editor, cada mudança do agente aparece na hora e o Desfazer volta cada passo. Tudo que o agente
  muda tem um controle no editor. [ia/agentes-de-ia.md; README.md]
- Pedidos de exemplo (par "o que você diz" e "o comando"): "Corte os silêncios" `foca cut-silences last`; "Deixe na
  vertical para o Reels" `foca aspect last 9:16`; "Faça um GIF de 0:12 a 0:20" `foca export last demo.gif --start 12
  --end 20`; "Exporte em 1080p" `foca export last ~/Desktop/video.mp4 --resolution 1080`. [README.md; site/i18n/pt-br.json]
- Para trabalho maior ("edite o vídeo todo") o agente lê a transcrição, corta gagueiras e recomeços palavra por palavra,
  reordena, corrige legenda e confere os zooms. [README.md; docs/comando-foca.md]
- NÃO há medição de economia de tokens: a revisão de copy mandou tirar "bem menos tokens" do site. [docs/revisao-copy-site.md]

### Teclas (já descritas acima em Editor; no código é uma aba do inspetor)
Os controles do estilo KeyCastr (juntar repetidas, tempo na tela, tempo para sumir, cliques junto com as teclas) ficam na aba Teclas. O modo
"ao vivo", que mostrava as teclas na tela durante a gravação, saiu em 26/11/2026: hoje as teclas ficam só no vídeo, ligadas
na edição. [docs/multiferramenta.md; docs/backlog.md]

### Captura (print, copiar texto, tudo em um)
Ainda NÃO existe. Está decidido e planejado, mas nenhuma linha foi escrita (não há a camada `Capture/` no código). Não
prometer em copy como recurso atual. [docs/multiferramenta.md; `ls Sources/Foca`]

### O app (vale para todas as ferramentas)
- Mora na barra de menus; abre com o Mac; pode ficar fora do Dock; parado e sem janela solta a memória (e se reabre
  sozinho se passar de ~100 MB). Desde 0.1.0 (leveza na 0.2.0). [app/barra-de-menus.md; changelog 0.2.0]
- Início: todas as gravações em cartões com miniatura, duração e se foi exportada; título, busca (⌘F), filtro por data
  (Todos, 7 dias, 30 dias), ordenar, Lixo com confirmação, Duplicar (outra edição da mesma gravação, quase sem gastar
  disco no APFS). Pasta escolhida em Ajustes; trocar a pasta leva as gravações. [app/biblioteca.md]
- Cinco idiomas na interface: English, 简体中文, Español, Português (Brasil), Français; segue o idioma do Mac; sem idioma
  próprio abre em inglês. O site tem os mesmos cinco. Desde 0.2.0. [app/idiomas.md; site/public/llms.txt]
- Atualização com um clique: procura ao abrir e uma vez por dia; confere a soma de verificação e a assinatura antes de
  trocar o app; espera terminar se estiver gravando ou exportando. Desde 0.2.0. [app/atualizacao-automatica.md]
- Aparência Claro, Escuro ou Sistema. Desde 0.3.0. [app/aparencia.md; changelog 0.3.0]

Quantidade de funcionalidades documentadas: 36 arquivos (Gravador 5, Editor 25, IA 1, App 5). A revisão de copy de
02/12 falava em "34 recursos" porque 2 ainda estavam marcados como próxima versão. [docs/funcionalidades/*; docs/revisao-copy-site.md]

## 3. Requisitos, preço, licença, instalação

- macOS 15 ou mais recente; Apple Silicon e Intel (DMG universal). Só Mac: não há Windows nem Linux. [README.md;
  site/i18n/pt-br.json: download.req, home.faq.a4; AGENTS.md]
- Legenda automática (e Cortar pelo texto, que depende dela) exige macOS 26 ou mais recente; todo o resto funciona no macOS
  15. [README.md; home.fine]
- Preço: grátis, tudo liberado, sem conta, sem login, sem período de teste, sem anúncio. Licença MIT; o nome Foca e o ícone
  da foca ficam fora da licença (um fork precisa de outro nome e ícone). Grátis desde a 0.4.0 (02/12/2026). [README.md;
  docs/multiferramenta.md "Licença"; changelog 0.4.0; TRADEMARK.md citado]
- Doações opcionais: GitHub Sponsors, PayPal, Buy Me a Coffee e Ko-fi (página /donate). Pagam o que mantém o projeto, por
  exemplo a conta de desenvolvedor da Apple que mantém o Foca assinado e notarizado. "Sem pressão: o Foca continua grátis de
  qualquer jeito." [site/i18n/pt-br.json: donate.*, home.support.*]
- Instalar: baixar o Foca.dmg (sempre a versão mais recente) e arrastar para Aplicativos; ou por Homebrew
  `brew install --cask rafaelcesartec/foca/foca`, que também instala o comando `foca`; ou com uma linha no Terminal,
  `curl -fsSL https://foca.rafaelcesar.com/install.sh | bash` (site/public/install.sh: baixa o Foca.zip, confere o SHA-256
  e o Team ID da assinatura e põe o app em Aplicativos). [README.md; changelog 0.2.2, 0.4.1]
- Primeira abertura: desde a 0.4.2 (03/12/2026) o Foca e a Aurora são assinados com o Developer ID da Apple e
  notarizados, então abrem de primeira, sem o "Abrir Mesmo Assim". [README.md; changelog 0.4.2]
- Cada versão sai assinada e com soma de verificação SHA-256; o atualizador confere soma e assinatura antes de instalar.
  Isso preenche a lacuna "{{o que é conferido em cada versão}}" que a revisão de copy deixou aberta (hoje o site diz só
  "assinada e conferida"). [README.md; app/atualizacao-automatica.md; docs/revisao-copy-site.md]
- Desinstalar: arrastar o Foca para o Lixo; as gravações ficam em Filmes/Foca. [README.md]
- Permissões pedidas na primeira vez: Gravação de Tela (obrigatória), Acessibilidade, Câmera, Microfone (opcionais).
  [README.md]

## 4. Canais: Foca estável e Aurora

- Foca (estável): a versão que todo mundo usa; "a certa se você estiver em dúvida"; se atualiza sozinha quando sai versão
  nova; comando `foca`; gravações em Filmes/Foca. [site/i18n/pt-br.json: download.stable.*; AGENTS.md]
- Foca (Aurora): app separado, ícone próprio (fundo de aurora), recebe as novidades antes, direto do desenvolvimento
  ("algo pode falhar de vez em quando"); dá para ter os dois instalados, com gravações (Filmes/Foca Aurora) e permissões
  separadas; se atualiza a cada mudança publicada. Comando `foca-aurora`. Download: FocaAurora.dmg ou
  `brew install --cask rafaelcesartec/foca/foca-aurora` ou `curl -fsSL https://foca.rafaelcesar.com/install.sh | bash -s aurora`
  (o SHA-256 vem do FocaAurora.json). [site/i18n/pt-br.json: download.aurora.*; README.md; AGENTS.md]
- Fluxo interno de versão (não é para copy): toda versão passa por um canal de teste antes de sair para todos.
  [AGENTS.md]

## 5. Números reais

- Versão atual: 0.4.1, de 02/12/2026. [changelog; git tag]
- 11 versões lançadas em 15 dias: 0.1.0 (18/11), 0.2.0, 0.2.1, 0.2.2 (28/11), 0.2.3, 0.2.4, 0.2.5 (29/11), 0.3.0 (01/12),
  0.3.1, 0.4.0, 0.4.1 (02/12/2026). [site/public/changelog/index.html; git tag -l]
- 5 idiomas da interface e do site. [app/idiomas.md]
- 5 proporções (Automático, 16:9, 1:1, 4:5, 9:16); 8 transições; 4 aparências do apresentador (Padrão, Esfumada,
  Ocultar, Orbe); 9 posições; 3 formas de câmera. [editor/proporcoes.md, transicoes.md, bolha-da-camera.md]
- Exportar: MP4 de 720p a 4K, 24/30/60 fps, H.264 ou HEVC; GIF até 10 MB, 1 a 20 s. [editor/exportar-*.md]
- Velocidade 0,1× a 20×; ampliação do zoom 1,25× a 4× (padrão 1,5×). [velocidade.md, zoom-automatico.md]
- 36 funcionalidades documentadas. [docs/funcionalidades]
- NÃO existem: número de downloads, estrelas do GitHub fixas (o site só mostra quando há alguma), depoimentos,
  medição de tokens, medição de tempo de exportação ("medir o tempo da exportação antes de prometer",
  docs/backlog.md). A tese "10 minutos de vídeo não deviam levar uma hora para editar" é frase de copy, não medição.
  [docs/revisao-copy-site.md]

## 6. Privacidade

- Gravar, editar, legendar e exportar acontecem no Mac. Sem conta e sem nuvem; as gravações, a tela e a voz nunca são
  recebidas. [README.md; docs/revisao-copy-site.md; site/public/privacy/index.html; site/i18n/pt-br.json: privacy.p.2]
- A rede é usada para ver se há versão nova no GitHub (ao abrir e uma vez por dia), para baixar a atualização quando a
  pessoa pede e, só se ela aceitar, para enviar dados de uso e relatórios de problemas. O GitHub vê o IP, como em qualquer
  visita. [privacy.li.1, privacy.li.2, privacy.li.3]
- Telemetria opcional: na primeira abertura o Foca pergunta; sem o aceite nada é coletado nem enviado, e a escolha muda em
  Ajustes > Privacidade. Dados de uso (o que foi usado, versões do Foca e do macOS, modelo do Mac, idioma) vão para o
  PostHog; relatórios de falhas e travamentos (onde no código, CPU, memória, temperatura) vão para o Sentry. Servidores na
  União Europeia, apagados em até 1 ano, identificador aleatório por instalação, IP não guardado; nunca tela, voz,
  gravações, nomes de arquivo, títulos nem o que se digita. [privacy.h2.usage, privacy.p.usage.1 a 3]
- As gravações só saem se a pessoa mesma mandar ao Claude Code ou ao Codex; o que acontece com isso depende do fornecedor
  do agente. [privacy.p.5; home.privacy.lead; README.md]
- Teclas: nada guardado em campo de senha; o texto digitado não aparece no vídeo. [editor/teclas-na-tela.md]
- Site: sem análise de uso, anúncios nem cookies de rastreio, sem scripts nem fontes de terceiros; um único cookie, `lang`,
  guarda o idioma. Hospedado na Cloudflare. [privacy.p.6]
- Seguem a LGPD. [privacy.p.8]
- A frase "sem telemetria" saiu do site (home, política, llms.txt, README), sem substituto: só a política de privacidade
  explica a coleta, porque a lei exige. Também saiu "sem dependências" (o app usa os SDKs do Sentry e do PostHog).
  [docs/backlog.md]

## 7. Decisões de copy (docs/revisao-copy-site.md e docs/marca.html)

Revisão feita em 02/12/2026 sobre a página inicial, nota 60/100, veredito AJUSTAR. As correções abaixo foram aplicadas nos
5 idiomas no commit `9c490b4` e estão em `site/i18n/*.json`.

APROVADO e já no ar (pt-br):
- Título: "Grave a tela. O vídeo já sai editado." (opção A, nota 10 na régua de 0 a 12). Alternativas guardadas para teste:
  B "Grave a tela e pule a edição." (nota 8, o lema antigo "Grave e pule a edição.") e C "Pare de editar gravação de tela na
  mão." (nota 9). O lema antigo pode ficar no rodapé e na aba. [revisao-copy-site.md; home.h1, home.title]
- Subtítulo: "O Foca grava o seu Mac e entrega o vídeo com zoom onde você clica, cursor suave e a câmera fora da frente.
  Legenda e corte de silêncios, num clique." Linha miúda: "Grátis e de código aberto. macOS 15 ou mais recente; a legenda
  automática pede o macOS 26." [home.lead, home.fine]
- Dor logo abaixo do topo: "Um vídeo de 10 minutos não devia levar uma hora para editar." e "Assistir tudo de novo, marcar
  cada clique para dar zoom, cortar as pausas, achar onde o seu rosto tampou o botão." [home.pain.*]
- "Três edições que você não faz mais na mão." (antes: "Três coisas que ele faz sozinho"); o "(no macOS 26)" no cartão da
  legenda. [home.three.*]
- Seção de largura "Gravar, editar, legendar e dar acabamento. Um app só." com 4 itens (Gravar, Editar, Legendar, Dar
  acabamento). [home.all.*]
- Seção de IA: "Diga o que quer cortar. A sua IA edita." terminando em "…usam as ferramentas prontas do Foca em vez de
  escrever código de vídeo." [home.ai.*]
- Privacidade: "O que você grava fica no seu Mac." com a ressalva "Só sai o que você mesmo mandar para a sua IA."
- FAQ: "Se é grátis, qual é a pegadinha?" "Nenhuma…"; "Preciso saber editar vídeo?"; "Por que não usar o editor que eu já
  tenho?". [home.faq.*]
- Chamada final: "O próximo vídeo já pode sair editado." [home.end.h2]
- Resumo de IA em Recursos: "O seu agente edita por você pelo comando `foca`: corta, legenda, muda o visual e exporta. O Foca
  não tem IA própria, e você confere cada mudança no editor."
- "Grátis" entra como a última dúvida que cai, não como o argumento principal; o botão continua "Baixar para macOS" sem
  "grátis". [revisao-copy-site.md]

PROIBIDO ou a evitar:
- Adjetivo de enfeite ("poderoso, incrível, revolucionário, simplesmente"), prometer o que o app não faz sozinho, rótulo em
  caixa-alta, seta em botão, ponto no meio de frase solta, nome de concorrente e termo de programador em texto para quem
  usa; título sem itálico de destaque, palavra colorida ou caixa-alta; linhas de até uns 70 caracteres. [docs/marca.html]
- "Mais rápido e com bem menos tokens": sem medição. Só vale se medirem uma mesma edição com e sem o comando `foca`
  ("{{N}} vezes menos tokens"). [revisao-copy-site.md]
- "No lugar de quatro programas": o Foca edita só o que ele gravou e não importa outros vídeos; seria exagero.
  [revisao-copy-site.md]
- "Sem você abrir o editor": falso, ao parar o vídeo abre no editor. O que vale é "o que o Foca entrega quando você para de
  gravar, sem nenhum ajuste". [revisao-copy-site.md]
- Dizer que a legenda ou o corte de silêncio são automáticos sozinhos: a legenda vem pronta mas desligada; o corte é um
  clique. A legenda sempre leva "(no macOS 26)". [revisao-copy-site.md]
- "Sem nuvem" absoluto sem a ressalva da IA. [revisao-copy-site.md]
- Texto que sugira conta, login, plano, período grátis ou "acesso antecipado": isso acabou na 0.4.0, mas o changelog das
  0.2.x ainda cita login com Google, plano anual e "7 dias sem internet". Foi resolvido por uma entrada nova no topo (0.4.0),
  não apagando as antigas. [revisao-copy-site.md; site/public/changelog/index.html]
- Animação ou desenho fingindo a interface do app: só vídeo e captura reais do Foca (ou nada). [docs/marca.html; memória do
  projeto]
- "Ninguém tem" sobre trocar de tela pelo mouse: conferir concorrência antes de usar. [docs/backlog.md]
- Não prometer captura de tela, copiar texto, tudo em um nem gravar várias telas: não existem.

PENDENTE (não decidido, a revisão deixou em aberto):
- Os cinco vídeos reais em `site/public/video/` (`antes.mp4`, `depois.mp4`, `zoom.mp4`, `legendas.mp4`, `camera.mp4`): sem
  eles a seção de antes e depois fica escondida e os cartões de "Três coisas" são só ícone. É o que mais sobe a nota
  (a prova está em 3/10). O `depois.mp4` precisa ser a saída sem retoque, sem legenda ligada nem silêncio cortado à mão.
- Prova social (estrelas, downloads, um vídeo publicado por quem usou) e o "para quem" ("Feito para tutorial, demo e
  aula."): sem dado confirmado.
- "Sem versão paga" no FAQ: aguardava confirmação do dono (ver contradições).
- O 404 traduzido (é mudança de código).
- Espanhol, francês e chinês não foram lidos pela revisão.

Dores na voz de quem grava: ver a seção 8, copiadas literalmente.

## 8. Dores de quem grava, literais (seção "A dor" de cada funcionalidade)

Copiadas sem mudar uma vírgula. Voz de quem grava, em primeira pessoa, sem citar o Foca. Entre colchetes, a funcionalidade e o arquivo.

- "Gravo um tutorial com música de fundo no Mac e depois descubro que a música ficou mais alta que a minha voz. Como tudo saiu misturado, não tem como consertar. Também quero aparecer no vídeo sem precisar de outro programa para a câmera."  [Câmera, microfone e som do Mac; docs/funcionalidades/gravador/camera-microfone-e-som.md]
- "Aperto para gravar e os primeiros segundos saem comigo ainda arrumando a janela. Com a câmera ligada, não sei se estou enquadrado até ver o vídeo pronto."  [Contagem regressiva e prévia da câmera; docs/funcionalidades/gravador/contagem-e-espelho.md]
- "Na hora de gravar, perco tempo abrindo o programa, achando o botão e escondendo a janela dele. No meio da gravação, quero pausar para beber água e não sei como sem parar tudo."  [Um atalho para gravar; docs/funcionalidades/gravador/controles-de-gravacao.md]
- "Gravei vinte minutos e só no fim percebi que o microfone estava mudo. Outra vez o programa fechou no meio e perdi tudo. E já aconteceu de o disco encher e a gravação parar sem eu saber."  [Gravação protegida; docs/funcionalidades/gravador/gravacao-protegida.md]
- "Quero mostrar só o navegador, mas acabo gravando a tela toda, com notificações e abas que não deviam aparecer. Escolher a janela certa pelo nome é chute. E às vezes eu só quero falar para a câmera, sem tela nenhuma."  [Tela, janela ou só a câmera; docs/funcionalidades/gravador/gravar-tela-ou-janela.md]
- "Gravo sem câmera, ou não quero o meu rosto no vídeo, e ele fica sem presença: só a tela e uma voz. Quem assiste não sente que tem alguém falando."  [Orbe da voz; docs/funcionalidades/editor/aura-da-voz.md]
- "Gravo um tutorial com a câmera no canto e, bem na hora importante, o meu rosto tampa o botão que estou mostrando. Para consertar, tenho que achar cada momento e mudar a câmera de lugar na mão."  [Câmera que sai da frente; docs/funcionalidades/editor/bolha-da-camera.md]
- "Tem trechos em que paro de mexer no computador para explicar algo olhando para a câmera. A tela parada fica ali, e a minha cara num cantinho. Trocar para a câmera nesses momentos exige assistir tudo e mudar na mão."  [Câmera automática; docs/funcionalidades/editor/camera-automatica.md]
- "Achar o "hum", a frase repetida ou o "espera, deixa eu ver" numa gravação de dez minutos é ouvir tudo e arrastar a agulha atrás do ponto certo. E o corte feito no olho come o fim de uma palavra ou deixa meia sílaba sobrando."  [Cortar pelo texto; docs/funcionalidades/editor/cortar-pelo-texto.md]
- "Eu penso antes de falar, e o vídeo fica cheio de pausas. Cortar uma por uma na linha do tempo leva mais tempo que a gravação. Ferramentas que cortam tudo sozinhas também tiram os momentos em que eu estava clicando em silêncio."  [Corte os silêncios; docs/funcionalidades/editor/cortar-silencios.md]
- "Num vídeo com zoom, o cursor gravado fica borrado e pequeno. A mão treme, ele pula de um lado para o outro e quem assiste perde onde ele está. E quando paro de mexer, ele fica parado no meio da tela."  [Cursor suave; docs/funcionalidades/editor/cursor-redesenhado.md]
- "A minha marca tem um cursor próprio, ou eu quero um clique com a cara do meu canal. Os gravadores só oferecem os desenhos deles, e trocar o cursor exige editar quadro por quadro."  [Seus cursores e efeitos; docs/funcionalidades/editor/cursores-e-efeitos-proprios.md]
- "Quem assiste não percebe quando eu cliquei. O cursor só para em cima do botão e a tela muda, sem aviso. Num clique duplo, ninguém entende o que aconteceu."  [Efeitos de clique; docs/funcionalidades/editor/efeitos-de-clique.md]
- "Acertei o fundo, a margem, o cursor e a câmera do jeito do meu canal. No próximo vídeo, começo tudo de novo e nunca fica igual."  [Estilos salvos; docs/funcionalidades/editor/estilos-salvos.md]
- "Quero um GIF curto para o README do GitHub ou para um post, mas o arquivo sai enorme e passa do limite. Fico testando tamanho e quadros por segundo até caber."  [Exportação em GIF; docs/funcionalidades/editor/exportar-gif.md]
- "Na hora de exportar, aparece uma tela cheia de opções técnicas que eu não entendo. O computador trava até terminar, e eu não sei quanto vai pesar o arquivo."  [Exportação em MP4; docs/funcionalidades/editor/exportar-video.md]
- "No começo do vídeo quero aparecer só eu, sem a tela. Num trecho, tocou uma notificação no Mac e o som estragou a explicação. Em programas comuns, isso vira várias faixas, máscaras e cortes para ajustar."  [Fontes por trecho; docs/funcionalidades/editor/fontes-por-trecho.md]
- "Uma tela horizontal espremida num vídeo vertical fica minúscula. Cortar só um pedaço da tela perde o que eu clico. E a minha câmera fica no lugar errado ou corta o meu rosto."  [Vertical para o celular; docs/funcionalidades/editor/formato-vertical.md]
- "Uma gravação de tela crua parece rascunho. Para deixar bonita, eu exporto, abro outro programa, ponho um fundo e uma margem e exporto de novo. E cada vídeo sai com um visual diferente."  [Fundos; docs/funcionalidades/editor/fundos.md]
- "Metade das pessoas assiste sem som, então o vídeo precisa de legenda. Escrever à mão leva horas, e os serviços de transcrição pedem para subir o vídeo para a nuvem. Depois de cortar o vídeo, a legenda sai do tempo."  [Legendas automáticas; docs/funcionalidades/editor/legendas-automaticas.md]
- "Editores de vídeo comuns têm dezenas de faixas e menus para aprender. Eu só quero tirar um erro do meio, mudar uma parte de lugar e seguir em frente. E tenho medo de estragar a gravação original."  [Linha do tempo; docs/funcionalidades/editor/linha-do-tempo.md]
- "Quero que a gravação flutue sobre o fundo, com cantos arredondados e uma sombra leve, como nos vídeos de lançamento. Também quero esconder a barra de menus ou o Dock que apareceram na borda. Fazer isso depois exige outro programa."  [Margem, cantos e sombra; docs/funcionalidades/editor/moldura.md]
- "Uma música de fundo deixa o vídeo mais leve, mas para colocar eu preciso de outro editor. E quando corto um pedaço do vídeo, a música fica fora do lugar."  [Música e sons; docs/funcionalidades/editor/musica-e-sons.md]
- "Gravo uma vez e preciso publicar no YouTube, no Instagram e no Reels. Cada lugar quer um formato, e refazer a edição para cada um toma a tarde inteira."  [Proporções; docs/funcionalidades/editor/proporcoes.md]
- "Ensino um programa cheio de atalhos e quem assiste se perde: algo acontece na tela e ninguém sabe que teclas eu apertei. Os programas que mostram as teclas precisam ser ligados antes e ficam na minha tela enquanto gravo."  [Teclas na tela; docs/funcionalidades/editor/teclas-na-tela.md]
- "Depois de cortar um pedaço do meio, a emenda fica um pulo seco que distrai. Quando mudo de assunto, queria uma pausa visual, mas não quero aprender a animar transições."  [Transições; docs/funcionalidades/editor/transicoes.md]
- "Meu vídeo tem dois minutos esperando um build terminar. Cortar tira o contexto, mas deixar como está faz quem assiste desistir. Em outro ponto, um movimento rápido do mouse precisava ser visto devagar."  [Velocidade; docs/funcionalidades/editor/velocidade.md]
- "O vídeo que eu mostrava tocou alto e cobriu a minha explicação. Num trecho, a minha voz saiu baixa. Como o áudio veio misturado, baixar um baixava o outro."  [Volume da voz e do som do Mac; docs/funcionalidades/editor/volume-da-voz-e-do-som.md]
- "Gravo em casa e aparece o ventilador, o ar-condicionado, o barulho da rua. Limpar o áudio pede um programa à parte que eu não sei usar."  [Voz limpa; docs/funcionalidades/editor/voz-limpa.md]
- "Gravei a tela inteira de um monitor grande e no celular ninguém enxerga o botão que eu cliquei. Para dar zoom, tenho que assistir tudo de novo, marcar cada momento e animar a aproximação na mão. Uma hora de trabalho para um vídeo de dez minutos."  [Zoom automático; docs/funcionalidades/editor/zoom-automatico.md]
- "Cortar gagueira, repetição e frase recomeçada pede ouvir o vídeo inteiro com atenção. Peço para uma IA ajudar e ela tenta escrever código para editar vídeo, gasta uma montanha de tokens e erra o tempo dos cortes."  [Edite com a sua IA; docs/funcionalidades/ia/agentes-de-ia.md]
- "Uso o Mac no tema claro, mas edito vídeo melhor com a interface escura, que não compete com as cores do vídeo. Mudar o tema do Mac inteiro só para um app é chato."  [Aparência clara ou escura; docs/funcionalidades/app/aparencia.md]
- "Para atualizar um app baixado fora da App Store, tenho que lembrar de visitar o site, baixar de novo e arrastar para Aplicativos. Ou fico meses numa versão velha sem saber."  [Atualização com um clique; docs/funcionalidades/app/atualizacao-automatica.md]
- "Gravadores pesados ficam abertos ocupando memória e um lugar no Dock que eu nem uso. Quando preciso gravar rápido, tenho que lembrar de abrir o programa antes."  [Sempre à mão; docs/funcionalidades/app/barra-de-menus.md]
- "Depois de um mês gravando, tenho dezenas de arquivos com nomes de data e não acho o vídeo de que preciso. Quero testar outra edição de um vídeo sem perder a que já fiz, mas copiar a gravação ocupa o disco duas vezes."  [Suas gravações; docs/funcionalidades/app/biblioteca.md]
- "Muitos apps de vídeo só existem em inglês, e termos técnicos atrapalham quem está começando. Às vezes eu uso o Mac em inglês, mas prefiro um app no meu idioma."  [Cinco idiomas; docs/funcionalidades/app/idiomas.md]

Frases de dor fora dos docs de funcionalidades:
- "Um vídeo de 10 minutos não devia levar uma hora para editar." [site/i18n/pt-br.json: home.pain.h2]
- "Assistir tudo de novo, marcar cada clique para dar zoom, cortar as pausas, achar onde o seu rosto tampou o botão." [home.pain.lead]
- "no celular ninguém enxerga o botão que eu cliquei" (a revisão de copy a cita como a melhor dor da página de recursos e manda
  manter). [docs/revisao-copy-site.md; docs/marca.html]


## 9. Contradições e lacunas encontradas nos docs (para quem escreve a copy saber em que não confiar)

1. "Próxima versão" já lançada: ver o aviso no topo. Vale para `docs/funcionalidades/**` e para a página /features/ (o gerador
   `site/recursos.mjs` corta esses trechos do site, então a página de recursos pode estar subdizendo o que o app faz hoje:
   Cortar pelo texto, Duplicar, Aparência, Ampliação própria, estilos de legenda próprios e transições novas podem estar fora
   dela).
2. Câmera automática: o changelog da 0.2.0 diz "4 segundos"; o da 0.3.0 e o doc dizem 15 segundos. Vale 15 s (hoje).
3. Duração de transição: o doc (trecho disponível) diz de 0,2 a 1 s, padrão 0,4 s; o trecho "próxima versão" e o changelog
   0.3.1 dizem três botões, 0,3, 0,5 e 1 s (padrão 0,5 s). Vale o segundo.
4. `docs/backlog.md` ainda fala em "Lançamento pago", "o botão de compra" e "Com o repositório privado": estão superados
   pela 0.4.0 (grátis, MIT, repositório público). `docs/site-design.md` também fala em "criar a conta". Não usar como fato.
5. "Sem versão paga": a revisão de copy deixou "confirme antes de publicar". O site hoje diz "Nenhuma pegadinha… sem conta e sem
   período de teste", sem a frase "sem versão paga". O README e `docs/multiferramenta.md` dizem "grátis, sem conta, cresce
   pela comunidade".
6. `docs/backlog.md` lista "Corte da tela gravada" como adiado, mas `docs/cena.md` e `editor/moldura.md` mostram que o Recortar
   (sliders Superior, Inferior, Esquerdo, Direito) já existe. O que falta é recortar arrastando um retângulo no preview.
7. `docs/backlog.md` item 4 e 5 ("Antes do lançamento") ainda estão em aberto no código (barra flutuante de controle, reiniciar
   sem cancelar, clique do botão direito, desfoque de movimento, igualar volume da voz), mas o "lançamento" já aconteceu
   (02/12). Tratei como "próximo", não como "antes do lançamento".
8. Histórico git comprimido: só 24 commits, o primeiro em 02/12; as datas reais vêm do changelog e das tags. O pedido de
   `git log --since=2026-11-20` mostra só 02 e 03/12.
9. `docs/multiferramenta.md` diz que Teclas na tela está "Pronto" e é uma "ferramenta" própria; no app é uma aba do
   inspetor do editor. A copy deve falar "teclas na tela" como recurso do editor.
10. O changelog em inglês das versões 0.2.0 a 0.2.5 cita login, plano anual e período grátis. Foi resolvido só por uma
    entrada nova (0.4.0). Quem lê a página inteira ainda vê a história antiga.
11. `docs/fork-gravador.md` é um plano de um fork "só gravador" (pasta crua para a IA editar) que "nada foi criado"; não faz parte
    do produto e não entrou em nada abaixo.
12. A frase "a Aurora também é canal público" e o fluxo de teste são internos; no site o que existe é a escolha Estável ou Aurora
    na página de Download.

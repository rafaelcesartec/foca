extension FocaCommand {
    static let usage = """
        Uso: foca <comando> [argumentos]

        Preparar a gravação
          permissions                          acessos do processo da CLI, sem pedir permissões
          sources                              telas, janelas, microfones e câmeras disponíveis, com IDs

        Gravar pelo app
          record sources                       fontes disponíveis para o app
          record status                        estado, permissões do app, sessão, alvo, tempo e avisos
          record start (--window ID | --display ID | --camera-only ID) [--countdown 0|3|5] [--maximum-quality on|off]
                       [--microphone ID] [--camera ID] [--system-audio on|off] [--show-foca on|off] [--mirror on|off]
                                               aguarda o primeiro quadro; por padrão só imagem e contagem zero
          record preview <sessão> <saída.png>  último quadro bruto aceito e seu tempo, sem substituir arquivo
          record mark <sessão> "texto"         marca a etapa na régua e guarda a anotação no projeto
          record pause <sessão>                pausa
          record resume <sessão>               continua
          record stop <sessão>                 salva e devolve o projeto sem abrir o editor
          record cancel <sessão> [--discard]   cancela a contagem; --discard confirma apagar a tomada em curso

        Preferências do app
          settings                             valores salvos e pasta das gravações
          settings set <chave> <valor> [<chave> <valor>…]
                                               muda os padrões do painel e do atalho, sem alterar a tomada em curso
                                               countdown 0|3|5, lastTarget display:ID|window:ID, camera e microphone ID|default
                                               recordsMac, cameraOn, microphoneOn, systemAudio, maximumQuality, showsFoca, showsMirror e showsInDock on|off
                                               appearance light|dark|system

        Narração e apresentador
          narration <gravação>                 cenas, marcações, texto, cliques e tempos para preparar a fala
          add-presenter <gravação> <vídeo> [segundo] [--audio on|off] [--length segundos]
                                               importa na edição. Com som, substitui a voz original só no intervalo
          media <gravação> sounds[i] [--audio on|off] [--sync]
                                               escolhe a voz ou confirma o alinhamento do apresentador

        Ver e achar
          list [--search texto] [--period all|week|month] [--sort created|edited|name] [--reverse]
                                               gravações da página Início, com o ID em name
          info <gravação>                      dados da gravação e resumo das edições (fontes desligadas, câmera automática,
                                               ampliação do zoom e o que cada trecho escolheu)
          transcript <gravação> [idioma]       frases e palavras com tempo (gera as legendas se faltar, no [idioma], pt-BR, en-US, es-ES…; sem ele, detecta o idioma da fala);
                                               cada frase traz source: microphone (quem apresenta) ou system (o som da tela)
          events <gravação> [início] [fim]     cliques, teclas e cursor de texto (sem o mouse andando)
          timeline <gravação>                  trechos (fontes e tempos originais), marcadores, palavras, cliques e zooms no tempo do vídeo editado
          frame <gravação> <saída.png> <segundo>… [--raw]
                                               o quadro final nesses instantes; --raw: a tela gravada, sem edição
          edits <gravação>                     o edits.json inteiro (cria o arquivo se faltar)

        Trechos (segundos da gravação; <trecho> é o índice em keep)
          keep <gravação> <início> <fim> [<início> <fim>…]
                                               deixa só esses trechos, tocando nessa ordem
          cut <gravação> <início> <fim> [<início> <fim>…]
                                               tira esses pedaços de onde aparecerem (gagueira, repetição, cena ruim)
          cut-silences <gravação> [pausa] [--ignore-activity]
                                               corta silêncios (pausa mínima em segundos, padrão 0.8)
          auto-camera <gravação> on|off        câmera automática no vídeo todo: tela parada por 15 s (sem clique, tecla, mouse,
                                               imagem mudando nem som da tela; o microfone não conta) vira só você. Um trecho
                                               com a tela ou a câmera escolhida à mão não muda. A tela parada é medida uma vez
                                               (no editor ou no export); se já foi, responde os trechos com a fala
          move <gravação> <trecho> <posição>   muda a ordem: o trecho passa a ser keep[posição]
          split <gravação> <segundo> [sounds[i]]
                                               divide o trecho nesse segundo; com um clipe, divide ele (segundo do vídeo editado)
          duplicate <gravação> <trecho>        repete o trecho logo depois dele
          trim <gravação> <trecho> <início> <fim>
                                               muda as pontas do trecho (pode crescer sobre o que foi cortado)
          speed <gravação> [<trecho>] <velocidade> | track
                                               0.1, 0.25, 0.5, 1, 1.25, 1.5, 2, 4, 8 ou 20 (1 = normal): o trecho toca mais rápido ou mais devagar

        Zoom, legenda e mídia
          zoom <gravação> add <segundo> [opções] | <n> [opções]
                                               cria ou muda um zoom (segundos da gravação); opções: --start s --end s
                                               --x 0…1 --y 0…1 --scale 1.25…4 (a ampliação só dele)
          zoom <gravação> generate | clear     gera de novo os zooms do mouse (mantém os mexidos à mão) ou tira todos
          zoom <gravação> scale <1.25…4> [--all]
                                               a ampliação da faixa (padrão 1.5); --all também nos que têm a sua
          caption <gravação> add <segundo> [opções] | <n> [opções]
                                               cria ou muda uma frase do idioma mostrado; opções: --text "…" --start s --end s
          caption <gravação> split <n> <segundo> | join <n>
                                               divide a frase n em duas nesse segundo da gravação, ou junta com a próxima
          captions <gravação> on|off           mostra ou esconde as legendas
          captions <gravação> clear            apaga todas as frases (não gera de novo sozinho)
          captions <gravação> style classic|box [inverted]
                                               o estilo da legenda: letra branca com borda preta, ou letra branca numa caixa
                                               escura; com inverted, as cores trocam (letra preta, borda ou caixa branca). O
                                               destaque da palavra falada vale em qualquer um (set captions.karaoke true)
          captions <gravação> style [<n> | add]
                                               sem nada, diz o estilo de agora (classic, box, o número na galeria ou custom);
                                               <n> aplica o estilo n da galeria (o "Estilo n" do editor); add guarda o visual
                                               de agora na galeria (mude antes com set captions.font, .weight, .uppercase…)
          caption-styles [remove <n>]          os estilos de legenda da pessoa, numerados como no editor; remove tira o n
                                               da galeria (os vídeos que o usam ficam como estão)
          captions <gravação> generate [idioma]
                                               transcreve de novo (perde as correções)
          captions <gravação> sources          marca a fonte de cada frase da legenda que já existe, sem transcrever de novo
                                               (resposta: {"microphone": n, "system": m})
          srt <gravação> export <idioma> <saída.srt>
                                               a legenda do idioma em .srt, nos tempos do vídeo editado
          denoise <gravação> on|off            tira (ou devolve) o ruído de fundo da voz gravada
          add-audio <gravação> <arquivo> [segundo] [volume]
                                               música ou efeito por cima do vídeo, a partir do segundo do vídeo editado
          media <gravação> sounds[i] [--start s] [--from s] [--to s] [--volume 0…1] [--file <arquivo>]
                                               move (--start) ou apara (--from, --to) um áudio, em segundos do vídeo editado;
                                               --file troca o arquivo no mesmo lugar
          fade <gravação> audio|sounds[i] <entrada> <saída>
                                               som que sobe no começo e desce no fim (audio: o som da gravação)
          delete <gravação> <caminho>…         apaga itens pelo caminho do edits.json: keep[1] zoom[3] sounds[0]
                                               captions.tracks["pt-BR"][5]
          marker <gravação> add <segundo> [nome]
          marker <gravação> name <segundo> <nome>
          marker <gravação> remove <segundo>   põe, nomeia ou tira um marcador da régua, pelo segundo do vídeo editado
                                               (os tempos e os nomes estão em timeline); nome "" tira o nome

        Formato e visual
          aspect <gravação> auto|16:9|1:1|4:5|9:16
                                               a proporção do vídeo: auto (ou original) é o tamanho da tela gravada (numa
                                               janela, o do monitor); 16:9 YouTube e X; 1:1 post do Instagram; 4:5 retrato
                                               do Instagram; 9:16 Reels, TikTok, Shorts e Stories (a tela e você em terços)
          source <gravação> screen|camera|system|microphone on|off
                                               liga ou desliga a tela, a câmera, o som da tela ou o microfone na faixa inteira
                                               (os trechos com escolha própria não mudam)
          source <gravação> <fonte> on|off <início> <fim>…
                                               só nesses intervalos (segundos da gravação): divide os trechos nas bordas e
                                               grava a escolha neles, que ganha da faixa e da câmera automática
          source <gravação> <fonte> track      todos os trechos voltam a seguir a faixa nessa fonte
          styles                               estilos salvos (visual para reaproveitar) e o dos vídeos novos
          styles save <id do projeto> <nome>   salva o visual sem mudar os vídeos novos
          styles default <id do estilo>|foca   escolhe o padrão dos vídeos novos
          styles rename <id do estilo> <nome>  renomeia o estilo
          styles replace <id do estilo> <id do projeto> --confirm
                                               substitui o visual guardado
          styles remove <id do estilo> --confirm
                                               apaga o estilo, preservando os projetos
          style <gravação> <estilo>            aplica um estilo pelo ID ou nome ("Padrão do Foca" volta ao original)
          set <gravação> <caminho> <valor> [<caminho> <valor>…]
                                               muda qualquer ajuste do edits.json pelo caminho (frame.blur, cursor.size,
                                               keep[2].transition, captions.size): o valor é JSON (2.4, true, null, {…}) ou
                                               texto (ripple, #FF0000). Responde o valor que ficou, já preso nos limites;
                                               o campo precisa existir (foca edits mostra). Aspecto, trechos, zoom e áudios
                                               têm comando próprio e são recusados
          background <gravação> color <#RRGGBB> | gradient <#cor> <#cor>… [--angle <graus>] | image <arquivo> | video <arquivo> | default
                                               o fundo da Cena: guarda a peça na galeria e usa na gravação; gradient leva de 2 a 5
                                               cores (ângulo padrão 135); default volta ao fundo das gravações novas
          backgrounds                          a galeria de fundos: cores, degradês, imagens e vídeos
          cursor add <pasta> [<gravação>]      instala um pacote de cursor na biblioteca (a pasta, ou um PNG/SVG solto); com a
                                               gravação, copia para ela e o escolhe: cada papel que o pacote traz troca o cursor
                                               gravado. Formato: docs/comando-foca.md, "Pacote de cursor"
          click add <arquivo> [<gravação>]     instala um efeito de clique próprio (animação JXL, WebP ou PNG animado com
                                               transparência, ou a pasta com o click.json); com a gravação, copia para ela, o
                                               escolhe e liga o efeito. Formato: docs/comando-foca.md, "Pacote de efeito de clique"

        Editor aberto
          context                              o que está aberto no editor: gravação, agulha e item selecionado
          open <gravação>                      abre a gravação no editor do app (abre o app se preciso)
          seek <gravação> <segundo> [--play]   põe a agulha nesse segundo da gravação; --play toca dali
          select <gravação> <caminho>          seleciona um item no editor pelo caminho do edits.json

        Projeto (use o ID de list, sem .foca e sem last)
          project duplicate <id>               copia o projeto inteiro e devolve o novo ID
          project rename <id> <título>         muda o título e atualiza a biblioteca
          project reveal <id>                  mostra a pasta no Finder
          project close <id>                   volta ao Início se este for o projeto aberto
          project trash <id> --confirm         move o projeto fechado para o Lixo

        Título e exportação
          rename <gravação> <título>           dá um título no Início (vazio volta à data; a pasta não muda)
          export <gravação> <saída.mp4|saída.gif|saída.jxl> [--resolution original|720|1080|1440|2160] [--fps 24|30|60]
                 [--codec h264|hevc] [--maximum-quality on|off] [--aspect auto|16:9|1:1|4:5|9:16]
                                               acima de 4096 × 2304 o MP4 sai em HEVC
                 [--loop on|off]               GIF e JPEG XL animado: repete sem parar ou toca uma vez. Só o GIF mira em 10 MB.
                 [--start <s> --end <s>]       só o pedaço de <s> a <s>, no tempo do vídeo editado (foca timeline)
                                               a extensão da saída decide o formato; as opções valem só para esta
                                               exportação (nada é salvo)

        Versão
          version (ou -v, --version)           a versão do Foca deste comando

        <gravação> é o nome da pasta (2026-11-17T140229, não o título), a pasta .foca ou "last" para a mais recente.
        As edições ficam em <pasta>/edits.json: dá para editar o JSON direto; depois rode foca edits <gravação> para o editor aberto mostrar.
        """
}

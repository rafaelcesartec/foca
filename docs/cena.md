# Painel Cena

Decidido em 26/11/2026: a aba Fundo do inspetor vira **Cena**, com a mesma funcionalidade e o mesmo desenho do painel
Cena do Recordly (descrito aqui com palavras nossas; o Recordly é TypeScript e AGPL, nada do código dele entra). A
diferença está nas fontes de fundo: o Foca é nativo do Mac e usa as imagens do Mac e as que a pessoa adiciona.

Decisões do dono: espaçamento, sombra e raio valem para **toda** gravação (tela, janela e câmera; desfaz a decisão
de 18/11 de deixá-los em zero na tela inteira); a aba Vídeos traz os vídeos que a pessoa adiciona e, depois deles, os papéis de parede animados do Mac já baixados; o recorte
entra (sai do backlog); "Sem fundo" entra. Sem modo Avançado (26/11): o painel mostra tudo, sempre.

Nomes do painel (revisados em 26/11 para o mais simples): Sem fundo, Margem (Em cima, Embaixo, Esquerda, Direita),
Mesma margem nos 4 lados, Desfoque do fundo, Sombra, Cantos, Recortar, Papel de parede atual, Criar degradê, Adicionar cor.
Abaixo, "espaçamento" e "raio" ainda aparecem como nomes do conceito; na tela são Margem e Cantos.

## Estrutura, de cima para baixo

1. **Cabeçalho:** só "Cena". O Recordly tem uma chave "Avançado" que esconde Vincular lados e o recorte; o dono tirou
   (26/11): duas chaves que escondem coisas confundem, e tudo fica sempre à mostra.
   Logo abaixo do cabeçalho, antes das abas, vem **Sem fundo** (item 8): o dono quer decidir se há fundo antes de
   escolher qual (26/11; no Recordly ele fica no fim). Ele não esconde nada: só zera o espaçamento (item 8). Sem fundo,
   Desfoque, Sombra e Raio ficam travados (apagados, sem mexer) e fora do render, mas guardam o valor: esbarrar no
   espaçamento ou na chave não apaga a configuração, e subir o espaçamento os traz de volta (dono, 26/11). A galeria e
   o recorte continuam livres: um troca o fundo que volta, o outro muda a própria gravação.
2. **Abas:** Imagens · Vídeos · Cores, nessa ordem, como no Recordly (os degradês moram dentro de Cores). Colunas iguais, 8 pt
   entre elas, 32 pt de altura, texto 12 pt médio, cantos 12 pt; a escolhida com o destaque a 15% de fundo e o texto no
   destaque. A aba segue o fundo escolhido (escolher um fundo de outro tipo troca a aba; cor e degradê são a aba
   Cores); trocar de aba nunca troca o fundo.
3. **Galeria:** grade de 5 colunas, 8 pt entre as peças, miniaturas 4:3 com cantos de ~6 pt, fio branco a ~26%, no
   máximo 256 pt de altura com rolagem interna (com a borda que some, `softScrollEdge`); a altura é a da maior aba,
   para não pular ao trocar; o conteúdo da aba aparece com fade de 180 ms (nada com Reduzir movimento).
   - **Cores:** uma grade só, nesta ordem: [+], as cores da pessoa (a mais nova primeiro), as cores lisas do Foca, os
     degradês da pessoa (o mais novo primeiro) e os degradês do Foca (`BackgroundPresets`: os degradês e as artes
     geradas). O + abre um popover com o `CustomColorPicker` (quadrado, matiz, hexadecimal) e o botão "Adicionar cor" e, embaixo, "Criar degradê", que abre o editor de degradê: prévia de 128 pt, "Cor 1…N" (2 a 5
     cores, cada uma com o `CustomColorPicker` e "×" quando há mais de 2), "Adicionar cor", "Ângulo" (0–360°, passo 1),
     "Cancelar" e "Salvar degradê". Cores sempre igualmente espaçadas; degradê novo começa em 135°.
   - **Imagens:** [+], depois **Papel de parede atual** (o ícone de monitor), depois as imagens da pessoa (a mais velha
     primeiro), depois os papéis de parede do Mac (`MacWallpapers`). O + escolhe uma imagem (os formatos que o Core
     Image lê); ela vai para a galeria e já fica escolhida. **Papel de parede atual** é o papel de parede da mesa agora
     (`NSWorkspace.desktopImageURL`), guardado como cópia no projeto para a gravação não mudar se a mesa mudar; o ícone
     só aparece enquanto a imagem não carrega. Numa gravação nova, é a foto do papel de parede tirada ao começar a gravar
     (`desktop.heic`): o dinâmico de noite fica de noite.
   - **Vídeos:** [+], os vídeos da pessoa (o mais novo primeiro) e, depois, os **animados do Mac** já baixados (Ajustes do
     Sistema > Papel de Parede). Eles vêm de `~/Library/Application Support/com.apple.wallpaper/aerials/`: os `.mov` em
     `videos/<UUID>.mov`, o nome (`accessibilityLabel`) e a ordem (`preferredOrder`) do `manifest/entries.json` e a
     miniatura pronta em `thumbnails/<UUID>.png` (sem ela, o primeiro quadro). Sem "×" (não são da pessoa) e **sem cópia**
     ao escolher: o fundo aponta para o arquivo do macOS (~300 MB cada), então a gravação não leva o animado junto; se ele
     sair de lá, o fundo vira o cinza escuro, sem travar a exportação. A pasta não é documentada pela Apple: se ela ou o
     catálogo mudar, a lista fica vazia, sem aviso. Miniatura parada no primeiro quadro no primeiro quadro, que toca muda
     ao passar o mouse e volta ao começo ao sair. No vídeo: em loop, sempre mudo, no tempo da linha do tempo editada
     (dando a volta na duração dele), igual no editor e na exportação.
   - **Hora do dia:** um papel de parede do Mac que muda com a hora aparece num card só, com uma faixa de cada versão
     (inclinadas; duas metades retas quando são só claro e escuro) e o selo de meio círculo no canto, como nos Ajustes do
     Sistema. Clicar nele abre um balão com a foto de cada versão que ele tem e o ícone do horário no canto: Amanhecer,
     Manhã, Dia, Tarde, Pôr do sol, Noite (`DayTime`), com o nome no aviso. Os dinâmicos (`apple_desktop:solar`, como o
     Big Sur, com 8 fotos) se dividem pela altura e pelo lado do sol; os de claro e escuro (`apr`, como o Sonoma) ficam
     com Dia e Noite; os por hora (`h24`), pela hora. Escolher uma versão copia só aquela foto para o projeto, como
     `<nome> (<momento>).heic`, e o card fica marcado. Nos animados, as versões de uma mesma cena (Tahoe Morning, Day,
     Evening e Night) viram um card só e vão para o balão, só as já baixadas; Evening conta como Tarde.
   - **Arrastar:** soltar arquivos do Finder na galeria, em qualquer aba, faz o mesmo que o [+]: imagem vai para Imagens,
     vídeo para Vídeos (pelo tipo do arquivo), e a galeria ganha um contorno enquanto eles passam por cima. O mesmo vale no
     Estilo do cursor e no efeito de clique (`packDrop`).
   - Peças da pessoa (imagem, vídeo, cor, degradê) têm um "×" redondo de 20 pt no canto de cima à direita, que aparece
     no hover; remover a escolhida volta para a Papel de parede atual. Ficam para todos os projetos, numa pasta de fundos ao lado
     das gravações (`Library`), não no `UserDefaults`; o fundo escolhido num projeto continua valendo mesmo se a peça
     for removida da galeria (a gravação guarda o que usa).
   - Escolhida: todas as peças com o anel de destaque (o Recordly não marca imagens e vídeos; nós marcamos).
     Apertar a peça encolhe a 97%.
4. **Espaçamento:**
   - A chave "Mesma margem nos 4 lados", sempre à mostra. Vinculado: um slider "Espaçamento", 0–100%; mexer nele
     iguala os 4 lados.
   - Desvinculado: quatro sliders um embaixo do outro: Superior e Inferior (0–250%), Esquerdo e Direito (0–100%).
     Desvincular mantém os 4 valores; vincular de novo põe nos 4 a média arredondada.
5. **Desfoque** (do fundo, nunca do vídeo gravado): 0–8, passo 0,25.
6. **Sombra** (do vídeo gravado): 0–100%, padrão 50%.
7. **Raio** (cantos do vídeo gravado): 0–50%, no slider padrão como os outros (o Recordly usa ícones de canto no lugar
   do título; o dono preferiu o padrão em 26/11).
8. **Sem fundo:** rótulo pequeno e uma chave. Ligada: a proporção vira Automático e o espaçamento 0, guardando os
   valores de antes; desligada, eles voltam. Ela também aparece ligada sempre que a proporção é Automático e o
   espaçamento é 0, e subir o espaçamento a desliga. Desfoque, sombra e raio guardam o valor, travados e fora do render
   (`FrameStyle.renderedBlur`; sombra e raio já somem com a tela enchendo o quadro).
9. **Recortar** (seção que abre e fecha; não aparece em gravação só de câmera): Superior, Inferior, Esquerdo e Direito, 0–50%,
   e "Redefinir" só quando há recorte. Recorta a tela gravada (o vídeo mostra só o que sobra).

**Sliders e chaves da Cena:** o `Slider` e a chave (`Toggle` `.switch`) do próprio macOS, a pedido do dono (26/11),
no lugar da trilha e da chave desenhadas à mão do Recordly. Os sliders são o `ValueSlider`, o padrão do app: o valor à
direita num campo que se edita digitando. Título do slider em 12 pt médio, 8 pt acima da trilha. Chave pequena (`.small`) em Vincular e Remover
fundo. 20 pt entre blocos, 16 pt
entre as abas e a galeria, 12 pt entre controles; na grade dos 4 lados, 12 pt entre colunas e 6 pt entre linhas.
Arrastar um slider é um desfazer só.

## Como cada controle muda o vídeo

- **Espaçamento:** 100% num lado é 20% do quadro de saída naquele lado (esquerdo e direito sobre a largura, superior e
  inferior sobre a altura). O vídeo encolhe na área que sobra, sem mudar de proporção, e fica centrado nela.
  Desvinculados, superior e inferior acima de 100 deixam de ser margem e passam a ser posição vertical: o tamanho usa
  os valores até 100, e a posição é o centro mais (superior − inferior) / 250 da metade do espaço livre.
- **Desfoque:** só o fundo (imagem, vídeo, cor, degradê), com o raio relativo a um quadro de 640 de largura, escalado
  para a largura real; o fundo é desenhado um pouco maior para a borda desfocada não escurecer.
- **Sombra:** do vídeo gravado, preta, em duas camadas: a 50% e 640 de largura, uma larga (12 para baixo, 28 de
  desfoque, 24%) e uma justa (2 para baixo, 3 de desfoque, 38%); a 100%, deslocamentos, desfoques e opacidades dobram;
  tudo escala com a largura de saída; 0 desliga.
- **Raio:** porcentagem do lado menor do vídeo à mostra, no máximo metade dele, cantos contínuos; 0 quando o vídeo
  enche o quadro inteiro.
- **Recorte:** corta cada lado da tela gravada antes de encaixar no quadro; zoom, cursor e cliques seguem a tela
  recortada.

## No 9:16 (decidido em 26/11)

Duas escolhas independentes, no botão ao lado de "9:16" no topo do preview (só aparece no 9:16):

- **Câmera** (`frame.verticalLayout`): **Flutuante** (`bubble`, o padrão), a câmera na bolha sobre a tela; ou **Dividido**
  (`split`), câmera e tela empilhadas. Na aba Apresentador, valendo nos dois modos do Dividido: "Câmera" Em cima/Embaixo e
  "Tamanho da câmera" (25–50% da altura, padrão 1/3). O orbe fica no lugar da câmera.
- **Preencher** (`frame.fillsScreen`, chave no popover; padrão desligada, 26/11): ligado, a tela cobre a área e desliza atrás do mouse
  e do zoom (o mais legível no celular); desligado, a tela inteira, sem corte, centrada na área, com o fundo em volta
  (o do Recordly), e os zooms aproximam dentro dela. O "Sem fundo" some sem Preencher: o fundo sempre aparece.

Um trecho sem câmera no Dividido vira a tela sozinha, com o mesmo Preencher.

A margem é uma regra só nos quatro modos: com Preencher, 0 encosta tudo nas bordas, sem fundo ("Sem fundo" liga e Desfoque, Sombra e Cantos
travam); acima de 0, o fundo aparece em volta, com cantos e sombra, e no Dividido ela também é o vão entre as duas partes
(a média dos 4 lados). Layout por trecho ficou para depois.

## Padrões

"Sem fundo" ligado em toda gravação nova (Automático, espaçamento 0); desligar traz o espaçamento de 25%; desfoque 0; sombra 50%; raio 4%; fundo: a Papel de parede atual. Edições
antigas (`frame.padding`, `frame.cornerRadius`, `frame.shadow`, `frame.backgroundBlur`) abrem com o mesmo visual de
antes, convertido para os campos novos.

# Funcionalidades do Foca

Esta pasta é a fonte da verdade do produto. O Foca é um app de várias ferramentas (ver `docs/multiferramenta.md`), e a
pasta segue isso: uma pasta por ferramenta, com um `index.md` que apresenta a ferramenta e um arquivo por funcionalidade
dela. Cada funcionalidade é algo que a pessoa reconhece e usaria como argumento para instalar o Foca: o que é, que dor
resolve e como resolve. A página de recursos do site (`/features/`) é gerada destes arquivos: ver
[Como publicar](#como-publicar).

```
docs/funcionalidades/
  gravador/   Gravador
  editor/     Editor de vídeo
  ia/         Com a sua IA
  app/        O app
```

## A regra

**Toda funcionalidade nova ganha um arquivo aqui antes de entrar no changelog.** Uma melhora numa funcionalidade que já
existe muda o arquivo dela. Uma funcionalidade removida tem o arquivo apagado e a linha tirada do índice.

O que não entra: detalhe interno, refatoração, teste, ferramenta de quem desenvolve. Na dúvida entre juntar e separar,
junte: um arquivo por assunto que a pessoa enxerga como um só.

Só entra o que existe no código da branch `main`. Nada de prometer o que ainda não foi feito: uma ferramenta nova
(copiar texto, tudo em um, captura de tela) só ganha a sua pasta quando existir no código.

A funcionalidade pertence à ferramenta pela pasta. Mudou de ferramenta, muda de pasta.

## O molde da ferramenta

Cada ferramenta é uma pasta `<id>/` com um `index.md`:

```markdown
---
id: editor
title: Editor de vídeo
summary: Uma frase, até 120 caracteres, dizendo o ganho para quem usa.
status: disponível
order: 20
---

Um parágrafo de abertura, que o site mostra embaixo do nome da ferramenta.
```

| Campo | O que é |
|---|---|
| `id` | Igual ao nome da pasta. Vira a âncora da seção no site (`/features/#editor`). O `gravador` e a `ia` usam as âncoras antigas `#record` e `#ai`, que o menu do topo de todas as páginas usa (`ANCORA` no `site/recursos.mjs`). |
| `title` | O nome da ferramenta, como aparece no site. |
| `summary` | Uma frase com o ganho da ferramenta. Fica no índice abaixo. |
| `status` | `disponível` ou `próxima versão`, como na funcionalidade. Ferramenta da próxima versão não vai ao site, nem as funcionalidades dela. |
| `order` | A ordem das ferramentas na página: 10, 20, 30… |

## O molde da funcionalidade

Cada funcionalidade é um arquivo `<ferramenta>/<id>.md` e segue este molde:

```markdown
---
id: zoom-automatico
title: Zoom automático
summary: Uma frase, até 120 caracteres, dizendo o ganho para quem usa.
group: Zoom e cursor
status: disponível
since: 0.2.0
order: 10
---

## A dor

## O que faz

## Como funciona

## Onde fica

- **No app:** …
- **Pelo comando `foca`:** …
```

### Campos do cabeçalho

| Campo | O que é |
|---|---|
| `id` | Igual ao nome do arquivo, em minúsculas e com hífen. Único entre todas as ferramentas. Não muda depois de criado. |
| `title` | O nome curto, como aparece no site. |
| `summary` | Uma frase de até 120 caracteres com o ganho para quem usa. |
| `group` | Opcional, só para dividir uma ferramenta grande em subgrupos. Hoje só o editor usa: `Zoom e cursor`, `Teclas, legendas e voz`, `Cortes e formato` ou `Visual e exportação`. São os nomes do menu do topo do site, e cada um tem a sua âncora (`#zoom`, `#keys`, `#edit`, `#look`) em `SUBGRUPOS`, no `site/recursos.mjs`. Sem `group`, a funcionalidade aparece antes dos subgrupos. |
| `status` | `disponível` (já está numa versão publicada) ou `próxima versão` (está na `main`, mas ainda não saiu). Só `disponível` vai ao site. |
| `since` | A versão em que chegou, como `0.2.0`. Vazio quando o status é `próxima versão`. |
| `order` | A ordem dentro da ferramenta, ou do subgrupo: 10, 20, 30… Deixa espaço para encaixar uma nova no meio. |

### Seções

- **A dor:** dois a quatro períodos sobre o problema de quem grava tela, na voz da pessoa, sem citar o Foca.
- **O que faz:** o que a funcionalidade entrega, na linguagem de quem usa. Sem nome de classe nem de arquivo.
- **Como funciona:** passo a passo curto ou lista, com o que a pessoa faz e o que o Foca faz sozinho. Inclui os limites reais.
- **Onde fica:** o caminho na interface (janela, painel, botão, atalho) e, quando existe, o comando `foca`. Sem comando, a linha sai.

### Próxima versão dentro de uma funcionalidade disponível

Uma melhora que ainda não saiu numa funcionalidade já disponível fica entre as marcas `<!-- próxima versão -->` e
`<!-- /próxima versão -->`, e o gerador corta o trecho do site. Vale em qualquer lugar, até no `summary`:

- Dentro da frase, as marcas tiram só o que está entre elas. Confira que a frase cortada continua certa.
- Cada marca numa linha própria tira as linhas inteiras, como um item de lista.

Quando a versão sair, apague as marcas e rode o gerador. Ver `app/biblioteca.md`, que cita o Duplicar.

### Estilo

Português do Brasil, com acentos. Frases curtas, voz ativa, para quem usa o app e não programa. Sem travessão, sem ponto e
vírgula, sem palavras de enfeite. Diga o ganho concreto e não compare com concorrentes pelo nome. Os nomes de botões e
painéis são os que aparecem na tela, em negrito.

## Como publicar

1. Escreva ou mude o `.md`. Ferramenta nova: uma pasta com o `index.md`.
2. Rode `node site/recursos.mjs`. Ele monta o miolo de `site/public/features/index.html` (entre as marcas
   `recursos: começo` e `recursos: fim`) e as chaves de `site/i18n/pt-br.json`: `features.t.<ferramenta>.title` e `.lead`, e
   `features.f.<id>.*`, uma por pedaço da funcionalidade (`title`, `summary`, `pain`, `what`, `how` e `where`). O inglês do HTML vem de `site/i18n/en.json`, e o gerador para
   dizendo cada chave que falta lá.
3. Traduza as chaves novas ou mudadas em `en.json`, `es.json`, `fr.json` e `zh.json`, com as mesmas marcas HTML do português,
   na mesma ordem. Nome de botão, painel ou menu do app usa a tradução do `Localizable.xcstrings` da raiz (a chave é o texto em
   português). Funcionalidade ou ferramenta apagada: tire as chaves dela desses quatro arquivos.
4. Rode `node site/recursos.mjs` de novo (para o HTML pegar o inglês), `node site/recursos.test.mjs` e
   `node site/idiomas.test.mjs`. O primeiro teste falha quando alguém esquece de rodar o gerador.

Os nomes dos subgrupos (`features.g.<âncora>`, os mesmos do menu do topo), os títulos da página e os rótulos ficam à mão
nos cinco `.json`.

## Índice

### [Gravador](gravador/index.md)

Grave a tela, uma janela ou só a câmera, com a sua voz e o som do Mac, sem sair do que você está fazendo.

| Funcionalidade | Em uma frase | Estado |
|---|---|---|
| [Tela, janela ou só a câmera](gravador/gravar-tela-ou-janela.md) | Grave a tela inteira, uma janela só ou apenas a sua câmera, escolhendo pela imagem de cada uma. | disponível |
| [Câmera, microfone e som do Mac](gravador/camera-microfone-e-som.md) | Grave a câmera, a sua voz e o som do Mac juntos, cada um separado, para ajustar um sem estragar o outro. | disponível |
| [Um atalho para gravar](gravador/controles-de-gravacao.md) | Comece, pause e pare com um atalho ou um clique na foca da barra de menus, sem procurar janela nenhuma. | disponível |
| [Contagem regressiva e prévia da câmera](gravador/contagem-e-espelho.md) | Uma contagem antes de começar e uma prévia da câmera para você se ver, sem nada disso entrar no vídeo. | disponível |
| [Gravação protegida](gravador/gravacao-protegida.md) | O Foca avisa quando o microfone está mudo e recupera a gravação se o app fechar no meio. | disponível |

### [Editor de vídeo](editor/index.md)

O vídeo abre já editado, com zoom, cursor suave e legenda, e você ajusta o resto numa linha do tempo simples.

| Subgrupo | Funcionalidade | Em uma frase | Estado |
|---|---|---|---|
| Zoom e cursor | [Zoom automático](editor/zoom-automatico.md) | O vídeo aproxima sozinho nos botões em que você clica e no texto que você digita, sem desenhar quadro-chave. | disponível (aba Zoom e opções no inspetor na próxima versão) |
| Zoom e cursor | [Cursor suave](editor/cursor-redesenhado.md) | O cursor é redesenhado nítido em qualquer tamanho e desliza em vez de tremer, no estilo que você escolher. | disponível |
| Zoom e cursor | [Efeitos de clique](editor/efeitos-de-clique.md) | Ondas, um ponto ou faíscas a cada clique, no tamanho e na cor que você escolher, para ninguém perder o clique. | disponível |
| Zoom e cursor | [Seus cursores e efeitos](editor/cursores-e-efeitos-proprios.md) | Traga uma pasta de imagens para um cursor próprio, ou uma animação para o clique, e use em qualquer gravação. | disponível |
| Teclas, legendas e voz | [Teclas na tela](editor/teclas-na-tela.md) | Os atalhos que você aperta aparecem no vídeo, e você decide isso depois de gravar, sem preparar nada antes. | disponível (novo lugar padrão na próxima versão) |
| Teclas, legendas e voz | [Legendas automáticas](editor/legendas-automaticas.md) | O seu Mac escreve a legenda palavra por palavra, sem internet, com a palavra falada em destaque. | disponível (Criar estilo, Editar texto e olho na faixa na próxima versão) |
| Teclas, legendas e voz | [Voz limpa](editor/voz-limpa.md) | O ruído de fundo sai da sua voz por padrão, com o isolamento de voz do próprio macOS. | disponível (na aba Som na próxima versão) |
| Teclas, legendas e voz | [Volume da voz e do som do Mac](editor/volume-da-voz-e-do-som.md) | A sua voz e o som do Mac têm volumes separados, no vídeo todo ou num trecho, com entrada e saída suaves. | disponível (aba Som na próxima versão) |
| Teclas, legendas e voz | [Orbe da voz](editor/aura-da-voz.md) | Sem câmera, uma esfera líquida que pulsa com a sua voz fica sobre a tela, para o vídeo não perder a sua presença. | disponível |
| Cortes e formato | [Corte os silêncios](editor/cortar-silencios.md) | Um clique tira as pausas da fala, mas nunca os momentos em que você está mostrando algo na tela. | disponível (contagem antes de cortar na próxima versão) |
| Cortes e formato | [Cortar pelo texto](editor/cortar-pelo-texto.md) | Leia o que você falou, escolha as palavras que sobram e apague: o vídeo corta junto, sem caçar o ponto na timeline. | próxima versão |
| Cortes e formato | [Linha do tempo](editor/linha-do-tempo.md) | Divida, apare, reordene e duplique trechos numa linha do tempo que já abre preenchida, com desfazer em tudo. | disponível (clique, botão direito, opções no inspetor e nome das faixas na próxima versão) |
| Cortes e formato | [Transições](editor/transicoes.md) | Corte seco, mergulho em preto ou dissolver em cada emenda entre trechos, sem deixar o vídeo mais longo. | disponível (no botão direito e no inspetor na próxima versão) |
| Cortes e formato | [Velocidade](editor/velocidade.md) | Acelere a espera de um carregamento ou desacelere um detalhe, de 0,1× a 20×, com o som no tom certo. | disponível (no botão direito, no menu e no inspetor na próxima versão) |
| Cortes e formato | [Fontes por trecho](editor/fontes-por-trecho.md) | Ligue ou desligue a tela, a câmera, o som do Mac ou o microfone no vídeo todo ou só num trecho. | disponível (no botão direito e nas abas Apresentador e Som na próxima versão) |
| Cortes e formato | [Câmera automática](editor/camera-automatica.md) | Quando a tela fica parada e você só está falando, o vídeo passa a mostrar só você. Mexeu no mouse, a tela volta. | disponível (cada ponto como trecho na próxima versão) |
| Cortes e formato | [Proporções](editor/proporcoes.md) | Automático, 16:9, 1:1, 4:5 ou 9:16 num clique, mantendo cortes, zooms e legendas de cada versão. | disponível |
| Cortes e formato | [Vertical para o celular](editor/formato-vertical.md) | No 9:16, a tela segue o mouse e a câmera segue o seu rosto, com a câmera flutuando ou dividindo o quadro. | disponível |
| Cortes e formato | [Câmera que sai da frente](editor/bolha-da-camera.md) | A sua câmera numa bolha, nítida ou com a borda esfumada, que desliza quando o mouse chega perto e encolhe no zoom. | disponível (Distância da borda na próxima versão) |
| Cortes e formato | [Música e sons](editor/musica-e-sons.md) | Ponha uma trilha ou um efeito sonoro em faixas próprias, com volume, fade e a forma da onda à vista. | disponível (opções no inspetor e no botão direito na próxima versão) |
| Visual e exportação | [Fundos](editor/fundos.md) | Cores, degradês, suas imagens e vídeos ou os papéis de parede do Mac, até os animados, em volta da gravação. | disponível |
| Visual e exportação | [Margem, cantos e sombra](editor/moldura.md) | Margem, cantos arredondados, sombra, fundo desfocado e recorte da tela, tudo por controle deslizante. | disponível |
| Visual e exportação | [Estilos salvos](editor/estilos-salvos.md) | Salve o visual de um vídeo uma vez e aplique em outros, ou deixe valendo para todas as gravações novas. | disponível |
| Visual e exportação | [Exportação em MP4](editor/exportar-video.md) | Exporte de 720p a 4K, a 24, 30 ou 60 fps, em H.264 ou HEVC, com o andamento num cartão no canto. | disponível |
| Visual e exportação | [Exportação em GIF](editor/exportar-gif.md) | Um GIF que sempre cabe em 10 MB, em loop ou tocando uma vez, do trecho que você escolher. | disponível |

### [Com a sua IA](ia/index.md)

O Claude Code e o Codex editam as suas gravações pelo comando foca, com as mesmas ferramentas do editor.

| Funcionalidade | Em uma frase | Estado |
|---|---|---|
| [Edite com a sua IA](ia/agentes-de-ia.md) | O Claude Code e o Codex editam as suas gravações pelo comando foca, e você confere tudo no editor. | disponível |

### [O app](app/index.md)

O Foca fica na barra de menus, guarda as suas gravações em ordem e se atualiza sozinho.

| Funcionalidade | Em uma frase | Estado |
|---|---|---|
| [Suas gravações](app/biblioteca.md) | Todas as gravações numa página, com título, busca, filtro por data e Lixo, e a opção de duplicar uma edição. | disponível (Duplicar na próxima versão) |
| [Sempre à mão](app/barra-de-menus.md) | O Foca mora na barra de menus, abre com o Mac, pode ficar fora do Dock e solta memória quando está parado. | disponível |
| [Atualização com um clique](app/atualizacao-automatica.md) | O Foca avisa quando há versão nova e se atualiza com um clique, sem interromper uma gravação. | disponível |
| [Cinco idiomas](app/idiomas.md) | O Foca fala português, inglês, espanhol, francês e chinês simplificado, e segue o idioma do seu Mac. | disponível |
| [Aparência clara ou escura](app/aparencia.md) | Deixe o Foca claro ou escuro, mesmo com o Mac no outro tema, ou siga o tema do sistema. | próxima versão |

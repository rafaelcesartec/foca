---
version: 1
slug: "site-public-index-html"
primary_target: "site/public/index.html"
related_targets: ["site/public/features/index.html","site/public/download/index.html","site/public/donate/index.html","site/public/changelog/index.html","site/public/privacy/index.html"]
---

# Site do Foca (foca.rafaelcesar.com)

Escopo: o site inteiro em `site/public/` (Início, Recursos, Download, Roadmap, Doar, Novidades, Privacidade, 404). Modo: Persuade
no Início e no Download; Read em Recursos, Roadmap, Novidades e Privacidade, dentro do mesmo mundo.

Público e ação: quem grava demo, tutorial e vídeo de produto no Mac; a ação é baixar o Foca. Prova: vídeo real gravado e
exportado pelo Foca (antes e depois), o changelog real, o roadmap público. Sem depoimento, número de usuário nem "sem versão paga".

Restrições: paleta, foca em SVG e as três famílias da marca (docs/marca.html); seção centralizada, nunca título de um lado e
conteúdo do outro; nada imitando a interface do app; sem script de CDN; 5 idiomas pelo middleware (data-i18n).

## Direction contract

THESIS: Rolar o site é mergulhar num só mar: o amanhecer na superfície, a luz azul por baixo do gelo e a noite polar com a
aurora no fundo. O único vermelho é o do gravar, e o clique na água faz o que o Foca faz: o anel e o zoom. Recusa a página
escura com janela do app brilhando e grade de cartões.

OWN-WORLD: céu #DCE8EF com rosa de amanhecer, gelo #F5F8FA, glaciar #9CC3D8, tinta do mar #0E2A3B, noite polar #0F1B3F,
aurora menta #36E6A0 e violeta #9A62FF só na noite, vermelho REC #E5484D só na bola, no anel do clique e no ponto de gravar.
Newsreader 400 apertada nos títulos, Hanken Grotesk no texto, JetBrains Mono só em comando real. A luz muda com a
profundidade: texto escuro na superfície, claro no fundo. Um shader de água em tela cheia, a mesma linha d'água como emenda.

STORY: em segundos a pessoa entende que o Foca grava o Mac e devolve o vídeo editado, vê isso num vídeo real logo abaixo,
baixa de graça; quem fica desce até o roadmap, a privacidade, o código aberto e a doação.

FIRST VIEWPORT: tela cheia de água calma ao amanhecer em WebGL (foto frente de reserva), horizonte a uns 62%; topo com a foca
e Foca à esquerda, Recursos, Roadmap, Download, Doar, idioma e estrelas do GitHub; centro: título Newsreader de até 96 px,
uma linha de apoio, o botão Baixar para Mac em tinta do mar e a nota de requisitos; a bola vermelha boia à direita do centro.
Clicar na água: anel vermelho, ondulação e a câmera aproxima daquele ponto e volta. A borda de baixo já mostra a linha d'água
do vídeo real.

FORM: Mergulho polar, IMPECCABLE'S PICK, primeiro da minha lista; seed:12bc0e87ffbc1181. Interação-assinatura: clique na água
vira zoom com a curva do Foca. Movimento: a profundidade do scroll move a cor e a luz de um shader só; cada página vive numa
profundidade (Download na superfície, Recursos e Roadmap sob o gelo, Doar na aurora).

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance

## Momento memorável

O clique na água que aproxima, e a descida contínua do amanhecer à aurora.

## Em aberto

O vídeo profissional (gravação real com a Aurora, montada em HyperFrames) e o vídeo de antes e depois.

# Copy do site novo (branch site-novo)

Fonte da copy do redesenho de 03/12/2026. O inglês vai para `site/i18n/en.json` e o HTML; o português para
`site/i18n/pt-br.json`. Chave marcada **mantém** continua com o texto de hoje nos 5 idiomas. Chave que some sai dos 5
arquivos (o teste cobra chave sem uso).

Regras desta copy: título diz o resultado; uma ação por página (baixar); nada de "sem versão paga" (decisão do dono em
03/12); nada de número que não existe (downloads, usuários, depoimentos); sem rótulo acima de título, sem texto mono em
caixa-alta, sem contador 01/02/03, sem travessão.

## Navegação e rodapé (todas as páginas)

| Chave | en | pt-BR |
|---|---|---|
| nav.features | mantém | mantém |
| nav.roadmap (nova) | Roadmap | Roadmap |
| nav.changelog | mantém | mantém |
| nav.donate (nova) | Donate | Doar |
| nav.downloads | mantém | mantém |
| nav.menu, nav.pages, nav.language | mantém | mantém |
| footer.* | mantém | mantém |
| footer.roadmap (nova) | Roadmap | Roadmap |
| footer.donate (nova) | Donate | Doar |

Somem: nav.how, nav.ai, nav.sections, menu.all (o menu de recursos sai do topo).

## Início

| Chave | en | pt-BR |
|---|---|---|
| home.title | Foca: record your Mac and skip the edit | Foca: grave o seu Mac e pule a edição |
| home.desc | mantém | mantém |
| home.ogdesc | mantém | mantém |
| home.h1 | Record your Mac.<br class="quebra"> The video comes out edited. | Grave a tela do Mac.<br class="quebra"> O vídeo já sai editado. |
| home.lead | Foca notes where you clicked, what you typed and what you said. When you stop recording, the zooms, the smooth cursor and the captions are already in place. | O Foca anota onde você clicou, o que digitou e o que falou. Quando você para de gravar, o zoom, o cursor suave e as legendas já estão no lugar. |
| home.dl | mantém | mantém |
| home.watch (nova) | Watch the 1-minute film | Assistir ao filme de 1 minuto |
| home.fine | mantém | mantém |
| home.hint (nova) | Click the water. | Clique na água. |
| home.result.h2 | The same recording, before and after Foca. | A mesma gravação, antes e depois do Foca. |
| home.result.lead | Drag the line. On one side, the screen as it was recorded. On the other, what Foca hands back when you stop, with no adjustments. | Arraste a linha. De um lado, a tela como foi gravada. Do outro, o que o Foca entrega quando você para, sem nenhum ajuste. |
| home.result.before | mantém | mantém |
| home.result.after | mantém | mantém |
| home.pain.h2 | mantém | mantém |
| home.pain.lead | mantém | mantém |
| home.three.h2, home.three.lead, home.three.1-3.t/d | mantém | mantém |
| home.ai.h2, home.ai.lead, home.ai.q1-q4 | mantém | mantém |
| home.privacy.h2, home.privacy.lead, home.privacy.alt | mantém | mantém |
| home.roadmap.h2 (nova) | Built in the open. | Feito à vista. |
| home.roadmap.lead (nova) | Eleven releases in fifteen days. The roadmap shows what shipped, what is in progress and the ideas still on the table. | Onze versões em quinze dias. O roadmap mostra o que já saiu, o que está em andamento e as ideias ainda em avaliação. |
| home.roadmap.btn (nova) | See the roadmap | Ver o roadmap |
| home.oss.h2, home.oss.lead, home.oss.1-3, home.oss.term | mantém | mantém |
| home.faq.* | mantém | mantém |
| home.end.h2 | mantém | mantém |
| home.end.fine | mantém | mantém |
| home.support.h3, home.support.text, home.support.btn | mantém | mantém |

Somem do Início: home.all.* (a grade das quatro ferramentas), home.editor.alt, home.seal. home.open.* vai para a página
Download (mesmas chaves).

## Download

Mantém todas as chaves download.* e home.open.* (o passo a passo da primeira abertura, que passa a morar aqui), aviso.*.

| Chave | en | pt-BR |
|---|---|---|
| download.h1 | mantém ("Download Foca") | mantém |
| download.lead | mantém | mantém |

## Roadmap (página nova, /roadmap/)

| Chave | en | pt-BR |
|---|---|---|
| roadmap.title | Roadmap · Foca | Roadmap · Foca |
| roadmap.desc | What Foca already does, what is being built now and the ideas still being weighed. Foca is free and open source. | O que o Foca já faz, o que está sendo feito agora e as ideias ainda em avaliação. O Foca é grátis e de código aberto. |
| roadmap.h1 | Foca's roadmap | Roadmap do Foca |
| roadmap.lead | What shipped, what is being built now and the ideas still being weighed. Every step is public on GitHub. | O que já saiu, o que está sendo feito agora e as ideias ainda em avaliação. Cada passo fica público no GitHub. |
| roadmap.col.shipped | Shipped | Lançado |
| roadmap.col.progress | In progress | Em andamento |
| roadmap.col.planned | Planned | Planejado |
| roadmap.col.ideas | Ideas | Ideias |
| roadmap.version | Version {v} | Versão {v} |
| roadmap.aurora | Already in Aurora | Já na Aurora |
| roadmap.idea.h2 | Missing something? | Sentiu falta de algo? |
| roadmap.idea.text | Suggest it on GitHub, in English or Portuguese. | Sugira no GitHub, em português ou inglês. |
| roadmap.idea.btn | Suggest an idea | Sugerir uma ideia |

Os itens (`roadmap.<id>.t` e `roadmap.<id>.d`) moram em `site/i18n/*.json` e na página `site/public/roadmap/index.html`, a fonte do quadro desde que ela existe; o inglês é
tradução fiel, frases curtas. Em andamento ganha também:

| id | pt-BR | en |
|---|---|---|
| site | Este site novo / O site com o roadmap à mostra e o filme do Foca gravado com o próprio Foca. | This new site / The site with the roadmap in the open and a film of Foca recorded with Foca itself. |

## Doar

Mantém donate.*. Nada novo.

## Recursos, Novidades, Privacidade

Mantém todas as chaves. Só o desenho muda.

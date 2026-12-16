<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner-escuro-pt.jpg">
    <img src="docs/assets/banner-claro-pt.jpg" alt="Foca — Grave a tela. Pule a edição." width="100%">
  </picture>
</p>

<p align="center">
  <strong><a href="https://github.com/rafaelcesartec/foca/releases/latest/download/Foca.dmg">Baixar para Mac</a></strong> ·
  <a href="https://foca.rafaelcesar.com/pt-br/#comparar">Ver a demo · 28 s</a> ·
  <a href="#instalar">Instalar</a> ·
  <a href="https://foca.rafaelcesar.com/pt-br/roadmap/">Roadmap</a> ·
  <a href="README.md" lang="en">English</a>
</p>

**O Foca é um gravador de tela para Mac, grátis e de código aberto.** Grave o passo a passo no seu ritmo. O Foca aproxima os controles em que você clica e acompanha o texto enquanto você digita. Depois, dá para ajustar cada zoom.

Ou peça ao Claude Code ou ao Codex: o agente grava a demonstração, confere o que entrou no vídeo, edita e encaixa um apresentador. [Veja como](#grave-e-edite-com-seu-agente-de-ia).

## A mesma gravação, com e sem o Foca

Repare na paleta de comandos, no código Python e no resultado que aparece no terminal. **À esquerda**, a gravação original. **À direita**, os mesmos instantes com o Foca.

<a href="https://foca.rafaelcesar.com/pt-br/#comparar">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/assets/foca-demo.png">
    <img src="docs/assets/foca-demo.gif" width="100%" alt="Duas vistas do VS Code. À esquerda, a janela inteira. À direita, o Foca aproxima o código e depois o terminal.">
  </picture>
</a>

[Pause e arraste a barra para comparar os 28 segundos da gravação →](https://foca.rafaelcesar.com/pt-br/#comparar)

## Instalar

**macOS 15 ou mais recente · Apple Silicon e Intel · Sem cadastro**

[Baixe o Foca.dmg](https://github.com/rafaelcesartec/foca/releases/latest/download/Foca.dmg), abra o arquivo e arraste o Foca para Aplicativos. O app é assinado com Developer ID e notarizado pela Apple. Quando sai uma versão nova, o Foca oferece a atualização.

<details>
<summary>Instalar pelo Homebrew ou pelo Terminal</summary>

Com o [Homebrew](https://brew.sh), que também instala o comando `foca`:

```bash
brew install --cask rafaelcesartec/foca/foca
```

Ou rode o [instalador](site/public/install.sh) no Terminal:

```bash
curl -fsSL https://foca.rafaelcesar.com/install.sh | bash
```

</details>

## Sua primeira gravação

1. **Escolha uma tela ou janela** pelo ícone da foca na barra de menus. Se quiser, ligue a câmera, o microfone e o som do Mac.
2. **Grave o passo a passo.** Use <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>R</kbd> para começar ou parar e <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>P</kbd> para pausar ou continuar.
3. **Confira os blocos roxos.** Cada bloco é um zoom automático. Arraste as bordas para mudar a duração, clique para ajustar o enquadramento ou apague o bloco para mostrar a tela inteira.

[![Editor do Foca com a prévia do vídeo, as opções de fundo e os blocos roxos de zoom abaixo da gravação](site/public/img/editor-2000.webp)](site/public/img/editor-2784.webp)

## Recursos

| O que você quer fazer | Como fazer no Foca |
| --- | --- |
| Mostrar um bug | Exiba os atalhos e destaque os cliques. Exporte o passo a passo em um GIF de até 10 MB. |
| Narrar um tutorial | Isole a voz e corte os silêncios mantendo os trechos em que você clica ou digita. |
| Tirar uma frase que saiu errada | Selecione a frase na transcrição e apague. O Foca corta o trecho correspondente do vídeo e do áudio. |
| Gravar uma demo para Reels | Escolha 9:16, com a câmera em cima e a tela embaixo. O enquadramento acompanha o cursor. |
| Apresentar um produto | Escolha o fundo, ajuste as margens e a sombra e exporte em MP4 com H.264 ou HEVC, até 4K e 60 quadros por segundo. |

As legendas automáticas e o corte pela transcrição exigem **macOS 26 ou mais recente**. Dá para destacar cada palavra conforme você fala ou exportar as legendas em SRT.

[Explorar todos os recursos](https://foca.rafaelcesar.com/pt-br/features/) · [Ver o que vem por aí](https://foca.rafaelcesar.com/pt-br/roadmap/)

## Grave e edite com seu agente de IA

> Grave um tutorial na janela do VS Code. Espere três segundos, confira a primeira ação na prévia e salve o projeto.

Um agente com acesso a comandos locais pode escolher uma janela ou tela com `foca record sources` e conferir as permissões do app com `foca record status`. Durante a gravação, `foca record preview` mostra um quadro bruto. Nas gravações iniciadas pelo comando, a câmera, o microfone e o som do Mac começam desligados por padrão. Você pode pausar ou parar pela barra de menus a qualquer momento.

> Faça um GIF do bug de 0:02 a 0:10. Depois, exporte uma cópia da demo inteira na vertical para o Reels.

Peça ao Claude Code ou ao Codex, ou rode os mesmos comandos no Terminal. `last` é a gravação mais recente. Essas duas exportações preservam a proporção do projeto.

```bash
foca export last bug.gif --start 2 --end 10
foca export last demo.mp4 --aspect 9:16 --resolution 1080
```

Depois de editar, use `foca narration` com o ID do projeto para organizar o roteiro por cena. Importe um vídeo gerado na ferramenta de sua escolha com `foca add-presenter` ou em **Vídeo → Importar apresentador**. A voz do vídeo substitui o microfone durante o clipe. Para manter a voz original use `--audio off`.

Busque projetos com `foca list --search tutorial`. Use o campo `name` com `foca project duplicate` para editar uma cópia. Consulte os padrões de gravação com `foca settings` e os estilos salvos com `foca styles`.

Na primeira abertura ou em Ajustes → Agentes, escolha onde instalar a skill do Foca. O Claude Code usa `.claude`. Codex, Antigravity e Grok Build podem compartilhar a pasta `.agents`. Se pedir ao agente para editar o projeto, você vê as mudanças no editor aberto e pode desfazê-las.

[Consultar o guia de comandos](docs/comando-foca.md)

## Privacidade

Gravação, edição, transcrição e exportação acontecem no seu Mac. Por padrão, cada gravação fica em uma pasta `.foca` dentro de `~/Movies/Foca`. As edições ficam no arquivo `edits.json`. O original permanece intacto, mesmo se você desinstalar o app.

Para capturar a tela ou uma janela, permita a gravação de tela. A permissão de Acessibilidade ajuda o Foca a reconhecer controles e acompanhar a digitação. Câmera e microfone são opcionais.

O Foca só envia dados de uso e relatórios de falhas com sua autorização. Se usar um agente de IA, ele pode enviar conteúdo ao provedor dele. [Política de privacidade](https://foca.rafaelcesar.com/pt-br/privacy/)

## Desenvolver

O Foca é escrito em Swift com SwiftUI e AppKit. Use o Xcode 26 e leia o [guia do projeto](AGENTS.md) antes de alterar o código.

```bash
swift build
swift test
make run
```

`make run` abre o **Foca Dev**, um app separado com permissões próprias e gravações em `~/Movies/Foca Dev`.

## Licença

O código usa a [licença MIT](LICENSE). O nome Foca e o ícone da foca seguem a [política de marcas](TRADEMARK.md).

Feito por [Rafael César](https://rafaelcesar.com). [Contribua com o projeto](CONTRIBUTING.md) ou [ajude a manter o app assinado e notarizado](https://foca.rafaelcesar.com/pt-br/donate/).

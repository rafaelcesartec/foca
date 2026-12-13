<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner-escuro-pt.jpg">
    <img src="docs/assets/banner-claro-pt.jpg" alt="Foca: Grave a tela. Pule a edição." width="100%">
  </picture>
</p>

<p align="center"><a href="README.md">English</a> · <strong>Português</strong></p>

<p align="center"><a href="https://foca.rafaelcesar.com/pt-br/">Site</a> · <a href="https://foca.rafaelcesar.com/pt-br/roadmap/">Roadmap</a> · <a href="https://github.com/rafaelcesartec/foca/releases/latest/download/Foca.dmg">Baixar</a></p>

<p align="center">
  <a href="#recursos">Recursos</a> ·
  <a href="#como-funciona">Como funciona</a> ·
  <a href="#código-aberto-e-grátis">Código aberto</a> ·
  <a href="#instalar">Instalar</a> ·
  <a href="#requisitos">Requisitos</a> ·
  <a href="#para-agentes-de-ia">Para agentes de IA</a> ·
  <a href="#desenvolver">Desenvolver</a> ·
  <a href="#licença">Licença</a>
</p>

---

O **Foca** grava a tela do Mac, e o vídeo já sai editado. Enquanto você grava, ele anota onde você clicou, o que digitou
e o que falou. Quando você para, o zoom, o cursor suave, o fundo e a legenda já estão no lugar. Se quiser mexer, o editor tem só o essencial; se não quiser, é só exportar.

É um app nativo, escrito em Swift com SwiftUI e AppKit.

## Recursos

| | |
|---|---|
| 🎬 **Dois modos de gravação** | A tela inteira ou uma janela só, com câmera, microfone e o som do Mac juntos. Atalho global: <kbd>⌥</kbd><kbd>⇧</kbd><kbd>⌘</kbd><kbd>R</kbd>. |
| 🔍 **Zoom automático** | Aproxima quando você clica num botão, num campo ou começa a digitar, e segue o cursor sem tremer. |
| 🖱️ **Cursor redesenhado** | Suave, com estilo e tamanho à escolha, e efeitos de clique (onda, ponto ou faíscas). |
| ⌨️ **Teclas na tela** | Quem assiste vê os atalhos que você aperta. O texto digitado nunca aparece. |
| ✂️ **Cortes em um clique** | Tira os silêncios e as pausas, mas mantém os trechos em que você está clicando ou digitando. |
| 📝 **Cortar pelo texto** | Leia o que você falou, escolha as palavras que sobram e apague: o vídeo corta junto. |
| 🎥 **Câmera automática** | Quando a tela fica parada e você só está falando, o vídeo mostra só você. Mexeu no mouse, a tela volta. |
| 🎙️ **Voz limpa** | O ruído de fundo sai da sua voz, com o isolamento de voz do próprio macOS. |
| 🎞️ **Linha do tempo** | Já abre preenchida: divida, apare e reordene, com transições, velocidade de 0,1× a 20×, música e efeitos sonoros. |
| 🛟 **Gravação protegida** | Avisa quando o microfone está mudo e recupera a gravação se o app fechar no meio. |
| 📱 **Proporções** | Automático (o tamanho da tela, ou do monitor numa janela), 16:9, 1:1, 4:5 ou vertical 9:16, no botão do topo do vídeo. No vertical com câmera, você fica no terço de cima e a tela nos dois de baixo, acompanhando o mouse. |
| 💬 **Legendas** | Transcritas no próprio Mac, sem enviar nada para fora, com a palavra falada em destaque. Dá para arrastar. A transcrição precisa do macOS 26. |
| 🙂 **Câmera que segue o rosto** | No vertical só com a câmera, o enquadramento acompanha o seu rosto. |
| 🎨 **Fundo e moldura** | Papel de parede do Mac, degradê, cor ou foto, com desfoque ajustável. Na janela, você escolhe o tamanho do app no quadro. |
| 🌍 **Cinco idiomas** | A interface em português do Brasil, inglês, espanhol, francês e chinês simplificado. |
| 🤖 **Feito para agentes** | Peça ao Claude Code ou ao Codex: pelo comando `foca`, eles cortam gagueira, mudam a ordem, acertam zooms e legendas por você, e o editor aberto mostra cada mudança na hora. |

## Como funciona

1. **Grave.** Escolha Tela ou Janela na barra de menus, ou aperte <kbd>⌥</kbd><kbd>⇧</kbd><kbd>⌘</kbd><kbd>R</kbd>.
2. **Ajuste, se quiser.** O editor abre com tudo pronto: zooms, cortes e formato. Cada trecho liga ou desliga a
   tela e a câmera, e a câmera automática mostra só você quando a tela fica parada.
3. **Exporte.** MP4 de 720p a 4K, a 24, 30 ou 60 quadros por segundo (H.264 ou HEVC), ou um GIF que sempre cabe nos 10 MB do GitHub.

As gravações ficam em `~/Movies/Foca`, uma pasta `.foca` para cada uma. O que foi gravado nunca é alterado: as
edições vão para um `edits.json` ao lado, então dá para voltar atrás a qualquer momento.

## Código aberto e grátis

O Foca é grátis, com tudo liberado, sem conta e sem login. O código é aberto, sob a [licença MIT](LICENSE).

Se o Foca te poupa tempo, você pode [doar](https://foca.rafaelcesar.com/pt-br/donate/) pelo Pix, Liquid, GitHub Sponsors,
PayPal ou Ko-fi. As doações pagam, por exemplo, a conta de desenvolvedor da Apple que mantém o Foca assinado e notarizado.

## Instalar

[Baixe o Foca.dmg](https://github.com/rafaelcesartec/foca/releases/latest/download/Foca.dmg) (sempre a última versão), abra e arraste o Foca para Aplicativos. Ou, com o [Homebrew](https://brew.sh), que instala também o comando `foca`:

```bash
brew install --cask rafaelcesartec/foca/foca
```

Ou com uma linha no Terminal:

```bash
curl -fsSL https://foca.rafaelcesar.com/install.sh | bash
```

O Foca é assinado com o Developer ID da Apple e notarizado, então abre de primeira. Cada versão sai com o checksum SHA-256.

O Foca se atualiza sozinho: quando sai versão nova, ele oferece atualizar.

Para desinstalar, arraste o Foca para o Lixo. As gravações ficam em `~/Movies/Foca`.

## Requisitos

- macOS 15 ou mais novo, em Mac com Apple Silicon ou Intel.
- **As legendas automáticas pedem o macOS 26 ou mais novo** (usam o modelo de fala da Apple no próprio Mac), e o Cortar pelo texto também, porque lê as legendas. Todo o resto funciona no macOS 15.

### Permissões

Pedidas na primeira vez que o Foca precisa delas:

| Permissão | Para quê | |
|---|---|---|
| Gravação de tela | Gravar a tela e as janelas | Obrigatória |
| Microfone | Gravar a sua voz | Opcional |
| Câmera | Mostrar você no vídeo | Opcional |
| Acessibilidade | Saber se o clique foi num botão ou num campo, para o zoom acertar | Opcional |

## Privacidade

Sem conta. Gravar, editar, legendar e exportar acontece tudo no seu Mac. A rede serve para ver se há versão nova no
GitHub, baixá-la quando você pedir e, só se você aceitar, enviar dados de uso e relatórios de problemas anônimos.

## Para agentes de IA

O Foca não tem IA própria: quem pensa é o seu agente (o Claude Code ou o Codex), e o Foca é a ferramenta. O mesmo app, chamado pelo
terminal, lê, edita e exporta gravações sem abrir janela. Se a gravação estiver aberta no editor, cada mudança
aparece na hora e pode ser desfeita.

Ao abrir, o Foca instala o comando `foca` e a skill que ensina o Claude Code e o Codex a usá-lo (em **Ajustes**, você
escolhe onde a skill fica). Depois, é só pedir:
*"corta os silêncios da última gravação, passa para o vertical e exporta"*.

```bash
foca cut-silences last
```

```bash
foca aspect last 9:16
```

```bash
foca export last ~/Desktop/video.mp4 --resolution 1080
```

Todos os comandos estão em [docs/comando-foca.md](docs/comando-foca.md).

## Desenvolver

```bash
swift build
```

```bash
swift test
```

O código é dividido em camadas que só dependem das de baixo:

```
Sources/Foca/
  Model/       o que é uma gravação e suas edições, e o formato no disco
  Recording/   grava tela, áudio, câmera e eventos
  Render/      monta cada quadro e exporta o vídeo
  UI/          peças de interface usadas por mais de uma janela
  Editor/      a janela do editor
  App/         barra de menus, Início, ajustes, permissões e janelas
```

Antes de mexer no código, leia o [AGENTS.md](AGENTS.md). Ele explica as camadas, os nomes, os testes e o jeito
de trabalhar no projeto, e vale tanto para pessoas quanto para agentes de IA.

## Licença

[MIT](LICENSE) (em inglês). O nome Foca e o ícone da foca são marcas e não entram na licença: veja o
[TRADEMARK.md](TRADEMARK.md). Contribuições são bem-vindas: veja o [CONTRIBUTING.md](CONTRIBUTING.md).

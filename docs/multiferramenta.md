# Foca multiferramenta

Decidido em 26/11/2026. O Foca deixa de ser só gravador e editor: vira um app da barra de menus com várias
ferramentas para o dia a dia no Mac, no desenho do CleanShot X. Como
construir cada ferramenta: o estudo do Snapzy, um clone do CleanShot em Swift, em `docs/snapzy.md`.

## As ferramentas, por ordem de importância

| # | Ferramenta | O que é | Situação |
|---|---|---|---|
| 1 | Gravar | Tela ou janela, com câmera e microfone | Pronto |
| 2 | Editor | Abre sozinho depois de gravar; Início | Pronto |
| 3 | Teclas na tela | Só no vídeo, na edição (aba Teclas do Inspector, com as opções do KeyCastr). O modo ao vivo, fora da gravação, saiu em 26/11/2026 | Pronto |
| 4 | Copiar texto (OCR) | Seleciona uma área e o texto vai direto para a área de transferência, sem print | Novo |
| 5 | Tudo em um | Um atalho só: escolher na tela o que pegar e o que fazer | Novo |
| 6 | Ajustes | Uma aba por ferramenta, mais Atalhos | Hoje é uma página só |
| 7 | Capturar tela | Print de área, janela ou tela | Novo |
| 8 | Fundo na captura | A janela capturada sobre os fundos do Foca (a "Background tool" do CleanShot) | Novo |

Ainda sem decisão: anotar, sobreposição de acesso rápido depois da captura, captura fixa na tela e histórico.

## Lançamento

1. Lançar com 1, 2 e 3, que já existem.
2. Depois, em paralelo: 4, 5, 6, 7 e 8, nessa ordem.

O Foca é grátis e de código aberto (ver "Licença").

## Como cada ferramenta aparece

Cada ferramenta tem as mesmas três portas: um atalho global, uma linha no menu da foca e uma página na barra lateral
da janela Início, com o liga e desliga e os ajustes dela (decidido em 26/11/2026; antes era uma aba nos Ajustes).

### Menu da foca

O clique na foca abre o menu de ações, com o atalho de cada uma ao lado, como no CleanShot. Gravar direto fica
no atalho.

```
Tudo em um                ⌥⇧⌘A
──────────────
Gravar tela ou janela…    ⌥⇧⌘R   ← abre os cartões de hoje (Mac, Câmera, Microfone)
Capturar tela             ⌥⇧⌘4
Copiar texto da tela      ⌥⇧⌘T
──────────────
Início
Ajustes…  ·  Sair
```

Os atalhos são sugestões; todos ficam editáveis na aba Atalhos.

### Tudo em um

1. ⌥⇧⌘A escurece a tela.
2. Escolher o que pegar: passar o mouse destaca uma janela, clicar no fundo pega a tela inteira, arrastar marca uma
   área.
3. Uma barrinha perto da seleção mostra **Foto**, **Gravar** e **Copiar texto**. Ela lembra a última seleção, para
   refazer a mesma captura.

O Foca não grava área (o Mac já faz isso): com uma área marcada, Gravar fica apagado com o aviso "A gravação é da
tela ou de uma janela". Foto e Copiar texto valem para área, janela e tela.

### Copiar texto

- ⌥⇧⌘T, uma mira, arrastar a área: o texto vai para a área de transferência, e aparece o balão "Texto copiado ·
  3 linhas". Um QR code copia o link dele.
- Na aba do Ajustes: manter as quebras de linha, som ao copiar e detectar links.
- A imagem vem do ScreenCaptureKit (a permissão de gravação já existe) e o texto, do Vision da Apple: roda no Mac,
  sem internet, e detecta o idioma. A regra "sem IA da Apple" é sobre modelos que geram texto; o Vision só lê.

### Capturar tela e fundo

- Área, janela ou tela. A imagem é copiada e salva na pasta escolhida, com uma miniatura no canto que some sozinha.
- Fundo na captura (item 8): a janela capturada sobre os fundos que o editor já tem (degradês, cores, papéis de
  parede do Mac), com margem e sombra.

### Ajustes em abas

Geral (abrir ao iniciar, Dock, pasta), Atalhos (todos os atalhos globais, editáveis), Gravação e Agentes. Os
ajustes de cada ferramenta (Copiar texto, Capturas) ficam na página dela na janela Início, não aqui: um
lugar só por ajuste. O menu da foca é o que fazer agora; os Ajustes, o comportamento do app.

## No código

- Camada nova `Capture/`: tirar a imagem de uma área, janela ou tela e ler o texto dela. Sem interface; usa só
  `Model`. As janelas de seleção sobre a tela ficam em `App/`, como as de hoje (contagem, borda de luz).
- A mesma seleção serve a Foto, Copiar texto e Tudo em um. O fundo na captura reaproveita os fundos de `Render`.

## Ordem de construção (depois do lançamento)

1. Seleção na tela: área, janela, tela, lupa e Esc.
2. Copiar texto, já com o menu de ações no clique da foca.
3. Capturar tela.
4. Tudo em um.
5. Ajustes em abas com os atalhos editáveis.
6. Fundo na captura.

## Licença

MIT ([LICENSE](../LICENSE)), com a marca à parte ([TRADEMARK.md](../TRADEMARK.md)). Decidido em 02/12/2026: o Foca
é grátis, sem conta, e cresce pela comunidade; as doações (GitHub Sponsors) pagam os custos, como a conta de
desenvolvedor da Apple. O nome Foca e o ícone da foca não entram na licença: um fork precisa de outro nome e outro ícone.

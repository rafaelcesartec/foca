# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

O app é macOS nativo (Swift 6, SwiftUI + AppKit, macOS 15+); este registro serve ao site foca.rafaelcesar.com
(`site/`, HTML/CSS/JS estático no Cloudflare Pages, com Functions que traduzem as páginas).

## Users

Devs, fundadores e criadores que gravam a tela do Mac para demos, tutoriais e vídeos de produto, e não querem
passar uma hora editando um vídeo de dez minutos. Usam o Claude Code ou o Codex no dia a dia.

## Product Purpose

O Foca grava a tela do Mac (tela ou janela, câmera, microfone, som do Mac) e entrega o vídeo já editado: zoom onde
você clicou, cursor suave, câmera que sai da frente, legendas e corte de silêncios. Sucesso no site: a pessoa baixa
o Foca, abre na primeira vez sem travar no aviso do macOS e volta para acompanhar o que vem a seguir.

## Positioning

Um editor comum só recebe a imagem. O Foca grava também onde o mouse andou, em qual controle você clicou e o que
digitou e falou, e a edição vem dessas anotações. Pelo comando `foca`, o Claude Code e o Codex editam a gravação
("corta os silêncios", "deixa na vertical") com as mesmas regras do editor. Grátis, código aberto (MIT), sem conta.

## Operating Context

Baixa-se pelo `Foca.dmg` do site ou pelo Homebrew. Dois canais: Foca (estável) e Foca (Aurora), que recebe a `main`
antes e convive no mesmo Mac. Assinado com o Developer ID da Apple e notarizado desde a 0.4.2: abre de primeira, sem aviso.
O site fala 5 idiomas (en, pt-BR, es, fr, zh); o inglês é a fonte e as traduções ficam em `site/i18n/`.

## Capabilities and Constraints

- Ferramentas: Gravar, Editor, Teclas na tela, comando `foca` para agentes. Em planejamento: copiar texto (OCR),
  tudo em um, capturar tela, fundo na captura (`docs/multiferramenta.md`).
- Legenda automática pede macOS 26. Exporta até 4K, em 16:9, 1:1, 4:5, 9:16 e GIF.
- Tudo acontece no Mac: sem nuvem e sem conta. Dados de uso e de problemas só saem com o aceite da pessoa.
- Só macOS. Sem versão para Windows ou Linux.

## Brand Commitments

Manual em `docs/marca.html`. A foca equilibrando a bola vermelha (o botão de gravar) é um SVG só, nunca redesenhado
nem gerado por modelo de imagem. O vermelho é só do que é gravar. Fala como alguém que entende do assunto e tem
pressa de ajudar: frases curtas, voz ativa, sem palavra de enfeite, sem nome de concorrente.

## Evidence on Hand

- Capturas reais do editor em `site/public/img/` e o próprio app para gravar demonstrações novas.
- Fotos do Ártico já licenciadas no site (`site/public/img/`).
- O changelog real em `site/public/changelog/` e as funcionalidades em `docs/funcionalidades/`.
- Não há depoimentos, números de usuários nem logos de clientes: não inventar.

## Product Principles

1. Mostrar o app de verdade: vídeo e captura reais do Foca, nunca animação imitando a interface.
2. Uma ação por página: baixar o Foca.
3. Transparência de projeto aberto: o que está feito, sendo feito e por vir fica à mostra.
4. Nada prometido que o app não faça sozinho.

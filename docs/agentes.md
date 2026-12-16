# Foca para agentes

A pessoa pede o vídeo à IA que já usa. O agente opera o aplicativo demonstrado com Computer Use
e controla o Foca pelo comando local. O Foca grava, guarda o projeto e executa a edição. A skill
ensina o fluxo. Não há chat, conta ou modelo de IA dentro do Foca.

## Estado da implementação

A configuração inicial, as consultas de fontes e permissões, o controle da gravação e a prévia
bruta estão implementados. A linha do tempo informa os limites originais dos trechos e as anotações.
A captura de eventos foi verificada com Computer Use do Codex no VS Code. A CLI também controla
os projetos da biblioteca, os padrões de gravação e os estilos de edição. O apresentador externo entra como clipe editável. Ainda falta validar
com outros clientes e mouse físico. A skill distribuída com
o app descreve as operações disponíveis.

## Duas formas de gravar

- **Por conta do agente.** “Use o Foca e ensine a emitir o novo relatório do meu sistema.”
  O agente prepara dados de demonstração, faz o login antes da gravação, ensaia os passos,
  escolhe a janela e confere a captura. Entrega o projeto salvo. Se a pessoa pedir edição,
  retoma o mesmo projeto, corta esperas, explica as etapas com legendas ou adiciona uma
  narração fornecida pelo agente e exporta. Evitar repetir ações com efeitos reais.
- **Com quem apresenta.** “Grave minha câmera e o VS Code daqui a três segundos. Vou falar e
  você vai mostrando.” A IA que ouve a pessoa controla o computador. A pessoa pode assumir o
  mouse, pausar, continuar e parar pelo Foca. A voz e a câmera entram só quando pedidas.
  O agente respeita a pausa e a parada manuais.

## Entregas em ordem

### 1. Primeira abertura e preparação

- Após as permissões do macOS, oferecer configuração opcional no Início. Permitir pular,
  escolher o alcance e rever tudo em Ajustes → Agentes. Explicar o que a skill instala,
  mostrar um pedido que já funciona e indicar conflitos de arquivos. Preservar a escolha de
  quem atualiza, inclusive quem desligou a instalação. O Foca Dev só gerencia o comando foca-dev.
- O Claude Code usa [a pasta .claude](https://code.claude.com/docs/en/skills).
  [Codex](https://developers.openai.com/codex/skills/), [Antigravity](https://antigravity.google/docs/skills/)
  e [Grok Build](https://grok.com/help/customization/skills) leem a pasta compartilhada .agents.
  Outras ferramentas podem ler essas pastas. Instalar o guia local não concede acesso ao Mac
  nem confirma que a IA o carregou. Testar cada cliente em uma sessão nova.
- Expor as permissões vistas pelo comando e as fontes disponíveis. Sem pedir acesso em segundo
  plano. Listar IDs de telas, janelas, microfones e câmeras. Se duas janelas servirem,
  conferir o título e pedir a escolha quando persistir ambiguidade.
- Aceite em uma conta limpa e em uma atualização. Pular, reabrir, ligar uma instalação, mudar
  o alcance, trocar a pasta, desligar e conferir os links. Testar conflito, agente ausente e
  falta de permissão. Não alterar a biblioteca nem as preferências da produção pelo Dev.

### 2. Controle de gravação e conferência ao vivo

Os comandos disponíveis em cada build ficam em
`foca help` e [no guia da skill](comando-foca.md).

| Operação | Resultado esperado |
| --- | --- |
| `record sources` | Listar os IDs vistos pela instância do app que vai gravar. |
| `record start --window ID --countdown 3` ou `--display ID` | Validar a fonte exata, contagem e dispositivos. Retornar a sessão e a fonte efetiva quando o gravador aceitar o primeiro quadro. |
| `record status` | Estado, sessão, alvo, tempo útil, fontes, primeiro quadro e avisos. JSON pequeno, sem imagem. |
| `record preview SESSÃO saída.png` | Último quadro bruto aceito pelo gravador, instante e identificação da sessão. |
| `record pause SESSÃO` e `record resume SESSÃO` | Estado confirmado. Repetir uma ordem mantém o estado pedido. |
| `record stop SESSÃO` | Esperar os arquivos fecharem e devolver o caminho do projeto pronto para editar. |
| `record cancel SESSÃO` | Cancelar a contagem. Descartar uma gravação em curso só com pedido explícito e confirmação por `--discard`. |

- A instância do app é dona de uma única RecordingSession. Menu, atalhos e CLI compartilham
  as ações. A CLI termina após a resposta. Usar comunicação local restrita ao usuário, com
  verificação do cliente, separação Dev/produção e tempo limite. Não transmitir quadros,
  nomes de janelas nem comandos de captura por notificações públicas. Manter o indicador e a
  parada manual visíveis. Não abrir o editor nem tirar o foco ao parar pela CLI.
- Consultar permissões na instância que grava antes de começar. Os acessos de um terminal
  podem diferir dos do app. Configurar a sessão sem mudar preferências futuras. Recusar alvo
  ausente, dispositivos indisponíveis, segunda gravação e comandos atrasados de outra sessão.
  Preservar a recuperação de arquivos se o agente sumir ou o app cair.
- A prévia responde **o que entrou na gravação**. Usar o quadro de RecordingWriters após
  `screen.append` ter sucesso, nunca uma nova captura do monitor. Gerar a imagem sob demanda,
  fora da fila crítica, sem zoom, cursor composto, legendas, fundo ou câmera sobreposta.
  Informar quando ainda não há quadro. Na pausa, identificar o último quadro gravado.
  Tela parada pode continuar válida. Não guardar prévias por padrão.
- A skill verifica a primeira imagem, a primeira ação visível e mudanças de janela ou diálogo.
  Entre esses momentos usa o estado barato. Alertar sobre atividade repetida fora da área,
  queda do fluxo e microfone silencioso. Um aviso pede verificação, nunca troca de tela automática.
  Se o conteúdo estiver errado, pausar, preservar a tomada e corrigir o alvo antes de prosseguir.
- Aceite em dois monitores. Gravar A e agir em B deve revelar A na prévia. Mover a janela
  selecionada, abrir um diálogo separado, pausar, retomar e parar pelo menu. Comparar a prévia
  com `frame --raw` no instante correspondente. Validar primeiro clique e tempo sem pausas.

### 3. Fidelidade do Computer Use

- Repetir a mesma demonstração curta no VS Code com mouse físico e com cada agente disponível.
  Cobrir movimento, clique, arrasto, tecla, atalho, colagem, digitação rápida, Acessibilidade
  e monitor secundário. Comparar o vídeo bruto, eventos e resultado exportado.
- Medir onde o ponteiro ou as teclas se perdem antes de alterar EventRecorder. Distinguir
  posição no instante do evento e posição consultada depois. Ações de Acessibilidade podem
  não gerar cliques. Não inventar teclas para colagens nem registrar conteúdo de senhas.
- Permitir marcações temporais da demonstração para orientar cortes, destaques e explicações.
  Usar o relógio do vídeo e descontar pausas. Manter qualquer anotação declarada separada dos
  eventos observados. Testar projetos antigos e não tocar na mídia bruta.

#### Resultado no Foca Dev

Na janela de teste do VS Code em um monitor secundário, o monitor global do AppKit perdeu
os três cliques enviados pelo agente. A leitura passiva dos eventos do macOS com Acessibilidade
recuperou os três, o arrasto, as teclas e os atalhos. O Foca mantém a alternativa do AppKit
quando a leitura direta está indisponível. Atribui o evento à janela e ao processo quando os
IDs estão presentes. Quando só chega o processo, duas janelas do mesmo aplicativo podem se
confundir. Uma ação de Acessibilidade sem evento continua sem registro de clique.

Ao gravar uma janela, testar a digitação rápida, o arrasto entre duas palavras e uma busca com
⌘F. Conferir as posições normalizadas e o resultado com `frame --raw`, `timeline` e o MP4.
O cursor independente deve alcançar o alvo ao clicar. Usar `record mark SESSÃO "Buscar"`
antes da busca, repetir depois de uma pausa e comparar os tempos. Conferir se o marcador
aparece em ambas as cópias depois de duplicar o trecho e some quando removido.

### 4. Biblioteca, edição e entrega

- Conferir cada ação de interface contra a CLI, incluindo duplicar, renomear, revelar e mover
  para o Lixo. Usar ID explícito e confirmação para descartar. Proteger projeto aberto ou em
  gravação. Não confiar em `last` para continuar um trabalho.
- Expor ajustes de gravação e edição com as mesmas validações da interface. Distinguir ajustes
  da tomada de mudanças permanentes. Manter consentimento, permissões do sistema e publicação
  externa sob controle da pessoa.
- Validar fluxo completo com uma demonstração de produto e uma evidência para revisão da Meta.
  Fazer cortes e legendas, inspecionar os efeitos só na pós-produção, exportar, reabrir e
  alterar o mesmo projeto. Entregar o arquivo local e o caminho do projeto.
- Atualizar a skill junto com cada comando. Testar descoberta, invocação e uso visual por
  agentes sem terminal. Avaliar MCP quando houver cliente que precise dele. O suporte
  a um cliente só é confirmado após o teste real.

#### Resultado no Foca Dev

- A busca de `list` usa os filtros do Início. `project` opera pelo ID da biblioteca. A cópia
  recebe um ID próprio. O descarte exige `--confirm`, recusa caminhos, links, projetos abertos
  e tomadas incompletas e usa o Lixo do Mac. As operações sobre projetos são individuais.
- `settings set` grava os padrões do painel e dos atalhos. `record start` continua independente
  e aceita também câmera sozinha, espelho e visibilidade do Foca. `set` edita apenas um projeto.
  `styles` salva, renomeia, substitui e remove visuais e escolhe o padrão dos próximos vídeos.
- Ensaios locais com dados fictícios cobriram a emissão de um relatório e a conexão de uma página
  para simular uma evidência de revisão. As duas gravações passaram por corte, legenda, exportação,
  reabertura e nova edição. A cópia preservou a mídia original. Nenhuma submissão externa foi feita.

### 5. Narração e apresentador gerados fora do Foca

1. Fechar primeiro os cortes e a velocidade. A IA já tem o objetivo e os passos que executou.
   Usar `timeline` para duração, trechos, palavras, cliques e zooms no tempo da edição.
   Usar os limites originais de cada trecho para buscar imagens de referência com
   `frame --raw`, inclusive após corte, aceleração, repetição e reordenação.
2. A IA confere os passos nas imagens e escreve um roteiro por cena. Cada cena identifica
   a ação e o resultado visível, início e fim no vídeo final, duração disponível, fala,
   idioma, pausas e o instante em que cada ação precisa coincidir com a voz. Se não há fala,
   começar pelos passos e pelas imagens. Um clique sozinho não explica o que aconteceu.
3. Para a ferramenta escolhida pela pessoa, levar por padrão só roteiro, idioma, tempos
   e referência ao modelo de voz e imagem autorizado. Não enviar gravação, credenciais ou
   dados de clientes sem autorização. Começar por uma cena e comparar a duração real com
   o intervalo. Se a fala não couber, encurtar o texto ou ajustar o trecho antes de gerar o resto.
4. Só voz já pode voltar por `add-audio` com início no tempo editado. Para vídeo, permitir
   importar o apresentador para `media/` em faixa editável, alinhar por cena e escolher o áudio
   uma vez. Preservar `camera.mov`, o microfone e a mídia bruta. Reusar posição, máscara e
   tamanho do apresentador no editor e na exportação. Identificar cenas que perdem a sincronia
   após novos cortes. A leitura de projetos sem essa faixa continua igual.
5. Aceite com e sem legenda, voz isolada e vídeo com áudio, fala mais longa, cena duplicada,
   projeto reaberto e exportação vertical. Conferir sincronismo, ausência de voz duplicada
   e se o rosto cobre o controle demonstrado. O Foca não precisa conhecer a API do fornecedor.

#### Uso no Foca Dev

`narration` organiza as cenas para o agente escrever a fala. `add-presenter` importa o resultado
local. O clipe reaproveita os controles de mídia, conserva a imagem e a voz juntas e identifica
o intervalo original de tela para detectar mudanças internas. `media --sync` confirma uma revisão.
O arquivo externo é copiado para o projeto. O Foca não transmite imagens ou áudios a fornecedores.

### Exemplo de sincronização

O agente abre o formulário de relatórios no segundo 8 da gravação. Na edição, o trecho de 6 a 10 s
aparece duas vezes a 2×, de 0 a 2 s e de 2 a 4 s. A ação aparece nos segundos 1 e 3 do vídeo final.
Para narrar só a segunda vez, o agente consulta o quadro bruto do segundo 8, escreve a fala para o
intervalo de 2 a 4 s e encaixa o áudio no segundo 2. O fornecedor de voz só precisa do texto e do
tempo disponível. A cópia anterior continua sem narração.

## Critério de lançamento

Rodar os testes Swift, verificar os cinco idiomas e exercitar o fluxo no Foca Dev.
Nenhuma imagem, caminho, texto ou tecla vai para a telemetria. Documentar os limites de cada
cliente. Publicação e distribuição ficam para uma decisão separada.

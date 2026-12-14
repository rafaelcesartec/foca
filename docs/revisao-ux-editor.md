# Revisão de UX do editor · 14 de dezembro de 2026

**Implementado no Foca Dev.** A revisão abaixo registra os problemas antes da mudança e os critérios usados para verificar as soluções. A prévia grande, os três painéis redimensionáveis e o acesso direto a Exportar foram mantidos.

- Cortar pelo texto afeta a ocorrência escolhida. A faixa de legendas, a prévia e o SRT usam as palavras que sobraram em cada cópia. Corrigir a grafia da frase original continua valendo para todas as cópias.
- Escolher o ponto de um zoom só confirma a mudança ao clicar no vídeo. A ampliação pode ser ajustada diretamente no inspetor.
- O GIF aproveita a marcação e ocupa a barra de reprodução. O MP4 mantém **Vídeo inteiro** como padrão e oferece **Intervalo** quando há uma marcação.
- A aba Legenda começa pelas ações de texto. A barra indica a velocidade da prévia, a tesoura identifica o alvo e as listras indicam a parte que vai sair.

## 1. Corrigir ações que surpreendem

### Cortar uma palavra só onde ela foi selecionada

**Reproduzido em teste.** Dupliquei um trecho de 4 s com “eu hum acho”. Selecionei só o segundo “hum”, que ocupa 0,5 s até a próxima palavra.

| Caminho | Resultado no vídeo editado | Duração |
|---|---|---|
| Cortar pelo texto | eu acho · eu acho | 7 s |
| Apagar o intervalo de 5,5 a 6 s | eu hum acho · eu acho | 7,5 s |

O [corte por texto](../Sources/Foca/Editor/TranscriptOperations.swift) identifica a cópia, mas devolve tempos da gravação original. O [corte por tempo de origem](../Sources/Foca/Editor/SilenceCuts.swift) atinge as duas. A pessoa só percebia o problema ao revisar a outra cópia.

Usar a ocorrência no vídeo editado para calcular tanto o resumo do botão quanto o corte. Preservar a regra de corte global de silêncios. **Aceite** — os dois caminhos acima deixam 7,5 s. Repetir com a segunda cópia acelerada e confirmar que um ⌘Z restaura a edição inteira.

### Fazer Cancelar desistir da mudança de foco

**Identificado no código.** Em um zoom que segue o mouse, [Ponto fixo](../Sources/Foca/Editor/EditorItemOptions.swift) fixa a posição e limpa os movimentos de acompanhamento antes de a pessoa escolher onde focar. [Cancelar](../Sources/Foca/Editor/PreviewArea.swift) e Esc só fecham a mira. Pelo menu de contexto, a mudança já espera a escolha.

Para um zoom, usar o mesmo fluxo do menu. **Aceite** — ao cancelar, o zoom continua automático, com os mesmos movimentos e sem uma nova ação no histórico. Ao confirmar, um ⌘Z desfaz a escolha inteira.

### Levar o intervalo marcado até a exportação

**Reproduzido em teste.** Com a agulha em zero, marquei de 2 a 6 s. O [modo GIF](../Sources/Foca/Editor/EditorGIF.swift) abriu de 0 a 10 s e [limpou a marcação](../Sources/Foca/Editor/EditorModel.swift). Cancelar deixou o intervalo vazio.

- Abrir o GIF nos 4 s marcados. Fora do limite de 1 a 20 s, explicar o limite ao ajustar a janela. Ao cancelar, recuperar a marcação se a edição ainda tiver os mesmos tempos.
- O [MP4](../Sources/Foca/Editor/ExportPanel.swift) exporta o vídeo inteiro. Com um intervalo ativo, explicitar **Vídeo inteiro · 19,8 s** antes de salvar. Como melhoria separada, oferecer **Intervalo · 4 s** com duração, tamanho e legendas correspondentes. Um simples clique num clipe não deve limitar a exportação.

**Aceite** — conferir início, fim e duração do arquivo. Exportar um trecho deve preservar a montagem completa. O [Final Cut Pro](https://support.apple.com/pt-pt/guide/final-cut-pro/ver0192a47b8/mac) também distingue marcar um intervalo de selecionar um clipe para exportar.

## 2. Deixar as funções mais fáceis de encontrar

| Tarefa | Onde há atrito | Mudança a testar |
|---|---|---|
| Cortar uma fala | Em 1024 × 640, a aba [Legenda](../Sources/Foca/Editor/EditorCaptions.swift) mostra os estilos e deixa as ações de texto abaixo da dobra. | Pôr **Corrigir texto** e **Cortar pelo texto** logo após a contagem, inclusive com a legenda oculta. Manter claro que a segunda ação corta o vídeo. |
| Ajustar um zoom | O [inspetor](../Sources/Foca/Editor/EditorItemOptions.swift) esconde o controle atrás de “Ampliação própria”. O [zoom automático](../Sources/Foca/Model/ZoomPlan.swift) pode ampliar mais ou menos que o valor da faixa. | Mostrar **Ampliação deste zoom** com o valor efetivo que aparece no bloco. Alterar o valor cria a exceção. **Voltar ao automático** restaura a regra da faixa. |
| Dividir ou aparar | A [tesoura](../Sources/Foca/Editor/EditorSelection.swift) pode dividir uma frase, áudio, vídeo ou as duas pontas do intervalo. A dica diz “Dividir na agulha”. | Usar o alvo real na dica, no menu e no VoiceOver. Ao focar os dois botões de aparar, listrar só a parte do trecho que sairá. Preservar os atalhos. |
| Manter uma pausa | A [marca do silêncio](../Sources/Foca/Editor/EditorSilences.swift) cobre a miniatura, mas só a faixa inferior de 15 pt aceita o clique quando há miniaturas. | Concentrar o destaque na área clicável e instruir **Clique na parte listrada para manter a pausa**. Preservar o clique de navegação na miniatura. |
| Conferir o resultado | O [1× da barra](../Sources/Foca/Editor/PlaybackButtons.swift) controla a prévia. A velocidade do trecho altera o arquivo. | Fora de 1×, mostrar **Prévia 2×** junto ao controle quando couber. Reservar **Velocidade do trecho** ao ajuste que sai no vídeo. |

Em 640 × 480, a barra do GIF cobriu parte do inspetor e da prévia durante o cálculo. Testaria colocá-la no espaço da barra de edição enquanto o modo estiver ativo, mantendo reprodução, cancelamento e exportação acessíveis.

## 3. Validar antes de redesenhar

Com uma gravação curta que tenha voz, duas pausas e zooms automáticos, pedir a quem nunca usou o Foca que faça as tarefas abaixo sem indicar o nome dos controles.

1. “Tire o segundo ‘hum’ e deixe o primeiro.”
2. “Deixe esta pausa para dar tempo de ler. Tire as outras.”
3. “Aproxime só este botão. Experimente mudar o foco e desista.”
4. “Assista ao dobro da velocidade e salve quatro segundos em GIF.”

Registrar o primeiro clique, os pedidos de ajuda e o que a pessoa acha que vai mudar antes de confirmar. Conferir o arquivo final e repetir com alguém que já edita por teclado. Priorizar erros que passam despercebidos sobre segundos economizados.

**Base da revisão** — capturas de teste em 1280 × 760, 1024 × 640 e 640 × 480, testes de regras do editor e leitura do código. Usei as [heurísticas de Nielsen](https://media.nngroup.com/media/articles/attachments/Heuristic_Summary1_Letter-compressed.pdf) para avaliar visibilidade, prevenção de erros e controle. As capturas fora da tela não registraram o quadro do player. As tarefas acima ainda precisam ser observadas com pessoas usando o app.

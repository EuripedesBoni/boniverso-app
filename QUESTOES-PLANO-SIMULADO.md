# BoniVerso | Questões, plano mensal e simulado semanal
- Menu: Questões, Meu plano de estudos e Simulado semanal. Módulos no arquivo questoes.html.
- Banco inicial: 24 questões autorais e 9 questões oficiais referenciadas ao PDF do Instituto Verbena/UFG (Carmo do Rio Verde, 13/12/2026). Gabarito final de 22/12/2026 verificado; questão 04 anulada excluída. Questões oficiais não são transcritas; o aluno abre o caderno.
- Plano mensal: correções finalizadas, não arquivadas, critérios ENEM (0–200) e Verbena (20/20/20/40), normalização percentual, duas prioridades, tarefas e metas. Sem correção suficiente: plano diagnóstico. Atualização no primeiro dia de cada mês, 06h São Paulo. Histórico mensal preservado.
- Treino: filtros, avaliação server-side, comentários por alternativa, histórico e revisão dos erros. O gabarito não é enviado até confirmar a alternativa.
- Luna: Edge Function boniverso-question-ai, usa OPENAI_API_KEY e BONIVERSO_AI_ENABLED existentes. Alunos: 10 questões por semana (fuso São Paulo; segunda-feira), 1–5 por solicitação, quota reservada antes da chamada. Questões privadas, sem notas oficiais. Docentes: rascunhos, revisão e publicação administrativa do banco; simulado semanal revisado e aprovado pelo professor autorizado.
- Simulado: cada curso/domingo pode ter uma avaliação, 1–30 questões. O professor gera lotes da Luna e revisa manualmente; salva e aprova. Liberação à meia-noite de domingo (horário de Brasília), início até sábado; uma tentativa de 60 minutos por aluno, salvamento de respostas, nota 0–10 e gabarito só após entrega. O cron encerra tentativas expiradas a cada minuto. Professor consulta notas conforme escopo de turma; administrador gerencia liberação dos cursos.
- Testes SQL em tests/study-rollback.sql e tests/weekly-rollback.sql: executados em transações revertidas; nenhum envio, nota ou tentativa de aluno alterado. Teste UI mock disponível para execução com Playwright e Chromium instalados.
- A primeira avaliação real depende da elaboração e aprovação do professor. Nenhuma avaliação revisada foi inventada nem publicada automaticamente.

## Atualização: acesso e eixos temáticos
- O servidor agora exige matrícula vigente ou assinatura ativa compatível para estudantes, mesmo em cursos gratuitos (matrícula na turma gratuita vinculada também é aceita). Mantidas as restrições individuais e o escopo dos professores.
- 39 questões iniciais: 30 autorais, 9 oficiais por referência; 8 eixos temáticos. Filtros por eixo e competência são independentes.
- Testes de banco reexecutados após o reforço de permissões e cota. Verificação real do painel docente publicada; nenhuma chamada paga à Luna foi disparada durante os testes.

## Banco ampliado: 1.000 questões
- 991 autorais e 9 oficiais por referência; novas questões com estímulos textuais, infográficos de dados fictícios, painéis didáticos de charge/tirinha e trechos literários autorais.
- Questões relacionadas a um mesmo texto de apoio avaliam habilidades distintas. Nenhuma questão autoral é apresentada como questão de banca oficial.
- Verificação estrutural automatizada: alternativas distintas, gabarito válido, justificativa por alternativa e enunciados distintos; não substitui a revisão pedagógica individual pelo professor.
- Filtros por formato, assunto e eixo temático, suporte a estímulos e revisão docente paginada do banco. Administrador pode editar autorais ou retirar questões de circulação, preservando tentativas anteriores.

## Questões na própria plataforma, treinos e vitrine comercial
- Catálogo de 1.000 publicadas: 985 autorais e 15 inéditas inspiradas em habilidades de provas reais (Verbena 2026, FUVEST 2027, ENEM 2025); referências anteriores somente por PDF retiradas de novas tentativas. Não há transcrição oficial automática de conteúdo sem autorização.
- Importação oficial sob revisão: enunciado, texto de apoio, imagem PNG/JPG/WebP autorizada (até 200 KB), descrição acessível, quatro ou cinco alternativas, justificativas, banca, ano, links de fonte/gabarito. Só após publicação administrativa aparece no treino. Fonte opcional ao aluno após resposta.
- Treinos com 10, 15 ou 20 questões, validados no servidor. Se o filtro tiver menos itens, o treino terá menos. Cota Luna de 10 inéditas por semana permanece independente.
- Simulado semanal: edição e exclusão de rascunhos, inclusão/remoção da quinta alternativa, cancelamento de liberação futura sem tentativas e nova aprovação. Provas liberadas ou respondidas protegidas.
- Vitrine dos três planos: banco, quantidade de treinos, simulado semanal, cota Luna e plano mensal; preços/condições existentes preservados. Plano gerado mensalmente é distinto do plano com acompanhamento individual do Premium.

## Revisão pedagógica após retorno do usuário (26/12/2026)
O acervo preliminar de 1.000 itens continha questões mecânicas em excesso. 955 itens do lote automatizado não revisado foram retirados de novas tentativas (preservados no histórico administrativo). O banco ativo tem 95 questões: 50 inéditas redigidas individualmente em formato de concurso, ENEM e vestibular, 30 exercícios de fundamentos e 15 autorais inspiradas em provas. O treino geral prioriza as novas e as oficiais autorizadas. Infográficos agora avaliam inferência, finalidade e uso de evidências, não operações aritméticas. Não se anuncia 1.000 questões na vitrine até a revisão do restante. A revisão humana do professor continua necessária.
- Navegação livre pelas questões com mapa de pendências e botões anterior/próxima. Opções 5, 10, 15, 20. Novo endereço questoes-v2.html evita cache antigo. Gabaritos e fontes PDF nunca são enviados ao aluno; textos/gráficos em linha.
- Luna: instruções pedagógicas reforçadas; não gerar exercícios de cálculo ou distratores óbvios. Teste de geração paga não executado.


## Banco restaurado para 1.000 questões (26/12/2026)
- 905 novos itens de Português e Redação, 449 intermediários e 456 avançados, construídos em famílias de textos autorais e tarefas diferentes. Somados às 50 questões redigidas individualmente, 30 de fundamentos e 15 autorais inspiradas em provas: total de 1.000 publicados. O lote anterior retirado não voltou ao catálogo.
- Os 905 incluem 260 questões de reportagem, 128 de infográfico, 40 de charge e 40 de tirinha com painéis didáticos, 107 de trecho literário, 140 contextualizadas, 118 de circulação social e 72 de diálogo. Não são transcrições oficiais de exames.
- Seleção de treino: em cada seleção filtrada, prioriza uma pergunta de cada texto de apoio sempre que há textos distintos suficientes, antes de repetir o mesmo estímulo. Mantém filtros, tamanho 5/10/15/20 e navegação livre.
- Validação automatizada: 905 itens distintos, quatro ou cinco alternativas, resposta válida, justificativa para cada alternativa, sem exercícios de cálculo identificados pelo teste de enunciados, sem URLs de PDF. A revisão pedagógica individual pelo professor continua necessária. Teste SQL autenticado em transação revertida verificou catálogo, treino e feedback sem exposição de gabaritos pelo endpoint de seleção.
- A vitrine comercial informa o total de 1.000; preços, checkout e situação de pré-lançamento inalterados.
- As migrações de conteúdo foram aplicadas no Supabase e preservadas em armazenamento privado do responsável. Não colocar novos dados de questões/gabaritos em repositório público ou na pasta de publicação estática. Para reconstruir outro ambiente, restaurar primeiro os lotes `bv_revised_exam_batch_01` a `13` a partir do backup restrito; depois aplicar `bv_revised_exam_activate` (pré-condição: 95 questões publicadas e 905 staged).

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

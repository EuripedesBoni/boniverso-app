# BoniVerso — protocolo 3.1 de backup e recuperação

Estado: **preparado, não executado em produção**. Não há backup real neste repositório.
Inventário em 03/12/2026: banco 47.216.307 bytes, 7 buckets e 7 objetos (8.073.839 bytes). Esses valores são referência de capacidade, não prova de backup.

## Política inicial proposta
- Cópia diária, retenção de 7 diárias e 4 semanais, duas localizações privadas independentes; revisar espaço/custo antes de automatizar.
- Meta inicial RPO 24h, RTO 24h; metas ainda não validadas. Execute em janela sem escrita (dump de dados e Storage são operações separadas).
- Não usar repositório público, Releases, Pages, logs, e-mail ou artefatos públicos para dados. Não incluir credenciais no código.
- A chave privada age deve ficar fora do ambiente de execução, guardada em dois locais seguros. O executor usa somente a chave pública age.
- Em computador autorizado Linux/macOS ou runner privado com disco temporário protegido, instalar Supabase CLI, Docker, AWS CLI, Python 3.9+, age, tar e Git. Validar versões e origem dos binários; não usar comandos de instalação não auditados.
- No Supabase, usar Connect > Session pooler (porta 5432) com SSL. Definir BV_DB_URL por meio seguro; não enviar a senha por chat. Habilitar S3 se necessário e usar credenciais autorizadas, preferencialmente restritas à leitura quando disponível. O endpoint precisa ser o do projeto BoniVerso; conferir a região no painel.
- Definir AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_DEFAULT_REGION, BV_S3_ENDPOINT, BV_AGE_RECIPIENT (pública) e BV_BACKUP_DIR (diretório privado fora de Git) no ambiente protegido. Não versionar .env.
- Executar `bash backup/backup-seguro.sh`. A cópia final é criptografada com age; o script verifica inventário/bytes dos objetos e registra hashes SHA-256 de arquivos dentro do pacote. Arquivos intermediários ficam em diretório temporário privado e são removidos ao sair; exclusão não equivale a eliminação física segura do disco.
- Não agendar até a primeira execução e recuperação serem aprovadas. O script não configura agendador, não envia arquivos a terceiros e não implementa retenção automática.
- Para iPad: alternativa é runner em repositório **privado e separado**, com segredos do Actions, configuração de quota e chave pública age. Não habilitar workflow no repositório público. O executor deve guardar apenas pacotes criptografados e manter uma cópia externa durável.
- O dump segue o procedimento oficial de roles, schema, data do Supabase. Auth/Storage têm componentes gerenciados; personalizações em schemas gerenciados, configurações Auth/SMTP/Turnstile, funções Edge, serviços externos e credenciais precisam ser inventariados e restaurados separadamente. Não presumir cobertura integral.
- Vídeos e gravações que estejam em outros provedores precisam de cópias próprias; não são cobertos pelo Storage do Supabase.

## Ensaio de recuperação
Em máquina autorizada, descriptografar em diretório temporário privado com a chave privada age, verificar todos os hashes do manifesto e comparar contagens. Restaurar em ambiente isolado com versão compatível, nunca sobre produção. Seguir o guia oficial de restore, preparar extensões e configurações, recuperar arquivos e metadados sem duplicação, validar Auth (incluindo MFA), RLS, vínculos turma/aluno, redações e materiais. Desabilitar disparo de e-mails e integrações de produção no ambiente de teste. Não liberar alunos nesse ambiente. Registrar duração real, falhas e correções. Somente então marcar backup/restore como aprovados no painel de segurança.

Fontes: https://supabase.com/docs/guides/platform/backups ; https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore ; https://supabase.com/docs/guides/storage/management/download-objects .

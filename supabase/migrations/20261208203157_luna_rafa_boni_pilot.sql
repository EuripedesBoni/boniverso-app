create function public.bv_rafa_boni_pilot_status()
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'limit', 20, 'budget_brl', 2,
    'attempts', count(r.id), 'completed', count(r.id) filter (where r.state = 'completed'),
    'failed', count(r.id) filter (where r.state = 'failed'),
    'validated', count(c.teacher_validated_at) filter (where r.state = 'completed'),
    'estimated_brl', round(
      (coalesce(sum(r.input_tokens), 0) * 0.10 + coalesce(sum(r.output_tokens), 0) * 0.50)
      * 6.50 / 1000000, 4
    )
  )
  from public.bv_luna_calibrations c
  left join public.bv_luna_calibration_runs r on r.calibration_id = c.id
  where c.rubric_id = '5f597cfb-6362-4e63-96f9-06cee3d6a9f9';
$$;

create function public.bv_rafa_boni_pilot_reserve(sample_id uuid, actor_id uuid, model_name text)
returns table (run_id uuid, calibration_id uuid, essay_sample text, proposal_theme text,
               dataset_split text, source_hash text)
language plpgsql set search_path = '' as $$
declare
  v_sample public.bv_luna_calibrations%rowtype;
  v_rubric constant uuid := '5f597cfb-6362-4e63-96f9-06cee3d6a9f9';
  v_run uuid;
begin
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('bv_rafa_boni_pilot_round_1'));
  if (select count(*) from public.bv_luna_calibration_runs r
      join public.bv_luna_calibrations c on c.id = r.calibration_id where c.rubric_id = v_rubric) >= 20 then
    return;
  end if;
  -- The held-out set is only used after all calibration attempts have finished.
  select c.* into v_sample from public.bv_luna_calibrations c
  where c.rubric_id = v_rubric and c.source_kind = 'synthetic'
    and (c.id = 'ca52a5d3-693b-42d4-aa7d-532d462cd87b'
         or c.id::text ~ '^b0762026-1208-4000-8000-0000000000(0[2-9]|1[0-9]|20)$')
    and (sample_id is null or sample_id = c.id)
    and not exists (select 1 from public.bv_luna_calibration_runs r where r.calibration_id = c.id)
    and (c.dataset_split = 'calibration' or (c.dataset_split = 'validation' and (
      select count(distinct s.id) from public.bv_luna_calibrations s
      join public.bv_luna_calibration_runs r on r.calibration_id = s.id
      where s.rubric_id = v_rubric and s.dataset_split = 'calibration'
        and r.state in ('completed', 'failed')
    ) = 15))
  order by c.dataset_split, c.sample_title, c.id
  limit 1 for update;
  if not found then return; end if;
  insert into public.bv_luna_calibration_runs (calibration_id, requested_by, model)
    values (v_sample.id, coalesce(actor_id, v_sample.teacher_id), model_name) returning id into v_run;
  return query select v_run, v_sample.id, v_sample.essay_sample, coalesce(v_sample.proposal_theme, ''),
    v_sample.dataset_split, pg_catalog.md5(v_sample.essay_sample || coalesce(v_sample.proposal_theme, ''));
end;
$$;

create function public.bv_rafa_boni_pilot_finish(
  run_id uuid, source_hash text, ai_notes jsonb, feedback text, result_data jsonb,
  input_count integer, output_count integer
)
returns boolean language plpgsql set search_path = '' as $$
declare
  v_id uuid;
begin
  select r.calibration_id into v_id from public.bv_luna_calibration_runs r
    where r.id = run_id and r.state = 'pending' for update;
  if not found then return false; end if;
  update public.bv_luna_calibrations c
    set ai_scores = ai_notes, ai_feedback = feedback, updated_at = now()
    where c.id = v_id and pg_catalog.md5(c.essay_sample || coalesce(c.proposal_theme, '')) = source_hash;
  if not found then return false; end if;
  update public.bv_luna_calibration_runs set state = 'completed', input_tokens = input_count,
    output_tokens = output_count, result = result_data where id = run_id;
  return true;
end;
$$;

revoke all on function public.bv_rafa_boni_pilot_status() from public, anon, authenticated;
revoke all on function public.bv_rafa_boni_pilot_reserve(uuid, uuid, text) from public, anon, authenticated;
revoke all on function public.bv_rafa_boni_pilot_finish(uuid, text, jsonb, text, jsonb, integer, integer) from public, anon, authenticated;
grant execute on function public.bv_rafa_boni_pilot_status() to service_role;
grant execute on function public.bv_rafa_boni_pilot_reserve(uuid, uuid, text) to service_role;
grant execute on function public.bv_rafa_boni_pilot_finish(uuid, text, jsonb, text, jsonb, integer, integer) to service_role;

create or replace function private.bv_luna_approve_rubric(p_rubric_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_r public.bv_luna_rubrics%rowtype;
  v_count integer;
  v_validation integer;
begin
  if auth.uid() is null or coalesce(private.current_staff_role(), '') not in ('admin','teacher') or not private.is_staff() then
    raise exception 'Acesso docente não autorizado';
  end if;
  select * into v_r from public.bv_luna_rubrics where id = p_rubric_id for update;
  if not found then raise exception 'Rubrica não encontrada'; end if;
  if v_r.status = 'approved' then return jsonb_build_object('approved',true,'already_approved',true); end if;
  if v_r.status <> 'draft' then raise exception 'Rubrica não está em rascunho'; end if;
  if p_rubric_id = '5f597cfb-6362-4e63-96f9-06cee3d6a9f9' then
    select count(distinct c.id) filter (where c.dataset_split = 'calibration'),
           count(distinct c.id) filter (where c.dataset_split = 'validation')
      into v_count, v_validation
    from public.bv_luna_calibrations c join public.bv_luna_calibration_runs r on r.calibration_id = c.id
    where c.rubric_id = p_rubric_id and c.teacher_validated_at is not null and r.state = 'completed';
    if v_count <> 15 or v_validation <> 5 then
      raise exception 'Valide as 15 amostras de calibração e as 5 de validação com parecer da Luna.';
    end if;
    v_count := v_count + v_validation;
  else
    select count(distinct md5(essay_sample)) into v_count from public.bv_luna_calibrations
    where rubric_id = p_rubric_id and length(trim(ai_feedback)) >= 80 and length(trim(teacher_notes)) >= 20;
    if v_count < 3 then
      raise exception 'São necessárias três avaliações de textos diferentes, com parecer Luna e observações docentes';
    end if;
  end if;
  update public.bv_luna_rubrics set status = 'approved', approved_at = now(), approved_by = auth.uid()
    where id = p_rubric_id;
  return jsonb_build_object('approved',true,'evaluated_samples',v_count);
end;
$$;

-- Synthetic benchmark references are provisional until reviewed by the teacher.
with samples(n, title, theme, scores, essay) as (values
 (2, 'Bibliotecas — nível inicial', 'O acesso às bibliotecas públicas', '[0.4,0.4,0.4,0.4,0.8]',
  'Naquele dia a biblioteca fechou cedo. Eu e meu irmão ficamos na praça com o cachorro. Depois encontramos uma amiga e compramos sorvete. Foi uma tarde divertida e eu quero voltar lá com ele.'),
 (3, 'Desinformação — nível inicial', 'O enfrentamento da desinformação na internet', '[0.4,0.4,0.4,0.4,0.4]',
  'A internet é bom porque tem muita coisa e as pessoa fala. A notícia tem que ser verdade e tem notícia todo dia. Então é isso que eu penso e cada pessoa vai pensa uma coisa sobre a vida.'),
 (4, 'Água — nível inicial', 'O desperdício de água no cotidiano', '[0.4,0.4,0.4,0.4,0.8]',
  'A água é importante. Muita gente bebe água para fazer exercício. A minha garrafa é muito bonita e eu gosto de colocar gelo. Também é preciso não ficar doente. Eu acho água boa e por isso compro na rua.'),
 (5, 'Transporte — nível básico', 'A acessibilidade no transporte coletivo', '[0.8,0.8,0.8,0.8,1.2]',
  'O ônibus é usado por muita gente. Para pessoas com deficiência às vezes é difícil entrar. Isso acontece porque nem todo ônibus tem rampa. Se melhorar os ônibus, os passageiros poderão ir ao trabalho. Por isso é importante ter transporte para todos.'),
 (6, 'Alimentação — nível básico', 'O desperdício de alimentos nas escolas', '[0.8,0.8,0.8,1.2,1.2]',
  'Nas escolas sobra comida e isso é ruim. Uma parte dos alunos não gosta de tudo o que vem no prato. Outro motivo é que fazem bastante comida quando tem poucos alunos. As escolas podiam pensar mais nisso. Assim ia ajudar a não jogar alimento fora.'),
 (7, 'Esporte — nível básico', 'Barreiras ao esporte para jovens das periferias', '[0.8,0.8,0.8,0.8,1.2]',
  'O esporte é necessário para os jovens e faz bem à saúde. Quem mora longe do centro nem sempre acha uma quadra para jogar. Às vezes é preciso pegar ônibus. Essa situação é difícil. Concluo dizendo que o esporte deve ser apoiado porque é bom para as pessoas.'),
 (8, 'Leitura — em desenvolvimento', 'Como incentivar a leitura entre adolescentes', '[1.6,1.2,1.2,1.2,1.6]',
  'Muitos adolescentes se afastam da leitura quando toda escolha de livro é feita na escola. A possibilidade de escolher textos próximos das próprias experiências pode ser um primeiro passo para reverter esse quadro.\n\nNa minha antiga turma, os quadrinhos circulavam mesmo entre quem não pegava romances. Isso indica que o formato faz diferença. Entretanto, também é importante apresentar histórias de outros lugares. Assim, levar em conta os gostos da turma é útil para que os adolescentes possam ler mais.'),
 (9, 'Calor — em desenvolvimento', 'A desigualdade na exposição ao calor urbano', '[1.2,1.2,1.2,1.2,1.6]',
  'Há bairros da mesma cidade em que o calor parece diferente. Uma razão é o modo como as ruas foram construídas, com sombra em algumas partes e muito asfalto em outras. Quem espera ônibus sob o sol vive essa diferença.\n\nAlém disso, famílias podem pagar por um ventilador, porém nem todas conseguem comprar um. A presença de árvores ajudaria, mas elas nem sempre crescem rápido. Portanto, a desigualdade aparece no calor, e as cidades precisam encontrar formas de se adaptar.'),
 (10, 'Inclusão digital — em desenvolvimento', 'A inclusão digital de pessoas idosas', '[1.6,1.2,1.2,1.2,1.6]',
  'A digitalização facilitou vários serviços, porém tornou mais difícil o acesso de idosos que não usam aplicativos. Essa barreira aparece, por exemplo, quando uma consulta só pode ser marcada pelo celular.\n\nUma pessoa idosa pode aprender a usar essas ferramentas com ajuda de familiares. Todavia, nem todos têm com quem contar, o que reforça a necessidade de oferecer atendimento presencial. Desse modo, os serviços digitais podem conviver com outras formas de atendimento.'),
 (11, 'Mobilidade — nível consistente', 'A dependência do carro nas cidades médias', '[1.6,1.6,1.6,1.6,1.6]',
  'Em cidades médias, a dependência do automóvel decorre menos de uma preferência individual do que da organização dos deslocamentos. Quando moradia e emprego se afastam e as linhas de ônibus mantêm itinerários centrados no comércio, o carro se torna competitivo mesmo para quem preferiria dispensá-lo.\n\nEsse arranjo também explica por que abrir mais vagas de estacionamento pode piorar o problema: reservar o solo central ao automóvel reduz espaço para outras funções e facilita viagens individuais. A ampliação de conexões transversais do transporte coletivo atacaria parte dessa desigualdade. Em síntese, a escolha modal só se torna efetiva se a cidade oferecer alternativas compatíveis com as viagens diárias.'),
 (12, 'Celular — nível consistente', 'A convivência com celulares na escola', '[1.6,1.6,1.6,1.6,2]',
  'Restringir o uso de celulares na escola pode proteger a atenção sem excluir atividades pedagógicas digitais. O problema não é a presença do aparelho em si, mas a falta de distinção entre situações que exigem concentração e momentos em que a ferramenta ajuda a investigar ou produzir conteúdo.\n\nUma pesquisa supervisionada permite verificar fontes; já a chegada constante de mensagens fragmenta a leitura. Essa diferença indica que as regras devem ser previsíveis e explicadas à comunidade. Ao tornar explícitas as exceções, a escola trata a atenção como condição de aprendizagem e dá aos alunos oportunidade de praticar o uso responsável.'),
 (13, 'Trabalho de cuidado — nível consistente', 'A invisibilidade do trabalho de cuidado', '[1.6,1.6,1.6,1.6,1.6]',
  'O cuidado cotidiano sustenta o trabalho remunerado, mas costuma aparecer nas decisões públicas como assunto privado. Essa separação esconde tanto as horas de dedicação de quem cuida quanto as opções profissionais que a pessoa deixa de ter.\n\nQuando uma escola fecha mais cedo e não há rede de apoio, alguém precisa faltar ao emprego ou contratar um serviço. A distribuição desigual dessa obrigação explica por que comparar salários isoladamente não revela toda a dimensão do problema. Reconhecer o cuidado exige, portanto, considerar o tempo e a infraestrutura de que dependem as famílias.'),
 (14, 'Patrimônio — nível avançado', 'A preservação do patrimônio cultural nos bairros', '[2,2,2,2,2]',
  'Preservar o patrimônio dos bairros envolve decidir quais experiências serão reconhecidas como parte da história da cidade. A concentração das políticas de proteção em edifícios monumentais deixa de fora práticas e lugares ordinários que ajudam moradores a construir vínculos.\n\nUma feira, por exemplo, vale também pela troca de saberes entre trabalhadores e fregueses. Deslocá-la para um espaço padronizado pode conservar a atividade comercial e ainda assim dissolver relações que lhe davam sentido. O exemplo aproxima a política patrimonial da ideia de patrimônio imaterial: proteger um bem pressupõe compreender as condições de sua continuidade.\n\nEssa compreensão também ajuda a distinguir preservação de imobilidade. Um bairro pode adaptar seus espaços sem abrir mão da memória de quem os utiliza. O desafio, em suma, é fazer com que a proteção acompanhe as práticas que pretende sustentar.'),
 (15, 'Comunicação — nível avançado', 'A importância da comunicação pública acessível', '[2,2,2,2,2]',
  'Um serviço público pode ser oferecido em igualdade formal e permanecer inacessível na prática. A linguagem dos avisos e dos formulários funciona como porta de entrada: se a pessoa não consegue identificar o que deve fazer, perde a possibilidade de exercer um direito mesmo quando atende aos requisitos.\n\nConsidere a convocação para atualizar um cadastro. A expressão “regularizar inconsistências” não informa os documentos necessários, o prazo nem o local de atendimento. Simplificar a formulação, nesse caso, significa explicitar ações. Ainda assim, uma comunicação clara no portal pode excluir quem não usa a internet ou precisa de outro formato de leitura. Clareza e acessibilidade, portanto, enfrentam obstáculos relacionados, mas distintos.\n\nSe a administração quer ampliar o acesso, deve avaliar a informação pelo que as pessoas conseguem fazer depois de recebê-la. Esse critério aproxima a qualidade da comunicação da finalidade do próprio serviço.'),
 (16, 'Resíduos — validação inicial', 'A coleta seletiva nos centros urbanos', '[0.4,0.4,0.4,0.4,0.8]',
  'Eu passei de carro no centro e vi sacolas no caminho. O carro era azul e eu estava indo na casa do meu primo. Depois nós vimos um filme e fomos comprar pão. A cidade é grande e eu gosto de passear nela.'),
 (17, 'Praças — validação básica', 'O uso das praças como espaços de convivência', '[0.8,0.8,0.8,0.8,1.2]',
  'As praças são boas para as pessoas saírem de casa. Algumas estão escuras e por isso as pessoas não vão. Na minha rua tem uma que fica vazia de noite. Era bom colocar luz nas praças para ter mais passeio. Por isso acho que as praças são importantes.'),
 (18, 'Água e bairro — validação intermediária', 'A desigualdade no abastecimento de água', '[1.6,1.2,1.2,1.2,1.6]',
  'A falta de água em uma cidade nem sempre atinge todos os moradores da mesma forma. Famílias que vivem longe da área central podem passar mais tempo sem abastecimento, o que interfere na rotina de higiene e alimentação.\n\nUma família com caixa dágua grande consegue passar pelo problema com menos dificuldade. Outra precisa comprar água em galões. Isso mostra que a renda também tem influência. Portanto, ao discutir o abastecimento, é importante olhar quais bairros enfrentam mais interrupções.'),
 (19, 'Notícias — validação consistente', 'O papel da educação midiática contra boatos', '[1.6,1.6,1.6,1.6,1.6]',
  'Combater boatos requer ensinar como uma informação pode ser verificada antes de circular. O hábito de checar a origem, a data e o contexto de uma publicação permite identificar peças que parecem confiáveis apenas porque imitam a aparência de uma notícia.\n\nPor exemplo, uma foto verdadeira de uma enchente pode receber legenda falsa e ser compartilhada como registro de outro lugar. Nesse caso, procurar o arquivo original ajuda a corrigir a interpretação sem concluir que a fotografia em si é falsa. Ao praticar essas verificações na escola, os estudantes podem justificar por que confiam em uma publicação e transferir o procedimento a outros exemplos.'),
 (20, 'Rios urbanos — validação avançada', 'A recuperação dos rios urbanos e a prevenção de enchentes', '[2,2,2,2,2]',
  'A recuperação dos rios urbanos pode reduzir enchentes quando a cidade considera o caminho percorrido pela chuva além das margens do curso dágua. Retirar lixo do leito é útil, mas o efeito permanece limitado se as ruas do entorno conduzem rapidamente toda a água para um canal estreito.\n\nEm trechos impermeabilizados, a chuva chega ao rio quase ao mesmo tempo. Parques alagáveis e áreas permeáveis podem retardar essa chegada, reduzindo o pico de vazão. As medidas, porém, precisam de manutenção e devem considerar as famílias que vivem onde a inundação já provoca prejuízos recorrentes. Transferir depressa o excesso de água para outro bairro desloca o risco em vez de reduzi-lo.\n\nAssim, recuperar um rio significa reorganizar o espaço em torno dele para conviver com a variação da água. A prevenção depende tanto das obras quanto da distribuição de seus benefícios pela cidade.')
)
insert into public.bv_luna_calibrations
  (id, rubric_id, teacher_id, sample_title, proposal_theme, essay_sample,
   teacher_scores, teacher_notes, source_kind, dataset_split)
select ('b0762026-1208-4000-8000-' || lpad(s.n::text, 12, '0'))::uuid,
       r.id, r.created_by, 'Amostra ' || lpad(s.n::text, 2, '0') || ' — ' || s.title,
       s.theme, s.essay, s.scores::jsonb, 'Referência sintética provisória. Conferir as cinco notas e registrar o parecer docente antes de validar.',
       'synthetic', case when s.n <= 15 then 'calibration' else 'validation' end
from samples s cross join public.bv_luna_rubrics r
where r.id = '5f597cfb-6362-4e63-96f9-06cee3d6a9f9'
on conflict (id) do nothing;

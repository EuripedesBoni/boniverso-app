do $guard$
begin
 if exists(select from public.plans where is_active) or exists(select from private.bv_mp_checkout_intents where environment='production') or exists(select from private.bv_signed_v1) or exists(select from private.bv_mp_plan_mapping where checkout_enabled and environment='production') then raise exception 'prelaunch only';end if;
 update private.bv_terms_v1 set active=false where active and version='BV-2026-12-20.3';
 if not found then raise exception 'check terms';end if;
end $guard$;
insert into private.bv_terms_v1(version,body,fingerprint,active) values ('BV-2026-12-21.1',$doc$BoniVerso • Condições de contratação • BV-2026-12-21.1

Alpha Assessoria Educacional • CNPJ 27.532.492/0001-12
Rua C-148, nº 1076, quadra 321, lote 21, Jardim América, Goiânia/GO, CEP 74.250-010
Atendimento, cancelamento e solicitações de privacidade • institutoalpha.go@gmail.com

1. Contrato de assinatura educacional

1.1 Quem contrata

A prestadora e controladora dos dados é a Alpha Assessoria Educacional, identificada no quadro da contratação. O contratante é a pessoa adulta verificada que assina em conta própria para si ou em benefício do estudante menor identificado no quadro. O adulto assume os pagamentos. O estudante menor não assume dívida nem autoriza débitos.

O quadro individual identifica empresa, CNPJ, endereço, contatos, contratante, estudante, plano, prazo, preço total, número e valor das parcelas, forma de pagamento, versão e data. Ele integra este contrato junto com a oferta exibida na contratação e as três políticas abaixo. Se houver divergência, preserva-se a condição mais favorável ao consumidor.

1.2 O que o BoniVerso entrega

Os planos oferecem ensino on-line de redação, propostas, materiais digitais, acompanhamento de desempenho e correções com revisão pedagógica. O calendário, as regras de envio e os prazos de correção devem ser apresentados antes do pagamento. Os encontros coletivos duram 45 minutos e acontecem aos sábados.

ENEM 2027 • R$ 49,90 por mês. Quatro aulas coletivas mensais, cinco competências do ENEM, videoaulas e gravações, coletâneas e repertórios.

Redação Geral • R$ 59,90 por mês. Duas aulas coletivas mensais em sábados quinzenais, exercícios de argumentação, gêneros textuais e preparação para vestibulares, concursos e atividades acadêmicas.

Premium Top • R$ 89,90 por mês. Inclui os dois planos, seis aulas coletivas mensais ao todo, cursos comerciais incluídos no catálogo Premium, correção prioritária, acompanhamento e plano de estudos individualizados e uma aula individual on-line por mês, mediante agendamento. Os horários, a duração e as condições de remarcação da aula individual devem constar da oferta antes da assinatura. Turmas privadas institucionais ficam fora do plano.

1.3 Quando começa e quanto custa

A assinatura eletrônica registra o pedido. O acesso pago começa após o Mercado Pago confirmar a aprovação e a efetiva disponibilização do valor. A espera pela liberação do saldo não consome o período contratado. A data de vencimento é exibida no Financeiro, em horário de Brasília. Antes de cobrar, a prestadora deve informar o prazo previsto para liberar o acesso. Em caso de atraso, o cliente pode solicitar atendimento, cumprimento da oferta ou cancelamento com restituição, conforme a lei.

Pix mensal • Um pagamento compra um mês. A renovação é manual e depende de novo pagamento. Não há débito automático nem dívida por deixar de renovar. Um código pendente ou vencido não comprova pagamento.

Cartão mensal sem desconto • Após autorização separada, o Mercado Pago processa cobranças mensais até o cancelamento. Confira a periodicidade e o valor antes de confirmar. A data de cobrança pode diferir do vencimento do acesso. A troca de cartão exige nova autorização. O uso de cartão de débito depende da disponibilidade para recorrência.

No mensal, sem fidelidade ou multa de saída. A alteração de preço ou de condições essenciais exige informação prévia e novo aceite antes da cobrança alterada. Sem nova mensalidade confirmada ao vencer o período, o acesso pago fica suspenso. A regularização reativa o período correspondente. A matrícula independente concedida pela equipe não é cancelada por esse motivo.

1.4 Anual • Fidelização de 12 meses no Pix ou no crédito

Em troca do desconto, o contratante assume compromisso de 12 meses em compra única, com aceite separado da fidelização e da multa prevista na cláusula 2.3. O prazo começa na liberação do acesso e termina sem renovação automática. Sobre o total de doze mensalidades do plano, o Pix anual à vista tem 10% de desconto. No cartão de crédito, o desconto é de 5%, com cada parcela arredondada para baixo até o centavo em favor do contratante. O Pix mensal e o cartão recorrente mantêm o preço mensal integral.

ENEM 2027 • Pix anual à vista de R$ 538,92 ou crédito em 12 × R$ 47,40 sem juros, total de R$ 568,80.

Redação Geral • Pix anual à vista de R$ 646,92 ou crédito em 12 × R$ 56,90 sem juros, total de R$ 682,80.

Premium Top • Pix anual à vista de R$ 970,92 ou crédito em 12 × R$ 85,40 sem juros, total de R$ 1.024,80.

No Pix anual, pague o total em uma única transação e aguarde a confirmação e a liberação do saldo. No crédito, a compra depende de cartão de crédito elegível, limite para o total e aprovação em exatamente 12 parcelas sem juros. A Alpha assume os custos do parcelamento. Se a condição não estiver disponível, a compra não será concluída nem convertida em cobrança mensal. O emissor pode reservar o limite durante a autorização. Atrasos no pagamento da fatura podem gerar encargos do emissor.

1.5 Aulas, correções e responsabilidade

A prestadora responde pela oferta, pelo suporte e pela qualidade do serviço. Se uma aula contratada não for prestada, oferecerá reposição ou solução adequada, preservando as opções legais de reexecução, abatimento ou restituição. Não há garantia de nota, classificação ou aprovação em prova.

A ferramenta de inteligência artificial pode sugerir uma pré-correção. O professor revisa a avaliação antes da liberação da nota final. O estudante pode pedir revisão humana e apontar erros. Uma indicação automatizada não basta, sozinha, para aplicar sanção.

O estudante usa conta individual, protege a senha e respeita colegas e professores. Não pode redistribuir materiais protegidos, compartilhar acessos, assediar ou divulgar dados de terceiros. Medidas de proteção devem ser proporcionais, informadas e sujeitas a revisão. Falhas de segurança podem exigir suspensão preventiva.

1.6 Autoria, imagem e voz

O estudante mantém os direitos sobre sua redação. Autoriza o uso limitado à prestação do serviço, à correção, ao acompanhamento e à defesa de direitos. Publicação de exemplos identificáveis, publicidade e treinamento de modelos são finalidades distintas, sem autorização por este contrato. O acesso aos materiais didáticos é pessoal e limitado ao curso contratado.

Antes de gravar uma aula, a equipe deve informar finalidade, público e tempo de disponibilização. A gravação deve priorizar o professor e o material. Para exposição opcional de imagem ou voz, deve haver escolha específica, alternativa sem exposição e autorização adequada para menores.

1.7 Assinatura, cópia e solução de problemas

Após conferir e corrigir os dados, o contratante indica seu nome em conta autenticada e confirma expressamente a assinatura eletrônica simples. As partes admitem esse meio de comprovação, sem impedir contestação de fraude ou erro. O registro reúne versão, conteúdo, identidade da conta, horário, modalidade, estudante, valor e identificador do pedido. A cópia deve ficar disponível para salvar e imprimir.

O cancelamento e o arrependimento seguem a política abaixo. Aplica-se a legislação brasileira. O consumidor pode recorrer ao atendimento, ao Procon, à ANPD em matéria de dados ou ao Judiciário, inclusive no foro de seu domicílio quando aplicável.

2. Política de cancelamento e reembolso

2.1 Arrependimento em compras on-line

Em até sete dias corridos, contados da assinatura ou do recebimento do serviço, asseguramos a contagem a partir do evento posterior quando as datas forem diferentes. O contratante pode desistir sem justificar, sem multa e sem desconto por aulas assistidas, materiais abertos ou redações enviadas. O simples acesso não elimina esse direito.

Use a opção de arrependimento no Financeiro ou o atendimento da prestadora. Basta identificar o pedido. Vale a data da solicitação. A prestadora confirma imediatamente o recebimento, cancela as cobranças futuras e os contratos acessórios pertinentes e providencia de imediato a devolução integral, monetariamente atualizada, pelo meio adequado. A comunicação ao intermediador será imediata. O lançamento na fatura pode seguir o ciclo do emissor.

2.2 Plano mensal • Cancelar a renovação

No Financeiro, escolha a assinatura, selecione Cancelar renovação e confirme. Se não conseguir acessar, contate a prestadora. O pedido deve ser registrado sem criar obstáculos. A renovação do cartão será interrompida e o acesso continuará até o fim do período já pago. No Pix, basta não fazer novo pagamento. Apagar o aplicativo não cancela a assinatura.

Depois do prazo de arrependimento, o cancelamento por conveniência normalmente encerra apenas as cobranças futuras. Permanecem os direitos relativos a serviço inadequado, descumprimento da oferta, cobrança indevida, duplicidade, fraude e outras hipóteses legais. Se já pagou e a tela continuar pendente, não pague outra vez.

2.3 Plano anual • Cancelamento antecipado e multa

Peça o cancelamento no Financeiro ou pelo e-mail da Alpha. O acesso anual termina na data do pedido. Antes da liberação ou no prazo da cláusula 2.1, a devolução é integral. Não há multa por descumprimento da Alpha, falha na prestação ou outra hipótese legal de isenção. Preservam-se os direitos de restituição integral quando cabíveis.

Após o prazo de arrependimento, se a saída antecipada for por conveniência do contratante, a multa é de 10% apenas sobre o saldo dos dias restantes. A Alpha devolve os outros 90% desse saldo. Mantém-se o desconto dos dias utilizados. Não se acumulam outras multas ou taxas. A Alpha deve justificar a cobrança e reduzi-la ou dispensá-la se desproporcional.

O saldo é o preço anual com desconto multiplicado pelos dias restantes e dividido pelos dias totais do período. Contam-se dias de calendário em Brasília, incluindo o dia do pedido e excluindo o vencimento. Arredondam-se saldo e multa para centavos. Para 180 dias restantes de 365 no ENEM pago no crédito, o saldo é R$ 280,50, a multa é R$ 28,05 e a devolução é R$ 252,45.

A Alpha confirma o protocolo, verifica a causa, informa o cálculo e solicita o estorno. No Pix, a devolução será solicitada na transação de origem. No crédito, o emissor pode creditar a devolução em separado e manter as parcelas na fatura. Deixar de frequentar as aulas, por si só, não cancela o contrato enquanto os serviços continuarem disponíveis.

2.4 Protocolo e atendimento

Guarde o protocolo. A equipe dará resposta em até cinco dias, sem adiar medidas imediatas exigidas por lei. Não envie senha, código de segurança do cartão ou dados bancários por mensagem. Se for necessário identificar o responsável, a equipe solicitará apenas o necessário em canal seguro. O cancelamento não exige excluir a conta nem autoriza apagar automaticamente o histórico escolar.

3. Política de privacidade e proteção de dados

3.1 Quais dados e para quê

Cadastro e execução do serviço • Nome, e-mail, vínculo com o responsável, faixa etária, matrícula, turma e preferências necessárias à conta. Usamos esses dados para autenticar, prestar suporte e entregar o curso. Escola, série e cidade só devem ser solicitadas quando pertinentes.

Aprendizagem • Textos e PDFs, notas, devolutivas, presença, progresso, mensagens e participação nas aulas são usados para ensinar e acompanhar o estudante. Evite dados sensíveis ou identificação de terceiros nas redações. Se o tratamento de dados sensíveis for indispensável, a prestadora deverá identificar uma hipótese específica do art. 11 da LGPD antes de realizá-lo.

Financeiro • Plano, valores, datas, situação, identificadores do provedor, assinatura e recibos são usados para contratar, cobrar, controlar acesso e cumprir obrigações. Os campos seguros do Mercado Pago processam dados do cartão. O BoniVerso não deve guardar número completo ou código de segurança.

Segurança • Sessões, registros de acesso, dados técnicos e eventos de autenticação ajudam a prevenir fraude e investigar incidentes. Não utilizamos a assinatura como autorização geral para propaganda ou venda de dados.

3.2 Bases legais e escolhas

Usamos execução contratual e procedimentos solicitados pelo titular quando aplicáveis, obrigação legal ou regulatória, exercício regular de direitos e, para interesses legítimos como prevenção de fraudes com dados comuns, avaliação documentada de necessidade, equilíbrio e salvaguardas. Para crianças e adolescentes, prevalece o melhor interesse em cada operação.

Ciência desta política não é consentimento geral. Quando necessário, o consentimento será específico, destacado, livre e revogável. Marketing, divulgação de depoimentos e uso promocional de imagem são opcionais e separados. Recusar não reduz o serviço contratado.

3.3 Com quem os dados podem ser compartilhados

A administração acessa o necessário ao suporte, à segurança e às cobranças. Professores autorizados acessam dados pedagógicos das respectivas turmas. O estudante não deve visualizar dados financeiros de colegas. O responsável validado acompanha a contratação sob sua responsabilidade.

Conforme o recurso utilizado, podem participar Supabase, para autenticação e armazenamento, GitHub Pages e Cloudflare, para hospedagem e segurança, Brevo, para e-mails, Mercado Pago, para transações, e prestadores de vídeo e de inteligência artificial, para aulas e pré-correção. O intermediador de pagamentos também pode tratar dados sob suas próprias obrigações. Compartilhamos o mínimo necessário, inclusive quando atendemos ordem legal.

Serviços de infraestrutura e processamento podem envolver outros países. Antes da transferência, a prestadora deve identificar destinos, operadores e mecanismo válido previsto na LGPD e na regulamentação da ANPD. Informações sobre os destinatários e garantias podem ser solicitadas no canal de privacidade.

3.4 Guarda e proteção

Os dados ficam disponíveis durante o tempo necessário à finalidade e ao atendimento de obrigações. Ao término, a prestadora elimina ou anonimiza o excedente. Registros contratuais, fiscais, de segurança e de defesa de direitos podem permanecer pelos prazos legais aplicáveis, com acesso restrito. Cópias de segurança seguem seu ciclo de substituição. Dados de aferição de idade não podem ser reaproveitados para publicidade.

Controles incluem autenticação, restrição por perfil, verificação adicional administrativa e registros de segurança. Em caso de incidente com risco ou dano relevante, a prestadora comunicará a ANPD e os titulares nos prazos aplicáveis e adotará medidas de contenção.

3.5 Seus direitos

Em Privacidade e dados pessoais, solicite confirmação, acesso, correção, informação sobre compartilhamentos, portabilidade conforme regulamentação, anonimização, bloqueio ou eliminação quando cabíveis, oposição e revisão de decisões automatizadas. É possível revogar consentimentos e solicitar informações sobre as consequências da recusa. Para confirmação e acesso, a resposta simplificada é imediata ou a declaração completa é fornecida em até 15 dias, nos termos da LGPD.

O exercício é gratuito. A equipe verificará a identidade de forma proporcional. Se não conseguir entrar, use o contato de privacidade indicado no quadro. O responsável poderá atuar em favor do menor respeitando a autonomia progressiva e a segurança. Persistindo a questão, é possível peticionar à ANPD e procurar órgãos de defesa do consumidor.

4. Política de proteção de crianças e adolescentes

4.1 Para quem está estudando

Você pode estudar sem mostrar sua casa ou contar onde mora. Não compartilhe senha, telefone, documento, escola, imagens íntimas ou informações particulares de outra pessoa. Se alguém pedir algo que deixe você desconfortável, não responda. Saia da conversa e peça ajuda a uma pessoa adulta de confiança e à equipe. Você pode pedir que uma pessoa explique uma correção ou reveja uma decisão.

4.2 Quem pode contratar

Como regra do BoniVerso, a contratação paga de estudante menor de 18 anos é feita por adulto legalmente habilitado em conta própria e verificada. O adulto contrata em nome próprio, assume os pagamentos e identifica o estudante beneficiário. O menor não deve inserir cartão, autorizar cobrança nem usar a senha do adulto.

Em atos próprios do menor, o responsável representa a criança ou adolescente com menos de 16 anos e assiste o adolescente de 16 ou 17 anos, ressalvadas as hipóteses legais. Casos de emancipação, tutela, guarda ou conflito entre responsáveis exigem análise individual. A equipe ouvirá o estudante de forma compatível com sua compreensão.

A equipe deve verificar idade e vínculo por procedimento proporcional ao risco, com possibilidade de contestação. Uma caixa marcada ou uma data declarada, isoladamente, não comprovam a responsabilidade legal. Não encaminhe documentos pelo chat. O registro de validação deve conter o mínimo necessário e ser revisto em caso de alteração.

4.3 Dados, supervisão e participação

Para crianças, quando a base for consentimento, ele deve ser específico, destacado e verificável, fornecido por pelo menos um dos pais ou responsável legal. Outras bases legais somente cabem se adequadas e compatíveis com o melhor interesse. O serviço não condiciona a participação a dados desnecessários.

A privacidade deve ser protetiva por padrão. O responsável pode pedir orientação sobre supervisão, revisão dos dados, limites de interação e proteção da conta. A equipe deve informar o estudante em linguagem simples, respeitando sua privacidade, autonomia progressiva e segurança. Não se admite publicidade comportamental dirigida a menores, exposição pública de notas ou circulação não autorizada de textos, áudio e imagens.

4.4 Convivência e denúncia

São proibidos intimidação, discriminação, assédio, exploração, aliciamento, pedidos de segredo ou contato sexual e divulgação de conteúdo abusivo. Use os canais institucionais. O professor não deve solicitar dados pessoais ou imagens por canais particulares.

Comunique a situação ao atendimento ou ao canal de privacidade, indicando onde e quando ocorreu, sem reproduzir imagens abusivas. A equipe deve acolher, limitar a exposição, preservar apenas as evidências necessárias e encaminhar às autoridades quando cabível. Em risco imediato no Brasil, ligue 190. Violações de direitos podem ser denunciadas pelo Disque 100. A denúncia não exige autorização da pessoa denunciada.$doc$,'7a12735362fc2a480a0c65dd58ff2339fa0af2654aa26a2acc1427e3d0df4127',true);
CREATE OR REPLACE FUNCTION public.bv_fin_due()
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare result jsonb;
begin
 update public.subscriptions s set status='expired' from private.bv_mp_checkout_intents i where i.id=s.id and i.environment='production' and s.status='active' and s.valid_until<=now();
 update private.bv_mp_checkout_intents i set state='expired',updated_at=now() from public.subscriptions s where i.id=s.id and i.environment='production' and i.consent_version in ('pix-v1','annual12-v1','pix-year-v1') and i.state='paid' and s.status='expired';
 with due as (select payment from private.bv_fin_payments where next_check<=now() and (state='pending' or released_at>now()-(case when invoice like 'annual_%' or exists(select from private.bv_mp_checkout_intents yr where yr.id=bv_fin_payments.checkout and yr.consent_version='pix-year-v1') then interval '370 days' else interval '40 days' end)) order by next_check limit 4 for update skip locked),
 picked as (update private.bv_fin_payments set next_check=now()+interval '5 minutes' where payment in (select payment from due) returning *)
 select coalesce(jsonb_agg(jsonb_build_object('environment','production','scheduled',true,'topic',case when (invoice like 'pix_%' or invoice like 'annual_%') then 'payment' else 'subscription_authorized_payment' end,'resource_id',case when (invoice like 'pix_%' or invoice like 'annual_%') then payment else invoice end)),'[]') into result from picked;
 -- Recover a single payment even if the response to the original order was lost. No charge is created here.
 with waiting as (select id from private.bv_mp_checkout_intents where environment='production' and state='pending' and consent_version in ('pix-v1','annual12-v1','pix-year-v1') and provider_subscription_id is null and created_at<now()-interval '30 seconds' and created_at>now()-interval '24 hours' order by updated_at limit 1 for update skip locked),
 rotated as (update private.bv_mp_checkout_intents set updated_at=now() where id in(select id from waiting) returning id,user_id,agreed_price_cents,consent_version)
 select result || coalesce(jsonb_agg(jsonb_build_object('environment','production','scheduled',true,'topic',case when i.consent_version='annual12-v1' then 'annual_lookup' else 'pix_lookup' end,
 'resource_id',i.id,'owner',i.user_id,'price',i.agreed_price_cents)),'[]'::jsonb) into result from rotated i;
 return result;
end $function$
;
CREATE OR REPLACE FUNCTION public.bv_fin_pix_bind(p_id uuid, p_user uuid, p_payment text)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
 if p_payment !~ '^[0-9]{1,32}$' then return false; end if;
 update private.bv_mp_checkout_intents set provider_subscription_id='pix_'||p_payment,state='authorized',updated_at=now()
 where id=p_id and user_id=p_user and environment='production' and state='pending' and consent_version in ('pix-v1','pix-year-v1');
 if not found then return false;end if;
 insert into private.bv_fin_payments(payment,checkout,invoice,state,updated,next_check) values(p_payment,p_id,'pix_'||p_payment,'pending','-infinity',now());
 return true;
end $function$
;
CREATE OR REPLACE FUNCTION public.bv_legal_reserve_v1(p_actor uuid, p_plan text, p_price integer, p_consent text, p_signature jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare l private.bv_signer_links_v1%rowtype; t private.bv_terms_v1%rowtype; cid uuid; signer_name text:=btrim(p_signature->>'name'); details jsonb; mail text; pupil text;
begin
 if p_actor is null or p_consent is null or p_consent not in ('pix-v1','monthly-v1','annual12-v1','pix-year-v1') or signer_name is null or length(signer_name) not between 5 and 150
 or signer_name !~ '[[:alpha:]].+ [[:alpha:]]' or signer_name ~ '[[:cntrl:]<>]' or (p_signature->'accept') is distinct from 'true'::jsonb
 or (p_signature->'notice') is distinct from 'true'::jsonb or (p_signature->>'plan') is distinct from p_plan
 or (p_signature->>'method') is distinct from p_consent or (p_signature->>'price') is distinct from p_price::text then raise exception 'signature_required'; end if;
 if p_consent='pix-year-v1' and (p_signature->'fidelity12' is distinct from 'true'::jsonb or p_signature->'feePercent' is distinct from '10'::jsonb or p_signature->>'installments' is distinct from '1' or p_signature->>'unit' is distinct from p_price::text or p_signature->>'version' is distinct from 'BV-2026-12-21.1') then raise exception 'annual_terms_required';end if;
 if p_consent='annual12-v1' and (p_signature->'fidelity12' is distinct from 'true'::jsonb or p_signature->'feePercent' is distinct from '10'::jsonb or p_signature->>'installments' is distinct from '12' or p_signature->>'unit' is distinct from (p_price/12)::text or p_signature->'interestFree' is distinct from 'true'::jsonb or p_signature->>'version' is distinct from 'BV-2026-12-21.1') then raise exception 'annual_terms_required';end if;
 select * into strict t from private.bv_terms_v1 where version=p_signature->>'version' and fingerprint=p_signature->>'hash' and active for share;
 select * into strict l from private.bv_signer_links_v1 where signer=p_actor and id=(p_signature->>'link')::uuid and revoked is null and valid_until>=current_date for share;
 if l.kind<>'adult' and (p_signature->'responsible') is distinct from 'true'::jsonb then raise exception 'responsible_required';end if;
 select email into strict mail from auth.users where id=p_actor and email_confirmed_at is not null and deleted_at is null;
 select coalesce(nullif(p.full_name,''),p.display_name) into strict pupil from public.profiles p join auth.users u on p.id=u.id
 where p.id=l.student and u.deleted_at is null and u.email_confirmed_at is not null and not exists(select from private.bv_student_account_control_v1 c where c.user_id=p.id and c.status in ('blocked','deleted'));
 if trim(coalesce(pupil,''))='' then raise exception 'student_name';end if;
 cid:=public.bv_mp_reserve_checkout_v2(l.student,p_plan,'production',p_price,p_consent);
 if cid is null then return null; end if;
 details:=jsonb_build_object('order',cid,'signer',p_actor,'email',mail,'name',signer_name,'student',l.student,'beneficiary',pupil,'role',l.kind,
 'link',l.id,'plan',p_plan,'amount',p_price,'method',p_consent,'version',t.version,'terms_hash',t.fingerprint,'time',now(),
 'accepted',true,'privacy_read',true,'guardian',l.kind<>'adult','recurring',p_consent='monthly-v1','months',case when p_consent in ('annual12-v1','pix-year-v1') then 12 else 1 end,'installments',case when p_consent='annual12-v1' then 12 else 1 end,'installment_cents',case when p_consent='annual12-v1' then p_price/12 else p_price end,'interest_cents',0,'fidelity12',p_consent in ('annual12-v1','pix-year-v1'),'feePercent',case when p_consent in ('annual12-v1','pix-year-v1') then 10 else 0 end);
 insert into private.bv_signed_v1(checkout,signer,link,version,evidence,fingerprint) values(cid,p_actor,l.id,t.version,details,encode(sha256(convert_to(details::text,'UTF8')),'hex'));
 return jsonb_build_object('id',cid,'student',l.student);
end $function$
;
CREATE OR REPLACE FUNCTION public.bv_mp_reserve_checkout_v2(p_user uuid, p_plan text, p_environment text, p_price integer, p_consent_version text)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE v_id uuid;
BEGIN
 IF p_consent_version is null or (p_consent_version<>'monthly-v1' and not (p_consent_version in ('pix-v1','annual12-v1','pix-year-v1') and p_environment='production')) THEN RAISE EXCEPTION 'consent_required'; END IF;
 -- Confirmed email is validated by the authenticated Edge Function via Auth API.
 IF NOT EXISTS(SELECT 1 FROM private.bv_mp_plan_mapping m JOIN public.plans p ON p.id=m.plan_id WHERE m.environment=p_environment AND m.plan_id=p_plan AND m.checkout_enabled AND (p_environment='test' OR p.is_active) AND p.monthly_price_cents=m.price_cents AND (case when p_consent_version='annual12-v1' then (m.price_cents*95/100)*12 when p_consent_version='pix-year-v1' then m.price_cents*108/10 else m.price_cents end)=p_price) THEN RAISE EXCEPTION 'checkout_disabled'; END IF;
 perform pg_advisory_xact_lock(hashtextextended(p_user::text,7));
 if p_environment='production' and exists(select 1 from public.subscriptions where user_id=p_user and status='active' and valid_until>now()) then return null;end if;
 INSERT INTO private.bv_mp_checkout_intents(user_id,plan_id,environment,agreed_price_cents,consent_at,consent_version) VALUES(p_user,p_plan,p_environment,p_price,now(),p_consent_version) ON CONFLICT DO NOTHING RETURNING id INTO v_id;
 RETURN v_id;
END $function$
;
CREATE OR REPLACE FUNCTION public.bv_fin_record(p_checkout uuid, p_sub text, p_plan text, p_amount integer, p_invoice text, p_payment text, p_state text, p_updated timestamp with time zone, p_approved timestamp with time zone, p_release timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare i private.bv_mp_checkout_intents%rowtype;
begin
 select a.* into i from private.bv_mp_checkout_intents a join private.bv_mp_plan_mapping m on m.environment=a.environment and m.plan_id=a.plan_id
 where a.environment='production' and a.id=p_checkout and a.provider_subscription_id=p_sub and a.agreed_price_cents=p_amount and (case when a.consent_version='annual12-v1' then (m.price_cents*95/100)*12 when a.consent_version='pix-year-v1' then m.price_cents*108/10 else m.price_cents end)=p_amount and m.provider_plan_id=p_plan for update of a;
 if not found or p_payment !~ '^[0-9]{1,32}$' or p_updated>now()+interval '5 minutes' then return false;end if;
 if p_state='approved' and (p_release is null or p_release>now() or p_release<p_approved or not isfinite(p_release)) then return false;end if;
 insert into private.bv_fin_payments as f(payment,checkout,invoice,state,updated,released_at,approved_at,next_check)
 values(p_payment,p_checkout,p_invoice,p_state,p_updated,p_release,p_approved,case when p_state='pending' then now()+interval '5 minutes' when p_state='approved' then now()+interval '1 day' end)
 on conflict(payment) do update set state=excluded.state,approved_at=excluded.approved_at,updated=excluded.updated,released_at=coalesce(f.released_at,excluded.released_at),next_check=excluded.next_check
 where f.checkout=p_checkout and f.invoice=p_invoice and f.state not in ('refunded','charged_back') and (f.updated<p_updated or
 (f.updated=p_updated and (f.state in ('pending',p_state) or p_state in ('refunded','charged_back','in_mediation'))));
 if not found then return false;end if;
 if p_state='pending' then return true;end if;
 if not public.bv_mp_apply_cycle_v3('production',p_checkout,p_sub,p_plan,p_amount,p_invoice,p_payment,p_state,p_updated,p_approved) then raise exception 'invalid cycle';end if;
 if i.consent_version in ('pix-v1','annual12-v1','pix-year-v1') and p_state in ('cancelled','rejected','refunded','charged_back') then
 update private.bv_mp_checkout_intents set state='cancelled',updated_at=now() where id=i.id;end if;
 return true;
end $function$
;
CREATE OR REPLACE FUNCTION public.bv_withdraw_v1(p_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare ticket uuid; annual boolean;
begin
 if private.bv_account_access_allowed_v1() is not true or not exists(select from private.bv_signed_v1 where checkout=p_id and signer=auth.uid()) then raise exception 'not_allowed';end if;
 select consent_version in ('annual12-v1','pix-year-v1') into strict annual from private.bv_mp_checkout_intents where id=p_id for update;
 insert into private.bv_withdrawals_v1(checkout,actor) values(p_id,auth.uid()) on conflict(checkout) do nothing;
 select protocol into ticket from private.bv_withdrawals_v1 where checkout=p_id;
 if annual then
  update public.subscriptions set status='expired',valid_until=least(now(),valid_until) where id=p_id and status='active';
  update private.bv_mp_checkout_intents set state='cancelled',updated_at=now() where id=p_id and state in ('paid','authorized');
 end if;
 return ticket;
end $function$
;
CREATE OR REPLACE FUNCTION public.bv_fin_dashboard()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); admin_ok boolean:=coalesce(private.current_staff_role()='admin',false);
begin
 if me is null or private.bv_account_access_allowed_v1() is not true then raise exception 'no access'; end if;
 return jsonb_build_object('admin',admin_ok,'legal_ready',exists(select 1 from private.bv_terms_v1 where active and version='BV-2026-12-21.1'),'sales_ready',exists(select 1 from private.bv_mp_plan_mapping m join public.plans p on p.id=m.plan_id where p.is_active and m.environment='production' and m.checkout_enabled),'students',(
 select coalesce(jsonb_agg(to_jsonb(q) order by q.name),'[]') from (
 select p.id,coalesce(nullif(p.full_name,''),p.display_name,'Estudante') as name,p.id=me as own,
 (select jsonb_agg(jsonb_build_object('title',c.title,'source',e.source,'until',e.valid_until)) from public.enrollments e join public.courses c on e.course_id=c.id where e.user_id=p.id and c.deleted_at is null) courses,
 (select jsonb_agg(jsonb_build_object('id',i.id,'signed',a.checkout is not null,'manage',coalesce(a.signer,i.user_id)=me,'student',a.evidence->>'beneficiary','review',(select jsonb_build_object('fee',r.fee,'refund',r.refund,'time',r.reviewed,'reason',r.reason) from private.bv_review_annual_v3 r where r.checkout=i.id),'withdrawal',w.protocol,'requested',w.requested,'quote',case when i.consent_version in ('annual12-v1','pix-year-v1') then
 (select private.bv_quote_annual_v3(i.agreed_price_cents,f.released_at,coalesce(w.requested,now()),a.version='BV-2026-12-21.1' and a.evidence->'fidelity12'='true'::jsonb)
 from private.bv_fin_payments f where f.checkout=i.id and f.released_at is not null and f.state='approved' limit 1) end,'plan',i.plan_id,'price',i.agreed_price_cents,'state',i.state,'method',i.consent_version,'until',s.valid_until,'active',coalesce(s.status='active' and s.valid_until>now(),false),'created',i.created_at,
 'payments',(select jsonb_agg(jsonb_build_object('receipt',f.receipt,'state',f.state,'paid',coalesce(c.approved_at,f.approved_at),'until',c.paid_until,'mail',f.mail_state,'released',f.released_at) order by f.updated desc) from private.bv_fin_payments f left join private.bv_mp_cycles_v3 c on c.checkout=f.checkout and c.environment='production' and c.payment=f.payment where f.checkout=i.id))
 order by i.created_at desc) from private.bv_mp_checkout_intents i left join private.bv_signed_v1 a on a.checkout=i.id left join private.bv_withdrawals_v1 w on w.checkout=i.id left join public.subscriptions s on s.id=i.id where ((admin_ok and p.id<>me and i.user_id=p.id) or (p.id=me and coalesce(a.signer,i.user_id)=me)) and i.environment='production') contracts
 from public.profiles p where p.id=me or (admin_ok and (exists(select 1 from public.enrollments where user_id=p.id) or exists(select 1 from private.bv_mp_checkout_intents where user_id=p.id and environment='production')))
 ) q));
end $function$
;
CREATE OR REPLACE FUNCTION public.bv_review_annual_v3(p_id uuid, p_reason text, p_fee integer, p_note text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare q jsonb; price int;
begin
 if private.current_staff_role() is distinct from 'admin' then raise exception 'admin_required';end if;
 if p_reason is null or p_reason not in ('voluntary','waiver','full') or p_fee is null or p_fee<0 or coalesce(length(trim(p_note)),0) not between 10 and 400 then raise exception 'invalid_review';end if;
 select i.agreed_price_cents, private.bv_quote_annual_v3(i.agreed_price_cents,f.released_at,w.requested,true) into strict price,q
 from private.bv_mp_checkout_intents i join private.bv_signed_v1 a on a.checkout=i.id join private.bv_withdrawals_v1 w on w.checkout=i.id
 join private.bv_fin_payments f on f.checkout=i.id
 where i.id=p_id and i.environment='production' and i.consent_version in ('annual12-v1','pix-year-v1') and a.version='BV-2026-12-21.1' and a.evidence->'fidelity12'='true'::jsonb and a.evidence->>'feePercent'='10'
 and a.signer<>auth.uid() and i.user_id<>auth.uid() and f.state='approved' and f.released_at is not null for update of f;
 if p_fee>(case when p_reason='voluntary' then (q->>'maxFee')::int else 0 end) then raise exception 'invalid_fee';end if;
 insert into private.bv_review_annual_v3(checkout,reviewer,fee,refund,reason,justification)
 values(p_id,auth.uid(),p_fee,(case when p_reason='full' then price else (q->>'balance')::int end)-p_fee,p_reason,trim(p_note));
 return true;
end $function$
;
CREATE OR REPLACE FUNCTION public.bv_mp_apply_cycle_v3(p_env text, p_checkout uuid, p_sub text, p_plan text, p_amount integer, p_invoice text, p_payment text, p_state text, p_updated timestamp with time zone, p_approved timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
 SET "TimeZone" TO 'America/Sao_Paulo'
AS $function$
declare i private.bv_mp_checkout_intents%rowtype; until_at timestamptz; target text;
begin
 if p_env is null or p_env not in ('test','production') or p_state is null or p_state not in ('approved','refunded','charged_back','in_mediation','rejected','cancelled','pending','in_process')
 or coalesce(p_invoice,'') !~ '^[a-zA-Z0-9_-]{1,128}$' or coalesce(p_payment,'') !~ '^[0-9]{1,32}$'
 or p_updated is null or not isfinite(p_updated) or p_updated>now()+interval '5 minutes' then return false;end if;
 select a.* into i from private.bv_mp_checkout_intents a join private.bv_mp_plan_mapping m on m.plan_id=a.plan_id and m.environment=a.environment
 join public.plans b on b.id=a.plan_id
 where a.id=p_checkout and a.environment=p_env and a.provider_subscription_id=p_sub and a.state in ('authorized','paid','cancelled','expired')
 and a.consent_at is not null and (a.consent_version='monthly-v1' or (a.consent_version='annual12-v1' and p_env='production' and a.provider_subscription_id='annual_'||p_payment) or (a.consent_version in ('pix-v1','pix-year-v1') and a.provider_subscription_id='pix_'||p_payment)) and a.agreed_price_cents=p_amount and (case when a.consent_version='annual12-v1' then (m.price_cents*95/100)*12 when a.consent_version='pix-year-v1' then m.price_cents*108/10 else m.price_cents end)=p_amount and m.provider_plan_id=p_plan
 and (p_env='test' or a.state in ('paid','cancelled','expired') or (m.checkout_enabled and b.is_active)) for update of a;
 if not found then return false; end if;
 if p_env='production' and p_state='approved' and not exists(
 select 1 from private.bv_fin_payments f where f.payment=p_payment and f.checkout=i.id and f.invoice=p_invoice and f.state='approved' and f.released_at<=now() and f.updated=p_updated) then return false; end if;
 if p_state='approved' and (p_approved is null or not isfinite(p_approved) or p_approved<i.consent_at-interval '5 minutes' or p_approved>p_updated) then return false;end if;
 insert into private.bv_mp_cycles_v3 as c(environment,invoice,payment,checkout,payment_state,provider_updated,approved_at,paid_until)
 values(p_env,p_invoice,p_payment,i.id,p_state,p_updated,p_approved,case when p_state='approved' then (case when p_env='test' then p_approved else (select released_at from private.bv_fin_payments where payment=p_payment) end)+ (case when i.consent_version in ('annual12-v1','pix-year-v1') then interval '12 months' else interval '1 month' end) end)
 on conflict(environment,invoice) do update set payment_state=excluded.payment_state,provider_updated=excluded.provider_updated,approved_at=excluded.approved_at,paid_until=excluded.paid_until
 where c.checkout=excluded.checkout and c.payment=excluded.payment and (c.provider_updated<excluded.provider_updated or
 (c.provider_updated=excluded.provider_updated and excluded.payment_state in ('refunded','charged_back') and c.payment_state='approved'))
 and c.payment_state not in ('refunded','charged_back');
 if not found then return exists(select 1 from private.bv_mp_cycles_v3 where environment=p_env and invoice=p_invoice and payment=p_payment and checkout=i.id); end if;
 if p_env='test' then return true;end if;
 select max(paid_until) into until_at from private.bv_mp_cycles_v3 where checkout=i.id and environment='production' and payment_state='approved';
 if i.consent_version in ('annual12-v1','pix-year-v1') and exists(select from private.bv_withdrawals_v1 where checkout=i.id) then return true;end if;
 if until_at>now() then target:='active';
 elsif i.state in ('paid','cancelled','expired') then target:='past_due';
 else return true; end if;
 if target='active' then
   insert into public.subscriptions as s(id,user_id,plan_id,status,valid_until) values(i.id,i.user_id,i.plan_id,target,until_at)
   on conflict(id) do update set status=excluded.status,valid_until=excluded.valid_until
   where s.user_id=i.user_id and s.plan_id=i.plan_id and s.status in ('active','past_due','expired') and (s.status,s.valid_until) is distinct from (excluded.status,excluded.valid_until);
   update private.bv_mp_checkout_intents set state='paid',updated_at=now() where id=i.id and state='authorized';
 else
   update public.subscriptions set status=target,valid_until=least(now(),until_at) where id=i.id and user_id=i.user_id and plan_id=i.plan_id and status='active';
 end if;
 return true;
end $function$
;

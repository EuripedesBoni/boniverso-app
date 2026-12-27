import json,random,hashlib,collections
from pathlib import Path
R=Path('release')
R.mkdir(exist_ok=True)
questions=[]
rng=random.Random(20261226)
AX={'ED':'Educação','TE':'Tecnologia e mídia','MA':'Meio ambiente','SA':'Saúde','CI':'Cidadania e direitos','CU':'Cultura e sociedade','TR':'Trabalho e economia','TX':'Técnica de escrita'}
TEX='Interpretação e compreensão textual'; GE='Gêneros e tipologias textuais'; CO='Coesão e coerência'; SEM='Semântica e intertextualidade'; VA='Variação linguística e funções da linguagem'; GR='Gramática aplicada ao texto'; LI='Literatura'
def add(group,topic,axis,fmt,stim,prompt,correct,wrong,diff='Intermediário'):
    opts=[correct,*wrong]
    assert len(opts)==4 and len({x[0].casefold().strip() for x in opts})==4,(group,prompt,opts)
    rng.shuffle(opts)
    idx=opts.index(correct)
    questions.append(dict(slug=f'bv-ampliado-{len(questions)+1:04}',topic=topic,axis=AX.get(axis,axis),format=fmt,stimulus=stim,difficulty=diff,board='BoniVerso',exam_year=2026,origin='Autoral',prompt=prompt,options=[x[0] for x in opts],correct_index=idx,explanations=[x[1] for x in opts]))
def tup(t,e):return (t,e)
# Reportagens ficcionais, explicitamente didáticas. Cada texto permite oito habilidades distintas.
reports='''ED|Biblioteca itinerante|uma biblioteca municipal|a distância até os livros|enviar um ônibus-biblioteca a bairros periféricos|ampliar empréstimos|o acervo ainda é pequeno
TE|Oficinas digitais na terceira idade|um centro comunitário|a dificuldade com serviços digitais|dar oficinas gratuitas a idosos|ampliar a autonomia digital|faltam equipamentos para todos
MA|Horta comunitária|uma associação de moradores|a falta de espaços verdes|transformar terreno ocioso em horta|estimular cultivo coletivo|a área precisa de água constante
SA|Escuta na escola|uma equipe de orientação|a dificuldade de buscar apoio emocional|criar plantões de escuta|facilitar o acolhimento|o serviço não substitui atendimento especializado
CI|Calçadas acessíveis|um conselho municipal|rotas de pedestres com obstáculos|mapear barreiras nas calçadas|priorizar adaptações|parte das obras depende de orçamento
CU|Memória de um bairro|um coletivo cultural|o desaparecimento de relatos locais|registrar histórias de moradores|preservar memória comunitária|nem todos os depoimentos foram coletados
TR|Formação profissional|uma escola técnica|a necessidade de novas competências digitais|oferecer cursos noturnos|facilitar a atualização de trabalhadores|há poucas vagas
ED|Leitura na infância|um grupo de docentes|o acesso desigual a livros|organizar empréstimos para levar para casa|ampliar o contato com leitura|a participação familiar ainda é variável
TE|Verificação de notícias|um jornal escolar|a circulação de boatos em grupos|criar uma oficina de checagem|ensinar avaliação de fontes|a oficina não alcançou todas as turmas
MA|Reaproveitamento de alimentos|uma cooperativa|o descarte de alimentos aproveitáveis|redistribuir excedentes selecionados|reduzir desperdício|o transporte refrigerado é limitado
SA|Promoção da atividade física|uma unidade comunitária|a falta de orientação para exercícios|organizar encontros orientados|estimular práticas seguras de movimento|os horários não atendem a todos
CI|Participação juvenil|um grêmio estudantil|a baixa participação de estudantes nas decisões|promover assembleias abertas|ampliar representação|alguns turnos ainda participam pouco
CU|Cinema de bairro|um grupo de artistas|a escassez de sessões culturais acessíveis|exibir filmes em praças|democratizar o acesso ao cinema|chuvas podem interromper sessões
TR|Inclusão profissional|uma organização social|barreiras de entrada no primeiro emprego|oferecer preparação para entrevistas|ampliar oportunidades de jovens|não há garantia de contratação
ED|Monitoria entre colegas|uma escola pública|dificuldades em conteúdos de leitura|organizar grupos de monitoria|apoiar a aprendizagem|o projeto depende de acompanhamento docente
TE|Segurança de dados|uma equipe escolar|práticas inseguras no uso de senhas|orientar alunos sobre proteção de contas|reduzir riscos digitais|nem todos os dispositivos estão atualizados
MA|Reciclagem na feira|uma associação de feirantes|a mistura de diferentes resíduos|instalar pontos de separação|melhorar a coleta seletiva|a retirada dos resíduos é irregular
SA|Acesso à informação em saúde|uma biblioteca comunitária|a dificuldade de entender orientações de saúde|criar materiais em linguagem clara|facilitar a compreensão|os materiais precisam de revisão periódica
CI|Documentos acessíveis|um serviço público|formulários difíceis de compreender|revisar instruções com usuários|simplificar o atendimento|alguns termos técnicos permanecem necessários
CU|Festa tradicional|uma associação cultural|o enfraquecimento de práticas locais|realizar oficinas com moradores mais velhos|transmitir saberes entre gerações|o espaço disponível é reduzido
TR|Transporte de trabalhadores|um grupo de pesquisadores|deslocamentos demorados|mapear trajetos e horários|subsidiar propostas de mobilidade|a pesquisa cobre apenas uma parte da cidade
ED|Aprendizagem de adultos|um centro de EJA|a dificuldade de conciliar estudo e trabalho|ofertar atividades em horários flexíveis|favorecer permanência dos estudantes|a evasão ainda precisa ser monitorada
TE|Acessibilidade digital|uma equipe de desenvolvimento|páginas difíceis de usar com leitores de tela|revisar contraste e navegação por teclado|ampliar a acessibilidade|a avaliação com usuários continua necessária
MA|Sombra em espaços públicos|uma equipe de urbanismo|o calor em pontos de espera|planejar arborização e cobertura|melhorar o conforto térmico|as árvores levam tempo para crescer
SA|Alimentação escolar|um conselho de alimentação|o desperdício de refeições|ajustar porções com observação do consumo|reduzir sobras|as necessidades nutricionais precisam ser preservadas
CI|Acesso à biblioteca|uma equipe de voluntários|barreiras para pessoas com deficiência visual|ofertar audiolivros e sinalização acessível|ampliar o acesso à leitura|o catálogo acessível ainda é limitado
CU|Museu de histórias|um museu municipal|a baixa participação dos moradores na curadoria|receber objetos e relatos comunitários|valorizar múltiplas memórias|o armazenamento exige infraestrutura
TR|Feira de empreendedores|uma associação comercial|a pouca visibilidade de pequenos negócios|organizar uma feira de produção local|ampliar oportunidades de divulgação|nem todos os participantes terão vendas
ED|Escrita em oficinas|uma professora de português|a dificuldade de organizar argumentos|propor reescritas com devolutivas|desenvolver a autonomia textual|os avanços exigem prática continuada
TE|Uso crítico de IA|um laboratório pedagógico|o uso de respostas automáticas sem checagem|ensinar revisão e verificação de resultados|estimular o pensamento crítico|ferramentas podem cometer erros
MA|Consumo de água|uma comunidade escolar|o desperdício em torneiras|monitorar consumo e reparar vazamentos|reduzir desperdícios|o acompanhamento precisa continuar
SA|Comunicação inclusiva|um serviço de saúde|a dificuldade de comunicação com parte dos usuários|adotar recursos de comunicação acessível|facilitar a orientação|a equipe ainda precisa de formação
CI|Praça para todos|uma comissão de moradores|a falta de áreas públicas inclusivas|ouvir moradores e propor adaptações|ampliar o uso do espaço coletivo|a execução depende de autorização
CU|Clube de leitura|uma casa de cultura|a pouca oferta de atividades literárias|criar encontros de leitura compartilhada|estimular troca de interpretações|os horários precisam ser ampliados
TR|Educação financeira básica|um centro de formação|a dificuldade de organizar despesas|oferecer oficinas de planejamento|apoiar decisões informadas|a renda dos participantes continua variável
ED|Ciências na comunidade|uma equipe de estudantes|a pouca aproximação entre escola e moradores|organizar uma feira de experimentos|divulgar conhecimentos científicos|o evento ocorre apenas uma vez por semestre
TE|Notícias acessíveis|uma redação comunitária|a dificuldade de leitura de textos longos|criar resumos com linguagem simples|facilitar o acesso às informações|os textos completos ainda são necessários
MA|Compostagem escolar|uma turma|o descarte de resíduos orgânicos|montar uma composteira|reaproveitar parte dos resíduos|o projeto exige controle de umidade
SA|Sinalização em serviços|uma equipe de atendimento|a dificuldade de localizar setores|reorganizar mapas e placas|orientar os usuários|a sinalização precisa de atualizações
CI|Vozes da comunidade|um conselho local|a baixa presença de grupos diversos em reuniões|divulgar consultas em diferentes canais|ampliar a participação|nem todas as pessoas têm acesso à internet'''.splitlines()
assert len(reports)==40
for i,line in enumerate(reports):
    ax,title,actor,problem,action,goal,limit=line.split('|')
    a=28+(i*13)%49;b=a+6+(i*7)%31
    # Different numbers and scope, clearly fictional.
    body=f'{actor.capitalize()} identificou {problem}. Para enfrentar o problema, decidiu {action}, com a finalidade de {goal}. Em um levantamento fictício com 100 participantes, {a} relataram conseguir realizar a atividade antes da iniciativa e {b} depois. No entanto, {limit}. Essa iniciativa será acompanhada em uma próxima etapa.'
    stim={'type':'text','title':title,'label':'Reportagem fictícia para fins didáticos','body':body}
    def A(topic,p,c,w,d='Intermediário'):add('report',topic,ax,'Reportagem',stim,f'Em “{title}”, {p}',c,w,d)
    A(TEX,'qual é a ideia central da reportagem?',tup(f'A resposta a um problema por meio de uma iniciativa voltada a {goal}.','Resume contexto, ação e finalidade, sem extrapolar a notícia.'),[tup('A descrição de uma situação sem relação com a comunidade.','O texto trata de uma ação comunitária contextualizada.'),tup('A comprovação de que todo o problema foi definitivamente resolvido.','A ressalva final impede essa conclusão absoluta.'),tup('A defesa de que nenhuma atividade de acompanhamento deve ocorrer.','O texto anuncia acompanhamento posterior.')])
    A(TEX,'qual ação foi efetivamente apresentada no texto?',tup(action.capitalize()+'.','A ação é declarada na segunda frase.'),[tup('Encerrar todas as atividades já realizadas.','O texto prevê continuidade, não encerramento.'),tup('Transferir toda a responsabilidade a pessoas externas.','Não há informação de transferência.'),tup('Substituir o levantamento por uma opinião individual.','A reportagem relata um levantamento.')],'Básico')
    A(TEX,'o que é correto inferir dos números apresentados?',tup(f'Houve aumento de {b-a} pontos percentuais entre os dois momentos da amostra.','Como são 100 participantes, a diferença corresponde aos pontos percentuais.'),[tup(f'O valor final foi {b-a}% de toda a população do país.','O texto restringe os dados à amostra fictícia.'),tup('Todos os participantes tiveram melhora.','O valor final não equivale a 100 participantes.'),tup('O levantamento demonstra causalidade definitiva.','Uma comparação descritiva não prova causalidade por si só.')])
    A(TEX,'qual informação limita a conclusão sobre a iniciativa?',tup(limit.capitalize()+'.','A última ressalva apresenta uma limitação explícita.'),[tup('A existência de um título.','O título não constitui uma limitação da ação.'),tup('A ausência de qualquer participante.','Há uma amostra descrita.'),tup('A inexistência do problema inicial.','A primeira frase identifica o problema.')])
    A(CO,'qual relação “No entanto” estabelece com a frase anterior?',tup('Contraste: apresenta uma ressalva ao resultado observado.','O conectivo introduz uma informação que relativiza o resultado.'),[tup('Causa: indica por que os números necessariamente mudaram.','Não explica a causa da mudança.'),tup('Finalidade: apresenta a meta original da iniciativa.','A meta foi apresentada anteriormente.'),tup('Adição de informação equivalente, sem ressalva.','A expressão expressa oposição ou contraste.')],'Básico')
    A(CO,'a expressão “Essa iniciativa” retoma qual informação?',tup(action.capitalize()+'.','O demonstrativo retoma a intervenção anteriormente descrita.'),[tup('Uma ação a ser definida por outro texto.','A ação está definida no próprio texto.'),tup('O título isoladamente, sem a ação realizada.','O referente é a iniciativa, não o título.'),tup('A ausência de qualquer atividade anterior.','A retomada pressupõe uma ação mencionada.')],'Básico')
    A(GE,'qual é a finalidade predominante do gênero apresentado?',tup('Informar sobre uma ação local, apresentando contexto, resultados e limites.','A estrutura expositiva de reportagem serve para contextualizar e informar.'),[tup('Ordenar ao leitor que siga instruções de um manual.','Não há sequência prescritiva.'),tup('Narrar uma aventura fantástica de um personagem.','O relato é apresentado como informativo, ainda que a situação seja fictícia.'),tup('Vender o produto de uma empresa por meio de slogan.','Não há objetivo comercial expresso.')])
    A(SEM,'qual reescrita preserva o sentido de finalidade expresso em “com a finalidade de”?',tup('Com o objetivo de.','A expressão mantém a ideia de propósito da ação.'),[tup('Apesar de.','Introduz concessão, não finalidade.'),tup('Em consequência de.','Aponta causa ou consequência já estabelecida.'),tup('Por oposição a.','Expressa contraste, não propósito.')],'Básico')
# Infográficos: números fictícios plausíveis, com barras, proporções e leitura crítica.
infodata='''ED|Empréstimos de livros por turma|7º ano|8º ano|9º ano
TE|Participação em oficinas digitais|Iniciantes|Intermediários|Avançados
MA|Materiais entregues à coleta seletiva|Papel|Plástico|Metal
SA|Participação em atividades comunitárias|Caminhada|Alongamento|Dança
CI|Demandas em uma consulta cidadã|Calçadas|Iluminação|Transporte
CU|Visitas a atividades culturais|Cinema|Museu|Teatro
TR|Interesse em cursos de capacitação|Informática|Comunicação|Gestão
ED|Escolhas de gêneros de leitura|Conto|Crônica|Poema
TE|Preferências de fontes de informação|Portal escolar|Rádio|Jornal
MA|Destino de resíduos de uma feira|Compostagem|Reciclagem|Rejeito
SA|Avaliação de clareza de materiais|Cartaz|Vídeo|Folheto
CI|Sugestões para uma praça|Bancos|Sombra|Rampas
CU|Oficinas culturais escolhidas|Música|Dança|Fotografia
TR|Modos de deslocamento ao trabalho|Ônibus|Bicicleta|A pé
ED|Participação em clubes escolares|Leitura|Ciências|Esportes
TE|Pedidos de apoio digital|Cadastro|Navegação|Acessibilidade
MA|Consumo semanal de água por setor|A|B|C
SA|Participação em palestras de prevenção|Turno manhã|Turno tarde|Turno noite
CI|Uso de canais de participação|Consulta online|Reunião|Formulário
CU|Frequência em espaços de cultura|Biblioteca|Centro cultural|Praça
TR|Demandas de qualificação|Planilhas|Atendimento|Escrita
ED|Questões respondidas em três áreas|Interpretação|Gramática|Literatura
TE|Preferência de formato de conteúdo|Texto|Áudio|Vídeo
MA|Mudas distribuídas por local|Escola|Praça|Horta
SA|Materiais informativos distribuídos|Unidade A|Unidade B|Unidade C
CI|Solicitações de serviço por canal|Aplicativo|Telefone|Presencial
CU|Produções em feira artística|Desenho|Pintura|Escultura
TR|Participantes de oficinas profissionais|Grupo A|Grupo B|Grupo C
ED|Participação em monitorias|Língua Portuguesa|Matemática|Ciências
TE|Tipos de mensagem analisados|Notícia|Opinião|Publicidade
MA|Pontos de descarte mapeados|Bairro Norte|Bairro Sul|Bairro Centro
CI|Ações de voluntariado|Leitura|Horta|Cultura'''.splitlines()
assert len(infodata)==32
for i,line in enumerate(infodata):
    ax,title,*labels=line.split('|')
    values=[18+(i*7)%36,44+(i*9)%43,10+(i*11)%29]
    # Ensure no ties, and vary bar ordering.
    if len(set(values))<3:values[1]+=2
    order=[0,1,2];rng.shuffle(order)
    vals=[values[j] for j in order]; labs=[labels[j] for j in order]
    items=[{'label':x,'value':v} for x,v in zip(labs,vals)]
    stim={'type':'infographic','title':title,'label':'Infográfico didático · números fictícios','unit':'registros','items':items}
    max_i=vals.index(max(vals));min_i=vals.index(min(vals));tot=sum(vals);diff=max(vals)-min(vals)
    def F(p,c,w,d='Intermediário',t=TEX):add('infographic',t,ax,'Infográfico',stim,f'No infográfico “{title}”, {p}',c,w,d)
    F('qual categoria apresenta o maior número de registros?',tup(labs[max_i],f'A categoria apresenta {vals[max_i]} registros, o maior valor.'),[tup(labs[j],f'Possui {vals[j]} registros, abaixo do máximo.') for j in range(3) if j!=max_i]+[tup('Todas as categorias têm o mesmo valor.','As barras apresentam valores diferentes.')],'Básico')
    F('qual categoria apresenta o menor número?',tup(labs[min_i],f'O menor valor é {vals[min_i]}.'),[tup(labs[j],f'Possui {vals[j]} registros, acima do mínimo.') for j in range(3) if j!=min_i]+[tup('Não é possível comparar os valores.','As barras e os rótulos informam as quantidades.')],'Básico')
    opts=[diff+5,diff+10,max(vals)+min(vals)]
    while len(set(opts+[diff]))<4:opts[-1]+=1
    F('qual diferença separa a maior e a menor quantidade?',tup(str(diff),f'{max(vals)} − {min(vals)} = {diff}.'),[tup(str(n),'Não corresponde à diferença entre o maior e o menor valor.') for n in opts])
    F('qual é a soma dos três valores?',tup(str(tot),f'{vals[0]} + {vals[1]} + {vals[2]} = {tot}.'),[tup(str(n),'A soma precisa incluir os três valores indicados.') for n in [tot+10,tot-5,tot+20]],'Básico')
    F('qual interpretação é metodologicamente adequada?',tup(f'{labs[max_i]} lidera os registros representados, sem provar uma preferência universal.','O gráfico permite comparação na amostra, não generalização automática.'),[tup('Os dados revelam a causa de todas as diferenças.','A comparação descritiva não demonstra causalidade.'),tup('Os números são percentuais de toda a população brasileira.','A unidade é registros e os dados são fictícios.'),tup('O gráfico comprova que não há outras categorias possíveis.','O recorte não esgota todas as possibilidades.')], 'Intermediário',SEM)
# Charges e tirinhas originais: painéis visuais, falas e descrição acessível. Nada reproduzido de terceiros.
comics='''TE|O filtro de notícias|Charge|📱|No celular, uma fila enorme compartilha um boato e ignora um aviso de checagem.|“Antes de confirmar, compartilhe!”|Critica a pressa de compartilhar informações sem verificar.|A mensagem verbal inverte ironicamente a atitude responsável.
MA|A torneira falante|Tirinha|🚰|Uma pessoa escreve um cartaz de economia de água; no quadro seguinte, a torneira continua pingando.|“Economizar começa amanhã.”|Critica a distância entre discurso ambiental e prática.|A fala adia justamente a ação que o cartaz defende.
ED|Livro de enfeite|Charge|📚|Uma estante cheia de livros lacrados tem uma placa de incentivo à leitura.|“Aqui a leitura tem muito espaço!”|Critica a valorização apenas simbólica dos livros.|A estante sugere acesso, mas os lacres revelam que os livros não são usados.
CI|A rampa impossível|Charge|♿|Uma placa indica uma rampa acessível, mas um vaso enorme impede a passagem.|“Acessibilidade garantida.”|Critica a acessibilidade anunciada sem condições reais de uso.|O bloqueio visual contradiz a mensagem da placa.
CU|Memória esquecida|Tirinha|🎭|Uma pessoa fotografa um monumento; uma idosa tenta contar a história do lugar, mas ninguém a escuta.|“Já registrei tudo!”|Critica a redução da memória cultural a imagens superficiais.|A fala sugere completude, enquanto o relato oral é ignorado.
SA|Informação sem tradução|Charge|💬|Um cartaz de saúde contém termos técnicos, diante de uma pessoa confusa com um dicionário.|“Simples assim!”|Critica mensagens de orientação pouco acessíveis.|A expressão de facilidade contrasta com a dificuldade do público.
TR|O tempo da viagem|Tirinha|🚌|Um trabalhador sai de casa cedo; no quadro seguinte, a fila do ônibus ocupa toda a calçada.|“Meu turno extra começa antes do trabalho.”|Critica a perda de tempo em deslocamentos cotidianos.|A metáfora do turno extra relaciona deslocamento e jornada.
TE|O robô e a tarefa|Tirinha|🤖|Um aluno pede uma resposta ao robô; depois, tenta explicar a resposta ao professor e fica em silêncio.|“Copiei até o que não entendi.”|Critica o uso de tecnologia sem aprendizagem crítica.|O silêncio final evidencia que copiar não equivale a compreender.
MA|O planeta de papel|Charge|🌎|Uma pilha de folhetos sobre reciclagem termina dentro de uma lixeira comum.|“Nossa campanha foi um sucesso!”|Critica campanhas sem coerência prática.|O destino dos folhetos contradiz a comemoração da campanha.
ED|O mural de participação|Tirinha|📝|O mural escolar convida todos a sugerir melhorias; uma caixa de sugestões está trancada.|“Todas as opiniões são bem-vindas.”|Critica a participação oferecida apenas no discurso.|A caixa fechada impede concretizar o convite.
CI|Fila preferencial|Charge|🚶|Uma placa de fila preferencial aponta para um corredor bloqueado por carrinhos.|“Basta seguir as setas.”|Critica a falta de condições reais de acesso.|A seta não resolve a barreira física apresentada.
CU|O teatro fechado|Charge|🎟️|Um cartaz anuncia cultura para todos, mas uma grade bloqueia a entrada do teatro.|“A cultura está de portas abertas.”|Critica a contradição entre universalização e barreiras.|A grade contradiz literalmente a expressão portas abertas.
TE|Senha no mural|Tirinha|🔑|Um personagem cria uma senha forte; depois, cola a senha em um papel na tela.|“Agora está totalmente protegida.”|Critica a falsa segurança baseada apenas na criação da senha.|O papel exposto anula a proteção sugerida.
MA|A árvore prometida|Tirinha|🌱|Uma praça tem placa “futura área verde”; anos depois, a mesma placa está numa área sem sombra.|“Estamos quase lá.”|Critica promessas ambientais sem execução.|A repetição temporal torna visível a demora.
SA|O aviso ilegível|Charge|🩺|Um aviso minúsculo de serviço público está distante, diante de pessoas olhando para ele.|“Informação ao alcance de todos.”|Critica formatos informativos que dificultam o acesso.|A distância e o tamanho contradizem o alcance anunciado.
TR|Curso e tempo|Tirinha|⏰|Uma trabalhadora recebe convite para um curso; percebe que ocorre durante seu expediente.|“É só ter vontade!”|Critica explicações individuais para obstáculos de formação.|O conflito de horários mostra uma barreira concreta.
ED|A redação instantânea|Tirinha|✍️|Um aluno entrega o primeiro rascunho; a versão seguinte mantém todos os mesmos erros.|“Revisei mentalmente.”|Critica a falta de revisão efetiva na escrita.|A repetição dos erros contradiz a ideia de revisão.
CI|A reunião vazia|Charge|🗳️|Uma sala de reunião comunitária está vazia e um cartaz informa que a reunião foi divulgada só internamente.|“Ninguém quis participar.”|Critica a atribuição de culpa por baixa participação quando a divulgação é insuficiente.|O cartaz revela um obstáculo ao acesso à informação.
CU|O museu sem legenda|Tirinha|🏛️|Um visitante observa um objeto exposto; procura uma legenda e encontra uma placa sem informações.|“Está tudo explicado aqui.”|Critica a comunicação cultural que não contextualiza o acervo.|A ausência de legenda contradiz a fala.
TE|Notificação infinita|Charge|🔔|Um personagem tenta ler um livro enquanto notificações ocupam quase todo o espaço ao redor.|“Só mais um minuto de concentração.”|Critica a fragmentação da atenção pelas interrupções digitais.|A acumulação visual de avisos dificulta a concentração anunciada.'''.splitlines()
assert len(comics)==20
for i,line in enumerate(comics):
    ax,title,fmt,icon,scene,speech,crit,relation=line.split('|')
    panels=[{'icon':icon,'scene':scene,'speech':speech}]
    if fmt=='Tirinha':
        # The original scene describes a sequence; visually distinguish the setup and outcome.
        split=scene.split(';',1)
        if len(split)==2:panels=[{'icon':icon,'scene':split[0].strip(),'speech':''},{'icon':icon,'scene':split[1].strip(),'speech':speech}]
        else:panels=[{'icon':icon,'scene':'Situação inicial: '+scene.split(' e ',1)[0],'speech':''},{'icon':icon,'scene':scene,'speech':speech}]
    stim={'type':'comic','title':title,'label':fmt+' original · material didático','panels':panels}
    def C(t,p,c,w,d='Intermediário'):add('comic',t,ax,fmt,stim,f'Na {fmt.lower()} “{title}”, {p}',c,w,d)
    C(TEX,'qual leitura crítica é sustentada pela situação apresentada?',tup(crit,'A interpretação integra a situação visual e a fala final.'),[tup('Apresenta uma solução plenamente realizada, sem qualquer contradição.','A cena revela uma contradição, não uma solução definitiva.'),tup('Busca apenas descrever a aparência física dos personagens.','O foco é a crítica a uma atitude ou prática social.'),tup('Defende que o problema não existe e não merece discussão.','O recurso humorístico evidencia precisamente o problema.')])
    C(SEM,'como a linguagem verbal e a visual constroem o humor?',tup(relation,'A resposta reconhece o contraste ou a relação específica entre as linguagens.'),[tup('A imagem repete literalmente a fala, sem acrescentar sentido.','O contexto visual modifica ou contradiz a leitura literal.'),tup('A fala apresenta um dado estatístico comprovado.','A fala integra a situação humorística, não apresenta evidência estatística.'),tup('As duas linguagens tratam de assuntos totalmente independentes.','A interpretação depende da relação entre elas.')])
    C(GE,'qual é a função predominante desse gênero no contexto?',tup('Provocar reflexão crítica com recursos verbais e visuais.','O gênero utiliza humor e relação entre linguagens para discutir um comportamento.'),[tup('Transmitir instruções de montagem de um equipamento.','Não há procedimento de montagem.'),tup('Registrar fatos em um documento jurídico.','Não apresenta estrutura jurídica.'),tup('Fornecer um relatório técnico com dados experimentais.','Não há metodologia nem resultados experimentais.')],'Básico')
    C(VA,'qual interpretação da fala evita uma leitura exclusivamente literal?',tup('A fala deve ser interpretada considerando a situação, o propósito crítico e a ironia.','A intenção comunicativa depende do contexto e não apenas das palavras.'),[tup('Toda frase pronunciada em tom humorístico é necessariamente verdadeira.','O humor pode construir sentidos não literais.'),tup('O enunciado não tem relação com o contexto.','A situação fornece pistas indispensáveis.'),tup('A norma-padrão impede qualquer ironia.','A ironia é um recurso de sentido, não um erro gramatical.')])
# Textos literários originais, de pequena extensão.
lit='''CU|A última fotografia|Eu abri a caixa de retratos. O rosto de minha avó era uma ponte para uma cidade que já não existia.|primeira pessoa|metáfora|A recordação aproxima o presente de um passado transformado.
MA|Chuva na janela|A chuva batia no vidro; dentro da casa, o relógio cochichava que a noite ainda era longa.|terceira pessoa|personificação|A descrição transforma a espera em experiência sensível.
ED|O caderno|Eu procurava a resposta no fim do livro, mas a pergunta crescia em cada página.|primeira pessoa|metáfora|A aprendizagem é apresentada como descoberta que amplia dúvidas.
TE|Cidade notificada|Luzes piscavam como vaga-lumes na praça, mas eram apenas telas que arrancavam os olhares do céu.|terceira pessoa|comparação|O contraste sugere uma relação fragmentada com o ambiente.
CI|O portão|O portão permaneceu calado, como se guardasse todas as promessas do bairro.|terceira pessoa|personificação|O espaço físico simboliza expectativas não realizadas.
CU|A receita antiga|Eu encontrei na receita uma medida que não cabia em colher alguma: a saudade.|primeira pessoa|metáfora|A comida funciona como vínculo afetivo e de memória.
SA|A cadeira|O corredor respirava devagar, e cada cadeira vazia parecia sustentar uma história ainda não contada.|terceira pessoa|personificação|A espera é representada por um ambiente carregado de significados.
TR|A estação|Eu carregava o dia nos ombros e esperava o trem que me devolveria à casa.|primeira pessoa|metáfora|O cansaço do trabalho é figurado como peso físico.
MA|O rio|O rio falava entre as pedras, mas a cidade já não sabia escutar seu recado.|terceira pessoa|personificação|A imagem sugere distanciamento entre sociedade e natureza.
ED|O lápis|O lápis dançava no papel; cada erro apagado abria lugar para outro começo.|terceira pessoa|personificação|A reescrita é percebida como possibilidade de aprendizagem.
CU|A praça antiga|Eu voltei à praça. As árvores eram testemunhas de um tempo que eu julgava perdido.|primeira pessoa|metáfora|A paisagem evoca continuidade da memória.
TE|A mensagem|As palavras chegaram rápidas como flechas, mas nenhuma alcançou o silêncio da pergunta.|terceira pessoa|comparação|A velocidade das mensagens não garante comunicação significativa.
CI|A janela|Eu via, pela janela, um mundo enorme que às vezes cabia no sorriso de quem entrava.|primeira pessoa|hipérbole|A percepção afetiva transforma o tamanho simbólico do mundo.
CU|O livro aberto|As páginas sorriam à luz, oferecendo um caminho que só a imaginação podia percorrer.|terceira pessoa|personificação|A leitura é representada como experiência imaginativa.
TR|O relógio|Eu perseguia minutos como quem tenta segurar areia com os dedos.|primeira pessoa|comparação|A passagem do tempo é apresentada como difícil de controlar.
SA|As pausas|O silêncio era um abrigo, e nele as palavras descansavam antes de voltar.|terceira pessoa|metáfora|A pausa é concebida como espaço de recomposição.
MA|Semente|Eu plantei uma esperança no quintal e esperei que o verde aprendesse o caminho da luz.|primeira pessoa|metáfora|A plantação sugere esperança e renovação.
ED|A pergunta|O menino levou uma pergunta para casa, e ela cresceu tanto que quase não coube na mochila.|terceira pessoa|hipérbole|O crescimento da curiosidade é intensificado figurativamente.
CU|O concerto|O violino chorava no palco, enquanto o público escutava uma saudade sem nome.|terceira pessoa|personificação|A música comunica emoções por uma imagem poética.
CI|As ruas|Eu caminhava por ruas que eram páginas de um livro escrito por muitas mãos.|primeira pessoa|metáfora|A cidade é vista como construção coletiva e narrativa.
TE|O arquivo|Os arquivos dormiam dentro do computador, até que uma palavra antiga os despertou.|terceira pessoa|personificação|A busca digital reativa lembranças e registros.
TR|O ofício|Eu aprendi o ofício como quem aprende a navegar: errando rotas e corrigindo velas.|primeira pessoa|comparação|A aprendizagem profissional é apresentada como processo de tentativa e ajuste.
MA|O chão|A terra pediu água com rachaduras, e o céu respondeu com uma nuvem passageira.|terceira pessoa|personificação|A paisagem expressa a tensão entre seca e expectativa de chuva.
ED|A biblioteca|Eu entrei sem saber aonde ir, e cada livro era uma porta que me convidava a escolher.|primeira pessoa|metáfora|A leitura é vista como abertura de possibilidades.
CU|O retorno|Ele guardava mil despedidas no bolso, mas somente uma carta lhe dizia por que voltar.|terceira pessoa|hipérbole|O exagero figurativo ressalta a intensidade emocional da volta.'''.splitlines()
assert len(lit)==25
fig_segments=['o rosto de minha avó era uma ponte','o relógio cochichava','a pergunta crescia em cada página','como vaga-lumes','O portão permaneceu calado','a saudade como uma medida','O corredor respirava devagar','carregava o dia nos ombros','O rio falava','O lápis dançava','As árvores eram testemunhas','rápidas como flechas','um mundo enorme que às vezes cabia no sorriso','As páginas sorriam','como quem tenta segurar areia','O silêncio era um abrigo','plantei uma esperança','quase não coube na mochila','O violino chorava','ruas que eram páginas de um livro','Os arquivos dormiam','como quem aprende a navegar','A terra pediu água','cada livro era uma porta','mil despedidas']
for i,line in enumerate(lit):
    ax,title,body,pers,figure,interp=line.split('|');stim={'type':'text','title':title,'label':'Trecho literário original','body':body}
    def L(t,p,c,w,d='Intermediário'):add('literary',t,ax,'Trecho literário',stim,f'No trecho “{title}”, {p}',c,w,d)
    L(LI,'qual interpretação se ajusta ao efeito construído?',tup(interp,'A leitura relaciona as imagens do trecho ao sentido temático.'),[tup('O trecho apresenta apenas a descrição objetiva de um experimento.','O texto utiliza imagens figurativas e construção estética.'),tup('A passagem constitui uma ordem administrativa.','Não existe orientação normativa.'),tup('O sentido é limitado ao significado literal de todas as palavras.','O trecho mobiliza recursos expressivos.')])
    if pers=='primeira pessoa':
        correct=tup('Primeira pessoa, marcada pela voz que relata a própria experiência.','O narrador usa marcas de primeira pessoa, como eu ou verbos correspondentes.')
        wrong=[tup('Terceira pessoa, com narrador totalmente externo.','Há marcas de primeira pessoa.'),tup('Segunda pessoa, por instruções dirigidas ao leitor.','A passagem não é uma instrução ao leitor.'),tup('Nenhuma perspectiva enunciativa.','Há uma voz que organiza o relato.')]
    else:
        correct=tup('Terceira pessoa, sem participação do narrador explicitada na cena.','O relato é construído sem marcas de eu narrador participante.')
        wrong=[tup('Primeira pessoa, com o narrador dizendo eu.','Não há marca explícita de um eu narrador.'),tup('Segunda pessoa, com ordens ao interlocutor.','Não há instrução ao leitor.'),tup('O texto não apresenta nenhuma voz narrativa.','A passagem organiza uma cena a partir de uma voz narrativa.')]
    L(LI,'qual perspectiva narrativa pode ser identificada?',correct,wrong,'Básico')
    figs={'metáfora':'Transfere sentidos por associação implícita entre imagens.','personificação':'Atribui ação ou característica humana a elemento não humano.','comparação':'Explicita aproximação por marcador comparativo.','hipérbole':'Intensifica uma ideia por exagero expressivo.'}
    L(SEM,f'qual figura de linguagem se destaca no segmento “{fig_segments[i]}”?',tup(figure.capitalize(),figs[figure]),[tup(f.capitalize(),('O trecho não depende principalmente desse procedimento. '+desc)) for f,desc in figs.items() if f!=figure])
    L(LI,'qual aspecto caracteriza a literariedade desse trecho?',tup('O uso expressivo da linguagem para construir imagens e sentidos além da informação direta.','A forma verbal e o trabalho com os sentidos são centrais para a experiência literária.'),[tup('A obrigação de ser um relato estatístico verificável.','A literariedade não depende de estatísticas.'),tup('A ausência completa de escolhas estilísticas.','Há escolhas de palavras e imagens.'),tup('A exigência de instruções numeradas.','Instruções numeradas são próprias de outros gêneros, não exigência literária.')],'Básico')
# Gramática em contexto: 35 situações, sete fenômenos e quatro operações linguísticas.
grammar=[]
def G(subject,good,bad,errs,rule,explain,term,role,transfer,transfer_bad,axis='TX'):
    grammar.append(dict(subject=subject,good=good,bad=bad,errs=errs,rule=rule,explain=explain,term=term,role=role,transfer=transfer,transfer_bad=transfer_bad,axis=axis))
# concordância verbal
for subj,verb,comp,sing,other,alt,altsing in [
('As bibliotecas','ampliaram','o horário de atendimento','ampliou','ampliará','Os centros culturais ofereceram oficinas.','Os centros culturais ofereceu oficinas.'),
('Os moradores','solicitaram','melhorias nas calçadas','solicitou','solicitara','As equipes registraram as demandas.','As equipes registrou as demandas.'),
('As escolas','organizaram','uma feira de leitura','organizou','organizara','Os docentes planejaram as atividades.','Os docentes planejou as atividades.'),
('Os relatórios','indicam','a necessidade de revisão','indica','indicava','As avaliações mostram avanços.','As avaliações mostra avanços.'),
('As oficinas','favorecem','a participação dos estudantes','favorece','favorecia','Os encontros estimulam a leitura.','Os encontros estimula a leitura.')]:
    good=f'{subj} {verb} {comp}.';bad=f'{subj} {sing} {comp}.'
    G(subj,good,bad,[f'{subj} {other} {comp}.',f'{subj} {sing} {comp}, de fato.'],'Concordância verbal',f'O verbo deve concordar em número e pessoa com o sujeito plural “{subj}”.',subj,'Sujeito plural',alt,altsing,'ED')
# concordância nominal
for noun,adj,err,compl,alt,alts in [
('As salas','acessíveis','acessível','foram abertas','As rotas seguras foram mapeadas.','As rotas seguro foram mapeadas.'),
('Os textos','claros','clara','facilitam a leitura','Os avisos legíveis estão no mural.','Os avisos legível estão no mural.'),
('As propostas','revisadas','revisado','foram enviadas','As atividades planejadas foram realizadas.','As atividades planejado foram realizadas.'),
('Os espaços','públicos','pública','receberam melhorias','Os serviços acessíveis receberam usuários.','Os serviços acessível receberam usuários.'),
('As informações','verificadas','verificado','foram divulgadas','As notícias confirmadas foram publicadas.','As notícias confirmado foram publicadas.')]:
    good=f'{noun} {adj} {compl}.';bad=f'{noun} {err} {compl}.'
    G(noun,good,bad,[f'{noun} {err} {compl}, segundo a equipe.',f'{noun} {err} {compl} ontem.'],'Concordância nominal',f'O adjetivo “{adj}” concorda com o substantivo em gênero e número.',adj,'Adjetivo que caracteriza o substantivo',alt,alts,'ED')
# crase
for actor,verb,target,comp,alt,alts in [
('A equipe','dirigiu-se','biblioteca','para organizar os acervos','O estudante foi à secretaria.','O estudante foi a secretaria.'),
('Os alunos','voltaram','escola','depois do encontro','A turma retornou à sala.','A turma retornou a sala.'),
('O projeto','garante acesso','cultura','por meio de oficinas','O material facilita o acesso à informação.','O material facilita o acesso a informação.'),
('A pesquisadora','referiu-se','situação','durante a apresentação','O professor referiu-se à proposta.','O professor referiu-se a proposta.'),
('A proposta','destina recursos','comunidade','para ampliar o atendimento','O programa destinou apoio à instituição.','O programa destinou apoio a instituição.')]:
    good=f'{actor} {verb} à {target} {comp}.';bad=f'{actor} {verb} a {target} {comp}.'
    G(actor+' — '+target,good,bad,[f'{actor} {verb} á {target} {comp}.',f'{actor} {verb} há {target} {comp}.'],'Crase',f'A construção exige a preposição a e o substantivo feminino “{target}” admite artigo definido a: à.','à '+target,'Complemento preposicionado',alt,alts,'CI')
# pontuação — sujeito e predicado
for subject,verb,obj,alt,alts in [
('A equipe de saúde','preparou','materiais informativos','A escola promoveu uma oficina.','A escola, promoveu uma oficina.'),
('Os estudantes do turno da manhã','participaram','da reunião','Os moradores solicitaram melhorias.','Os moradores, solicitaram melhorias.'),
('O programa de leitura','oferece','novas oportunidades','A biblioteca empresta livros.','A biblioteca, empresta livros.'),
('As propostas da comissão','foram','analisadas','As sugestões foram registradas.','As sugestões, foram registradas.'),
('O acesso aos serviços','depende','de condições adequadas','O transporte facilita o deslocamento.','O transporte, facilita o deslocamento.')]:
    good=f'{subject} {verb} {obj}.';bad=f'{subject}, {verb} {obj}.'
    G(subject,good,bad,[f'{subject} {verb}, {obj}.',f'{subject}, {verb}, {obj}.'],'Pontuação sintática','Na ordem direta, sujeito e predicado não são separados por vírgula; também não se separa o verbo de seu complemento.',subject,'Sujeito da oração',alt,alts,'TX')
# regência verbal assistir = ver
for subj,target,adj,alt,alts in [
('Os estudantes','documentário','na biblioteca','A turma assistiu ao filme.','A turma assistiu do filme.'),
('Os participantes','filme','na praça','Os alunos assistiram à palestra.','Os alunos assistiram pela palestra.'),
('As famílias','espetáculo','no teatro','O público assistiu à apresentação.','O público assistiu da apresentação.'),
('Os professores','vídeo','durante a formação','A equipe assistiu ao debate.','A equipe assistiu pelo debate.'),
('Os moradores','debate','no salão comunitário','Os jovens assistiram ao espetáculo.','Os jovens assistiram no espetáculo.')]:
    good=f'{subj} assistiram ao {target} {adj}.';bad=f'{subj} assistiram o {target} {adj}.'
    G(subj+' — '+target,good,bad,[f'{subj} assistiram do {target} {adj}.',f'{subj} assistiram pelo {target} {adj}.'],'Regência verbal','No sentido de ver/presenciar, a regência formal tradicional de assistir pede preposição a.','ao '+target,'Complemento verbal preposicionado',alt,alts,'CU')
# colocação pronominal em oração negativa
for subject,verb,comp,alt,alts in [
('Os candidatos','prepararam','antes da prova','Os alunos não se esqueceram do prazo.','Os alunos não esqueceram-se do prazo.'),
('As equipes','organizaram','para a reunião','Eles não se reuniram ontem.','Eles não reuniram-se ontem.'),
('Os responsáveis','pronunciaram','sobre o edital','A equipe não se manifestou.','A equipe não manifestou-se.'),
('Os estudantes','interessaram','pelo material','Os leitores não se interessaram pela notícia.','Os leitores não interessaram-se pela notícia.'),
('As pessoas','informaram','sobre os horários','Eles não se informaram sobre o evento.','Eles não informaram-se sobre o evento.')]:
    good=f'{subject} não se {verb} {comp}.';bad=f'{subject} não {verb}-se {comp}.'
    G(subject+' — negativo',good,bad,[f'{subject} não se-se {verb} {comp}.',f'{subject} não {verb} se {comp}.'],'Colocação pronominal','A palavra negativa não atrai o pronome átono para antes do verbo: próclise.','se','Pronome átono',alt,alts,'TX')
# pronome relativo com preposição
for noun,verb,comp,alt,alts in [
('O livro','me refiro','está na biblioteca','A atividade a que me refiro foi publicada.','A atividade que me refiro foi publicada.'),
('O projeto','me refiro','foi aprovado','O curso a que me refiro começa hoje.','O curso que me refiro começa hoje.'),
('O texto','me refiro','está no mural','A notícia a que me refiro foi atualizada.','A notícia que me refiro foi atualizada.'),
('O curso','me refiro','é de leitura','O evento a que me refiro ocorreu ontem.','O evento que me refiro ocorreu ontem.'),
('O evento','me refiro','será no domingo','A proposta a que me refiro foi revista.','A proposta que me refiro foi revista.')]:
    good=f'{noun} a que {verb} {comp}.';bad=f'{noun} que {verb} {comp}.'
    G(noun+' — relativo',good,bad,[f'{noun} de que {verb} {comp}.',f'{noun} por que {verb} {comp}.'],'Regência com pronome relativo','Referir-se exige preposição a; ela deve anteceder o relativo que.','a que','Pronome relativo antecedido de preposição',alt,alts,'TX')
assert len(grammar)==35
rules=['Concordância verbal','Concordância nominal','Crase','Pontuação sintática','Regência verbal','Colocação pronominal','Regência com pronome relativo']
roles=['Sujeito plural','Adjetivo que caracteriza o substantivo','Complemento preposicionado','Sujeito da oração','Complemento verbal preposicionado','Pronome átono','Pronome relativo antecedido de preposição']
for i,g in enumerate(grammar):
    stim={'type':'text','title':'Revisão editorial — '+g['subject'],'label':'Trecho fictício em revisão','body':g['bad']}
    def Q(p,c,w,d='Intermediário'):add('grammar',GR,g['axis'],'Questão contextualizada',stim,p,c,w,d)
    Q('Qual versão corrige o problema de norma-padrão do trecho, mantendo o sentido?',tup(g['good'],g['explain']),[tup(x,'A alternativa mantém ou introduz inadequação à regra: '+g['explain']) for x in [g['bad'],*g['errs']]])
    # Choose specific rule from mutually distinct alternatives.
    wrong_rules=[x for x in rules if x!=g['rule'] and not (x.startswith('Regência') and g['rule'].startswith('Regência'))]
    Q('Qual conteúdo gramatical explica principalmente a correção necessária neste contexto?',tup(g['rule'],g['explain']),[tup(x,'Esse conteúdo não é o problema gramatical central do trecho.') for x in rng.sample(wrong_rules,3)],'Básico')
    otherroles=[x for x in ['Advérbio de intensidade','Vocativo','Conjunção adversativa','Numeral cardinal','Interjeição'] if x!=g['role']]
    Q(f'Na versão formal “{g["good"]}”, qual é a função ou classe do segmento “{g["term"]}”?',tup(g['role'],'A análise do segmento deve considerar a função indicada na estrutura da frase.'),[tup(x,'O segmento indicado não exerce essa função nesta construção.') for x in rng.sample(otherroles,3)])
    Q('Qual outro exemplo aplica corretamente a mesma regra?',tup(g['transfer'],'A nova frase observa a regra de '+g['rule'].lower()+'.'),[tup(g['transfer_bad'],'A nova frase repete a inadequação associada à regra.'),tup(g['bad'],'É o exemplo original com o problema não corrigido.'),tup(g['errs'][0],'A construção conserva uma inadequação gramatical.')])
# Gêneros e tipologias: trechos funcionais originais.
genres='''ED|Aviso de biblioteca|A biblioteca fechará às 16h nesta sexta-feira para organização do acervo. O atendimento retorna na segunda-feira.|Aviso|Comunicar alteração de funcionamento|Mural ou canal institucional|Expositiva
TE|Manual de verificação|Antes de compartilhar, identifique a fonte. Compare a informação com outras referências. Registre a data da consulta.|Manual de instruções|Orientar uma sequência de ações|Guia de uso ou página de instruções|Injuntiva
MA|Carta à prefeitura|Solicitamos a instalação de pontos de descarte seletivo no bairro, pois o volume de resíduos misturados tem aumentado.|Carta de solicitação|Solicitar uma providência ao destinatário|Comunicação dirigida a uma instituição|Argumentativa
CU|Crônica da praça|Hoje sentei na praça e ouvi um vendedor cantar. Por um instante, parecia que a cidade tinha desacelerado.|Crônica|Refletir sobre uma experiência cotidiana|Coluna literária ou coletânea|Narrativa
ED|Editoração escolar|A leitura precisa ser parte da rotina escolar, não apenas de datas comemorativas. Investir em acervo e mediação amplia oportunidades de aprendizagem.|Editorial|Defender uma posição institucional|Seção opinativa de periódico|Argumentativa
CI|Notícia de consulta|A prefeitura abriu nesta terça-feira uma consulta pública sobre a praça central. As contribuições poderão ser entregues até sexta-feira.|Notícia|Informar sobre um acontecimento|Portal jornalístico|Expositiva
TR|Anúncio de oficina|Inscreva-se para a oficina gratuita de organização profissional. Vagas limitadas!|Anúncio|Promover uma atividade e incentivar adesão|Material de divulgação|Injuntiva
SA|Cartilha de atendimento|Para encontrar o setor correto, consulte a sinalização da recepção e procure a equipe de orientação em caso de dúvida.|Cartilha|Orientar o público sobre procedimentos|Material educativo de serviço|Injuntiva
CU|Resenha literária|O romance apresenta uma narrativa econômica e personagens complexos, embora alguns conflitos sejam desenvolvidos de forma apressada.|Resenha|Apresentar e avaliar uma obra|Seção de cultura ou crítica|Argumentativa
MA|Relato de campo|Visitamos o córrego em três dias diferentes. Observamos resíduos em dois pontos e registramos as condições do local.|Relato de experiência|Registrar uma experiência observada|Relatório ou diário de campo|Narrativa
CI|Ata de reunião|A reunião foi iniciada às 14h. Após discussão, os presentes aprovaram a criação de uma comissão responsável pelas propostas.|Ata|Registrar decisões de uma reunião|Arquivo institucional|Expositiva
TE|Mensagem de atendimento|Bom dia! Sua solicitação foi recebida. Acompanhe o protocolo na página de atendimento.|Mensagem institucional|Confirmar recebimento de uma solicitação|Canal de atendimento|Expositiva
ED|Plano de aula|Objetivo: identificar tese e argumentos. Atividade: leitura em duplas, discussão e reescrita. Avaliação: registro individual.|Plano de aula|Planejar ações pedagógicas|Documento de planejamento docente|Injuntiva
CU|Poema|Folha branca, luz dourada / sobre a mesa silenciosa; / no vidro, a tarde demorada / feito uma cor luminosa.|Poema|Explorar expressividade e ritmo da linguagem|Livro ou espaço literário|Descritiva
TR|Currículo|Formação: ensino médio completo. Experiência: atendimento ao público. Competências: comunicação e organização.|Currículo profissional|Apresentar formação e experiência|Processo de seleção|Expositiva
MA|Verbete|Compostagem: processo de transformação controlada de resíduos orgânicos em material rico em matéria orgânica.|Verbete|Definir um conceito|Dicionário ou enciclopédia|Expositiva
TE|Entrevista|Pergunta: qual é o maior desafio do projeto? Resposta: oferecer acesso às ferramentas sem abrir mão da avaliação crítica.|Entrevista|Apresentar informações por perguntas e respostas|Veículo jornalístico ou educativo|Expositiva
CI|Artigo de opinião|A participação cidadã depende de canais acessíveis. Uma consulta exclusivamente digital pode excluir pessoas sem internet.|Artigo de opinião|Defender um ponto de vista pessoal|Seção de opinião|Argumentativa
ED|Resumo acadêmico|Este estudo descreve uma oficina de leitura. Foram analisados registros de participação e dificuldades relatadas pelos estudantes.|Resumo acadêmico|Sintetizar objetivo e procedimento de um estudo|Evento ou publicação acadêmica|Expositiva
CU|Convite cultural|Você é nosso convidado para a exposição de fotografias da comunidade. Entrada gratuita, domingo, das 9h às 12h.|Convite|Convidar para um evento|Cartaz, mensagem ou convite impresso|Injuntiva
TR|Regulamento de inscrição|O candidato deverá preencher o formulário e anexar os documentos solicitados dentro do prazo indicado.|Regulamento|Estabelecer requisitos e procedimentos|Documento oficial de seleção|Injuntiva
MA|Descrição de espaço|A praça apresenta árvores altas, bancos de madeira e canteiros de flores distribuídos ao longo do caminho.|Descrição de ambiente|Caracterizar um espaço|Guia ou descrição de local|Descritiva'''.splitlines()
assert len(genres)==22
genre_records=[x.split('|') for x in genres]
alltypes=['Narrativa','Descritiva','Expositiva','Argumentativa','Injuntiva']
for i,(ax,title,body,genre,purpose,circ,typ) in enumerate(genre_records):
    stim={'type':'text','title':title,'label':'Texto original de circulação social','body':body}
    def GG(p,c,w,t=GE,d='Intermediário'):add('genre',t,ax,'Texto de circulação social',stim,p,c,w,d)
    others=[x for x in genre_records if x[3]!=genre and x[5]!=circ and x[6]!=typ]
    # Select distinct, unambiguous genre/purpose/circulation distractors from different contexts.
    sample=rng.sample(others,3)
    GG('Qual gênero melhor caracteriza o texto apresentado?',tup(genre,f'O texto utiliza a estrutura e a finalidade comunicativa de {genre.lower()}.'),[tup(x[3],f'Esse gênero tem finalidade diferente: {x[4].lower()}.') for x in sample],d='Básico')
    GG('Qual é a finalidade comunicativa predominante?',tup(purpose,'A finalidade é confirmada pelo conteúdo e pela organização do texto.'),[tup(x[4],'Essa finalidade pertence a outro contexto e não corresponde ao propósito predominante.') for x in sample])
    GG('Em qual situação de circulação esse texto seria mais apropriado?',tup(circ,'Esse contexto corresponde à função social do gênero.'),[tup(x[5],'Esse contexto está associado a outra finalidade comunicativa.') for x in sample])
    GG('Qual tipologia textual predomina no trecho?',tup(typ,f'O modo de organização predominante é {typ.lower()}, coerente com a finalidade do texto.'),[tup(x,'Essa tipologia não predomina na organização do trecho apresentado.') for x in rng.sample([x for x in alltypes if x!=typ],3)])
# Variação e funções da linguagem: situações reais simuladas, com registro e intenção.
variation='''ED|Conversa entre colegas|— E aí, cê tá me ouvindo?|Coloquial|Verificar o contato com um colega|Fática|Você consegue me ouvir?|A forma coloquial é adequada à conversa; na escrita formal, pode-se ajustar o registro.
TE|Aviso de segurança|Por favor, confirme a origem da mensagem antes de clicar no link.|Formal|Orientar uma ação do interlocutor|Conativa|Verifique a procedência da mensagem antes de acessar o link.|A escolha de registro atende à finalidade de orientar, sem desqualificar outras variedades.
CU|Opinião pessoal|Nossa, adorei a apresentação!|Coloquial|Expressar uma reação pessoal|Emotiva|Gostei muito da apresentação.|A expressão afetiva é legítima; a reformulação modifica o grau de formalidade.
CI|Atendimento público|Informamos que as inscrições estarão abertas até sexta-feira.|Formal|Transmitir uma informação sobre o prazo|Referencial|As inscrições permanecerão abertas até sexta-feira.|O registro institucional busca precisão e clareza.
ED|Reflexão sobre palavras|A palavra “tese” designa o posicionamento central defendido no texto.|Formal|Explicar o significado de um termo da linguagem|Metalinguística|O termo “tese” refere-se à posição central sustentada no texto.|A própria linguagem torna-se objeto da explicação.
CU|Versos cotidianos|A tarde bordava luz sobre as casas.|Literário|Criar um efeito expressivo com a forma da mensagem|Poética|A luz da tarde iluminava as casas de modo delicado.|O uso figurado produz efeito estético e é adequado ao contexto literário.
TR|Mensagem para amigo|Tô saindo do trampo agora.|Coloquial|Informar uma situação cotidiana a um conhecido|Referencial|Estou saindo do trabalho agora.|A reformulação adapta marcas informais a uma situação formal, sem estigmatizar o falante.
SA|Orientação ao usuário|Procure a recepção para obter informações sobre o atendimento.|Formal|Orientar o destinatário|Conativa|Dirija-se à recepção para informar-se sobre o atendimento.|O contexto institucional exige instruções claras e acessíveis.
TE|Abrir chamada|Alô, está me ouvindo?|Coloquial|Verificar se o canal de comunicação está funcionando|Fática|Você consegue me ouvir?|A função é verificar o contato, não apresentar conteúdo técnico.
CU|Declaração de alegria|Fiquei tão feliz com o reencontro!|Coloquial|Expressar sentimentos do enunciador|Emotiva|Senti muita alegria com o reencontro.|A expressão subjetiva é apropriada em contextos pessoais.
ED|Explicação gramatical|Conectivos são elementos que estabelecem relações de sentido entre partes de um texto.|Formal|Explicar conceito relativo à linguagem|Metalinguística|Os conectivos articulam relações semânticas no texto.|A linguagem explica recursos da própria linguagem.
MA|Informação ambiental|A coleta seletiva ocorrerá no sábado, nas ruas indicadas.|Formal|Informar data e local de serviço|Referencial|O serviço de coleta seletiva será realizado no sábado, nas vias indicadas.|O texto privilegia informação verificável e objetiva.
CI|Convite a uma consulta|Participe da consulta pública e envie suas sugestões.|Formal|Persuadir o destinatário a participar|Conativa|Contribua com sugestões para a consulta pública.|A intenção comunicativa é incentivar uma ação.
CU|Descrição lírica|O silêncio costurou estrelas na noite.|Literário|Produzir efeito estético pela linguagem figurada|Poética|A noite silenciosa parecia reunir muitas estrelas.|A função poética destaca a forma da mensagem.
TR|Contato entre colegas|Oi, tudo bem? Tá por aí?|Coloquial|Iniciar e manter o contato com o interlocutor|Fática|Olá, tudo bem? Você está disponível?|O uso informal se ajusta à relação de proximidade.
ED|Mensagem de estudante|Eu fiquei orgulhoso da minha reescrita!|Coloquial|Expressar sentimento sobre a própria produção|Emotiva|Senti orgulho da versão reescrita.|A finalidade predominante é a expressão de emoção.
TE|Definição de semântica|Semântica é a área dos estudos linguísticos que investiga os sentidos.|Formal|Definir um termo relacionado à linguagem|Metalinguística|A semântica corresponde ao estudo dos significados.|A definição usa a linguagem para falar da própria linguagem.
CI|Notícia de reunião|A reunião comunitária ocorrerá no domingo às 10h.|Formal|Transmitir informações objetivas de data e hora|Referencial|O encontro comunitário será realizado domingo, às 10h.|A adequação do registro busca informar o leitor com clareza.'''.splitlines()
assert len(variation)==18
functions={'Referencial':'Transmissão de informações sobre o contexto.','Emotiva':'Expressão de sentimentos ou atitudes do enunciador.','Conativa':'Orientação ou influência sobre o destinatário.','Fática':'Estabelecimento, verificação ou manutenção do contato.','Metalinguística':'Uso da linguagem para explicar a própria linguagem.','Poética':'Valorização da forma expressiva da mensagem.'}
for i,line in enumerate(variation):
    ax,title,body,reg,intent,fn,rewrite,explain=line.split('|');stim={'type':'text','title':title,'label':'Situação comunicativa original','body':body}
    def V(p,c,w,d='Intermediário'):add('variation',VA,ax,'Diálogo',stim,p,c,w,d)
    V('Qual registro linguístico é predominante nesta situação?',tup(reg,explain),[tup(x,'Esse registro não caracteriza predominantemente o enunciado apresentado.') for x in ['Formal','Coloquial','Literário','Técnico-científico especializado'] if x!=reg][:3],'Básico')
    V('Qual intenção comunicativa predomina?',tup(intent,'A intenção é inferida a partir do conteúdo e da situação comunicativa.'),[tup(x,'Essa intenção não corresponde ao propósito predominante do enunciado.') for x in rng.sample([v.split('|')[4] for v in variation if v.split('|')[5]!=fn],3)])
    V('Qual função da linguagem tem maior destaque?',tup(fn,functions[fn]),[tup(x,functions[x]+' Não é a função predominante aqui.') for x in rng.sample([x for x in functions if x!=fn],3)],'Básico')
    V('Qual reformulação conserva o sentido e demonstra adequação de registro?',tup(rewrite,explain),[tup('O falante não tem direito a usar a língua dessa maneira.','Julga o falante em vez de preservar o sentido; constitui preconceito linguístico.'),tup('Qualquer variedade diferente da escrita formal deve ser eliminada.','Desconsidera a diversidade e a adequação das variedades.'),tup('O enunciado não comunica nenhuma informação ou intenção.','A frase possui intenção comunicativa identificável.')])
# Ajuste final: comparação entre movimentos literários em contexto, sem atribuição a autor existente.
add('literary',LI,'CU','Trecho literário',{'type':'text','title':'Duas vozes literárias','label':'Trechos originais inspirados em procedimentos literários','body':'Texto I: “Minha alma sonhava com horizontes impossíveis, longe do mundo comum.” Texto II: “O funcionário cumprimentou o chefe com um sorriso calculado; precisava conservar o cargo.”'},'Qual contraste entre procedimentos de escrita é reconhecível nos dois fragmentos?',tup('O primeiro privilegia idealização subjetiva; o segundo observa criticamente uma relação social.','Os fragmentos ilustram traços frequentemente associados ao Romantismo e ao Realismo, sem reproduzir obras desses movimentos.'),[tup('Ambos são manuais de instruções técnicas.','Não há sequência de comandos ou orientações.'),tup('O primeiro é objetivo e documental, e o segundo é uma descrição da natureza idealizada.','Os procedimentos identificáveis são diferentes desses.'),tup('A única diferença é a presença de sinais de pontuação.','O contraste relevante é temático e estilístico.')],'Avançado')
# Intertextualidade: 10 pares originais, com relações específicas entre textos.
questions=[q for q in questions if not (q['slug'] in {f'bv-ampliado-{i*8+8:04}' for i in range(20)} )]
inter='''ED|Leitura como viagem|Texto I: “Cada livro é uma viagem.” Texto II: “Para viajar pela leitura, a biblioteca precisa estar ao alcance de todos.”|Retoma a metáfora da viagem e a aplica à democratização da leitura.
MA|Água e consumo|Texto I: “Cada gota conta.” Texto II: “Quando a torneira pinga, cada gota conta duas vezes: na conta e no ambiente.”|Reelabora um slogan, introduzindo jogo de sentidos entre custo e importância.
TE|Mensagem e fonte|Texto I: “Nem tudo o que reluz é ouro.” Texto II: “Nem tudo o que viraliza é verdade.”|Parafraseia o provérbio para alertar sobre credibilidade de notícias.
CI|Participação|Texto I: “Uma andorinha só não faz verão.” Texto II: “Uma voz sozinha não faz uma consulta pública: é preciso ouvir a comunidade.”|Retoma a ideia de esforço coletivo aplicando-a à participação cidadã.
CU|Memória|Texto I: “As palavras voam, os escritos permanecem.” Texto II: “As vozes gravadas também permanecem quando uma comunidade preserva suas histórias.”|Dialoga com o provérbio, ampliando a noção de registro duradouro.
TR|Tempo|Texto I: “Tempo é dinheiro.” Texto II: “Tempo também é descanso, convivência e aprendizado.”|Problematiza o slogan ao propor outras dimensões do tempo.
SA|Cuidado|Texto I: “Prevenir é melhor que remediar.” Texto II: “Prevenir exige não apenas informação, mas condições para praticá-la.”|Retoma a máxima e acrescenta a necessidade de condições concretas.
ED|Aprender|Texto I: “A prática leva ao aperfeiçoamento.” Texto II: “A prática acompanhada de feedback favorece o aperfeiçoamento da escrita.”|Especifica uma máxima geral no contexto da reescrita orientada.
MA|Sombra|Texto I: “Plante hoje para colher amanhã.” Texto II: “Plante árvores hoje para encontrar sombra amanhã.”|Concretiza a expressão figurada em uma ação ambiental.
CI|Acessibilidade|Texto I: “Portas abertas para todos.” Texto II: “Portas abertas só incluem de fato quando todos podem atravessá-las.”|Questiona a metáfora de abertura institucional e cobra condições reais de acesso.'''.splitlines()
for line in inter:
    ax,title,body,correct=line.split('|')
    add('intertext',SEM,ax,'Texto de circulação social',{'type':'text','title':title,'label':'Par de textos originais para análise de intertextualidade','body':body},'Qual relação de intertextualidade ocorre entre o Texto I e o Texto II?',tup(correct,'A segunda formulação dialoga com a primeira, modificando ou especificando seu sentido em outro contexto.'),[tup('O segundo texto não mantém relação de sentido com o primeiro.','Há retomada verbal ou conceitual identificável.'),tup('O segundo texto transcreve integralmente o primeiro, sem criar novo sentido.','A segunda formulação acrescenta, questiona ou desloca a ideia original.'),tup('O segundo texto é um gabarito objetivo com dados estatísticos.','O procedimento é discursivo, não estatístico.')],'Intermediário')
movements='''A natureza idealizada|Uma voz poética exalta uma paisagem perfeita e a transforma em espelho da saudade.|Romantismo|Realismo|Naturalismo|Parnasianismo|A idealização subjetiva e a valorização dos sentimentos são traços associados ao Romantismo.
Retrato das aparências|O narrador revela que um personagem finge altruísmo para obter prestígio social.|Realismo|Trovadorismo|Arcadismo|Parnasianismo|A investigação crítica das motivações e das convenções sociais é típica do Realismo.
Determinantes sociais|O narrador destaca como ambiente, hereditariedade e condições materiais influenciam ações de personagens.|Naturalismo|Arcadismo|Simbolismo|Trovadorismo|A ênfase em determinantes biológicos e sociais é característica naturalista.
Equilíbrio pastoral|O poeta busca simplicidade, serenidade no campo e referências à tradição clássica.|Arcadismo|Barroco|Realismo|Modernismo|O ideal de vida simples e os modelos clássicos são traços do Arcadismo.
Contrastes de consciência|O texto enfatiza oposições entre matéria e espírito, culpa e perdão, com jogos argumentativos.|Barroco|Parnasianismo|Realismo|Arcadismo|A tensão entre opostos e a elaboração retórica são associadas ao Barroco.
Forma escultural|O poema privilegia rigor métrico, elaboração formal e descrição precisa de um objeto.|Parnasianismo|Naturalismo|Romantismo|Trovadorismo|A valorização do trabalho formal e do acabamento do verso é parnasiana.
Sugestão musical|O poema emprega musicalidade, imagens vagas e sensações que sugerem um estado interior.|Simbolismo|Realismo|Naturalismo|Arcadismo|O Simbolismo explora musicalidade, sugestão e interioridade.
Ruptura da tradição|O texto usa linguagem cotidiana, humor e experimentação para desafiar convenções literárias.|Modernismo|Parnasianismo|Arcadismo|Trovadorismo|A ruptura formal e a aproximação da fala cotidiana são procedimentos modernistas.
Voz medieval|Uma composição lírica é construída para canto, com tema amoroso e convenções da lírica medieval.|Trovadorismo|Modernismo|Naturalismo|Realismo|A poesia trovadoresca medieval estava associada à música e a formas de cantiga.
Reflexão sobre a própria escrita|O eu lírico expõe o processo de escolher palavras e construir versos.|Metalinguagem|Onomatopeia|Hipérbole|Eufemismo|A linguagem é utilizada para refletir sobre sua própria construção.'''.splitlines()
for line in movements:
    title,text,correct,*rest=line.split('|');*wrong,why=rest
    add('literary-history',LI,'CU','Trecho literário',{'type':'text','title':title,'label':'Descrição didática de procedimento literário','body':text},'Qual alternativa identifica o movimento ou procedimento literário descrito?',tup(correct,why),[tup(x,'Essa alternativa não corresponde ao conjunto de características descrito no texto.') for x in wrong],'Avançado')
for i,q in enumerate(questions):q['slug']=f'bv-ampliado-{i+1:04}'
assert len(questions)==961,len(questions)
# Structural and near-exact duplication audit; all choices have full individual explanations.
keys=set()
for q in questions:
    assert len(q['options'])==len(q['explanations'])==4
    assert all(len(s.strip())>=8 for s in q['explanations'])
    assert q['correct_index'] in range(4)
    assert len(q['prompt'])>=15
    key=json.dumps([q['stimulus'],q['prompt'],sorted(q['options'])],ensure_ascii=False,sort_keys=True)
    h=hashlib.sha256(key.encode()).hexdigest()
    assert h not in keys,q
    keys.add(h)
def lit_sql(v):return "'"+str(v).replace("'","''")+"'"
def jb(v):return lit_sql(json.dumps(v,ensure_ascii=False,separators=(',',':')))+'::jsonb'
def row(q):
    cols=[lit_sql(q[x]) for x in ['slug','topic','axis','format','difficulty','board']]+[str(q['exam_year']),lit_sql(q['origin']),lit_sql(q['prompt']),jb(q['stimulus']),jb(q['options']),str(q['correct_index']),jb(q['explanations']),'true']
    return '('+','.join(cols)+')'
# Chunks keep each migration below the connector's size limit.
for k in range(0,len(questions),100):
    out='insert into private.bv_question_bank(slug,topic,axis,format,difficulty,board,exam_year,origin,prompt,stimulus,options,correct_index,explanations,published) values\n'+',\n'.join(row(q) for q in questions[k:k+100])+'\non conflict(slug) do nothing;\n'
    (R/f'bank-seed-{k//100+1:02}.sql').write_text(out)
(R/'bank-audit.json').write_text(json.dumps({'additional':len(questions),'distinct':len(keys),'topic':dict(collections.Counter(q['topic'] for q in questions)),'format':dict(collections.Counter(q['format'] for q in questions)),'axis':dict(collections.Counter(q['axis'] for q in questions))},ensure_ascii=False,indent=2))
print((R/'bank-audit.json').read_text())

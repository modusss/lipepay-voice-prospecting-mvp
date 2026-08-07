# Plataforma de Operações Conversacionais

## Arquitetura do Produto e Roadmap

| Campo | Valor |
| --- | --- |
| Status | Visão de longo prazo; subordinada ao roadmap executável do MVP |
| Última atualização | 2 de agosto de 2026 |
| Estágio | Fundação e lado LPVoz da integração clínica prontos; integração ponta a ponta e piloto ainda não executados |
| Estratégia | Crescimento orgânico, API-first e orientado a casos de uso reais |
| Aplicação principal | Ruby on Rails |
| Gateway de voz | Evolução do serviço Node.js/TypeScript existente |

Este documento registra a visão de produto e a arquitetura de longo prazo da
Plataforma de Operações Conversacionais. A ordem de implementação, os recursos
congelados e os gates de validação são definidos pelo
[`MVP_EXECUTION_ROADMAP.md`](MVP_EXECUTION_ROADMAP.md), que tem precedência em
caso de conflito de sequência ou escopo.

Mudanças relevantes de direção devem atualizar este documento ou ser
registradas em uma Architecture Decision Record (ADR) vinculada a ele.

> **Decisão vigente:** LPVoz separado, com primeiro corte vertical no
> `clinic_management`; ligação individual durável antes de cadências,
> campanhas, WhatsApp próprio ou canvas. Consulte a
> [ADR 0003](adr/0003-lpvoz-separate-clinical-vertical-slice.md).

---

## 1. Resumo executivo

O projeto nasce do MVP atual de chamadas com Twilio, OpenAI Realtime e
ElevenLabs. O objetivo é transformá-lo gradualmente em uma plataforma capaz de:

- criar e versionar agentes conversacionais;
- executar ligações individuais e campanhas;
- automatizar tarefas por API;
- realizar prospecção e relacionamento com clientes;
- atender casos controlados de comunicação com pacientes;
- combinar ligações, WhatsApp escrito e mensagens de voz;
- classificar resultados e coletar dados estruturados;
- integrar-se ao sistema próprio da LipePay e a sistemas de terceiros;
- medir custos, qualidade, conversão, latência e falhas;
- crescer futuramente para um produto multiempresa.

A decisão arquitetural central é:

> Ruby on Rails será o produto, o sistema oficial de registro e o orquestrador.
> O serviço Node.js existente permanecerá como gateway especializado de áudio
> em tempo real.

Essa separação preserva o investimento já feito no streaming de voz e permite
que a maior parte da evolução aconteça em Rails, tecnologia de maior domínio da
equipe.

O projeto não começará como uma reprodução integral das plataformas usadas
como referência. O primeiro objetivo é entregar um fluxo pequeno, completo,
auditável e confiável:

1. receber do LPÓticas uma operação clínica individual e idempotente;
2. realizar a ligação usando uma versão publicada de um agente;
3. persistir tentativas e eventos sem depender da memória do gateway;
4. classificar a conversa e coletar somente informações autorizadas;
5. devolver o resultado ao agendamento correto no LPÓticas;
6. solicitar fallback de WhatsApp ou handoff humano quando aplicável;
7. medir custo, qualidade e comparecimento antes de expandir o produto.

---

## 2. Razão do projeto

### 2.1 Problema

As operações atuais dependem de ferramentas distintas para telefonia,
inteligência artificial, WhatsApp, planilhas, acompanhamento de leads e
integração com sistemas internos. Essa fragmentação dificulta:

- executar campanhas com regras consistentes;
- acompanhar cada tentativa de contato;
- comparar provedores de voz e modelos de IA;
- saber quanto cada contato e campanha custam;
- reutilizar agentes em diferentes canais;
- coletar resultados de forma estruturada;
- impedir contatos duplicados ou indevidos;
- integrar a operação ao sistema principal;
- garantir auditoria, consentimento e exclusão;
- evoluir de testes individuais para uma operação controlada.

### 2.2 Oportunidade

Uma plataforma própria oferece:

- controle direto sobre o fluxo operacional;
- integração nativa com produtos e dados da LipePay;
- possibilidade de experimentar provedores diferentes;
- redução da dependência de um único fornecedor;
- criação de uma API reutilizável;
- construção gradual de propriedade intelectual;
- possibilidade futura de oferecer a solução para outras empresas.

### 2.3 Por que Rails

Rails é adequado porque o núcleo do problema é transacional e operacional:

- usuários, organizações e permissões;
- contatos e consentimentos;
- versões de agentes;
- campanhas e agendamentos;
- filas e tarefas;
- webhooks e integrações;
- dashboards e relatórios;
- APIs e auditoria.

Rails permite desenvolver esse núcleo como um monólito modular, com baixo custo
operacional e sem antecipar microserviços. Active Job e Solid Queue atendem à
primeira fase de processamento assíncrono e agendamento sem tornar Redis uma
dependência obrigatória.

### 2.4 Por que preservar o gateway Node

O gateway atual já lida com partes sensíveis à latência:

- WebSockets;
- Twilio Media Streams;
- codecs telefônicos;
- áudio bidirecional;
- OpenAI Realtime;
- ElevenLabs Agent;
- interrupções e detecção de fala.

Reescrever esse transporte em Ruby no início aumentaria o risco sem gerar valor
direto para o usuário. O gateway deve se tornar um serviço interno, pequeno e
sem estado durável, consumido pelo Rails.

---

## 3. Visão do produto

### 3.1 Visão

Permitir que uma organização configure agentes, contatos e regras de
comunicação para executar conversas úteis, consentidas, mensuráveis e
integráveis por voz e WhatsApp.

### 3.2 Usuários iniciais

- operador que cria contatos e campanhas;
- gestor que acompanha resultados e custos;
- especialista que configura o agente;
- atendente humano que recebe transferências;
- desenvolvedor que integra outro sistema pela API;
- administrador que gerencia conexões, números e permissões.

### 3.3 Objetivos

- validar um fluxo real de ponta a ponta;
- reduzir trabalho manual repetitivo;
- melhorar velocidade e consistência do contato;
- registrar cada decisão e interação;
- produzir dados estruturados utilizáveis pelo sistema principal;
- permitir substituição controlada de fornecedores;
- oferecer integração por API desde cedo;
- preparar multi-tenancy sem construir antecipadamente billing e white-label.

### 3.4 Não objetivos iniciais

- substituir um CRM completo;
- construir um prontuário médico;
- realizar diagnóstico, prescrição ou orientação clínica;
- criar um editor visual de fluxos na primeira versão;
- oferecer billing para clientes externos;
- suportar todos os provedores possíveis;
- oferecer chamadas de voz ao vivo pelo WhatsApp;
- usar microserviços para todos os módulos;
- automatizar campanhas sem consentimento, base legal ou limites operacionais;
- gravar todas as chamadas por padrão.

---

## 4. Princípios orientadores

### 4.1 Crescimento por uso comprovado

Cada marco deve resolver um problema operacional completo. Recursos visuais ou
abstrações gerais só devem ser construídos depois que o comportamento
subjacente tiver sido validado em uso real.

### 4.2 Monólito modular primeiro

Rails concentra domínio, interface, API e orquestração. Serviços separados só
existem quando há motivo técnico concreto, como o gateway de áudio.

### 4.3 API-first, não API-only

Tudo que a interface executa deve corresponder a uma operação clara de domínio.
A API externa reutiliza essas operações, mas não precisa expor detalhes
internos.

### 4.4 Provedores são adaptadores

Twilio, OpenAI, ElevenLabs e WhatsApp não devem definir o modelo de dados
principal. Identificadores e eventos externos são armazenados, mas o sistema
usa estados e contratos próprios.

### 4.5 Segurança e consentimento por padrão

Bloqueios, opt-out, janelas de contato, auditoria e isolamento de dados fazem
parte do fluxo normal. Não são complementos posteriores.

### 4.6 Versões publicadas são imutáveis

Campanhas referenciam uma versão publicada do agente. Alterações em rascunho
não modificam execuções em andamento.

### 4.7 Toda operação externa deve ser idempotente

Retentativas de jobs e webhooks não podem criar chamadas, mensagens, contatos
ou cobranças duplicadas.

### 4.8 Métricas devem representar fatos

O sistema preserva eventos recebidos e diferencia:

- chamada criada;
- telefone tocando;
- canal atendido;
- áudio transferido;
- conversa útil;
- resultado classificado.

Um status `completed` do provedor não deve ser interpretado automaticamente
como conversa com uma pessoa.

---

## 5. Primeiro caso de uso

### 5.1 Cenário

Confirmação e recuperação de comparecimento para agendamentos elegíveis do
`clinic_management`:

1. o LPÓticas valida telefone, finalidade, horário e bloqueios;
2. cria uma operação individual no LPVoz com chave de idempotência;
3. o LPVoz usa uma versão publicada do agente para realizar a ligação;
4. tentativas e eventos são persistidos e normalizados;
5. a pessoa atendida é classificada sem confundir status técnico com resultado;
6. confirmação, reagendamento, pessoa errada e handoff são devolvidos ao
   LPÓticas;
7. quando a cadência solicitar fallback, o LPÓticas envia o WhatsApp pelo canal
   clínico já existente;
8. o resultado posterior de comparecimento é correlacionado para medir o piloto.

### 5.2 Limites

- um workspace e uma instalação LPÓticas;
- um número de origem;
- um agente publicado;
- operações individuais, sem campanha ativa;
- coorte pequena, autorizada e monitorada;
- no máximo duas tentativas de ligação;
- uma solicitação de fallback executada pelo LPÓticas;
- contexto mínimo de identificação e agenda, sem prontuário ou diagnóstico;
- gravação desativada por padrão;
- revisão manual dos resultados.

### 5.3 Critérios de sucesso

- nenhuma ligação duplicada;
- reagendamento, cancelamento ou opt-out interrompe novas tentativas;
- cada tentativa possui estado e custo rastreáveis;
- classificações e dados coletados são consultáveis;
- callbacks podem ser reprocessados;
- falhas têm explicação operacional;
- o LPÓticas consegue criar uma operação e receber o resultado correto;
- eventos repetidos ou fora de ordem não duplicam efeitos nem fazem o estado
  regredir;
- não há credenciais de provedores no navegador;
- toda interação pode ser auditada.

---

## 6. Arquitetura de alto nível

```mermaid
flowchart LR
    Operator["Operador"] --> Rails["Rails Platform"]
    External["Sistema externo"] --> Api["API v1"]
    Api --> Rails
    Rails --> Postgres["PostgreSQL"]
    Rails --> Queue["Solid Queue"]
    Rails --> Storage["Object Storage"]
    Queue --> Orchestrator["Orquestrador"]
    Orchestrator --> Gateway["Voice Gateway Node"]
    Gateway --> Twilio["Twilio Voice"]
    Gateway --> OpenAI["OpenAI Realtime"]
    Gateway --> Eleven["ElevenLabs"]
    Orchestrator --> WhatsApp["WhatsApp Adapter"]
    Twilio --> VoiceEvents["Webhooks de voz"]
    OpenAI --> VoiceEvents
    Eleven --> VoiceEvents
    WhatsApp --> MessageEvents["Webhooks de mensagem"]
    VoiceEvents --> Rails
    MessageEvents --> Rails
    Rails --> Webhooks["Webhooks externos"]
```

### 6.1 Plano de controle

Responsabilidade do Rails:

- autenticação e autorização;
- workspaces e usuários;
- contatos e consentimentos;
- agentes e versões;
- campanhas e cadências;
- agendamento e concorrência;
- tarefas e API pública;
- persistência dos eventos;
- relatórios e custos;
- WhatsApp;
- armazenamento e retenção;
- auditoria;
- publicação de webhooks externos.

### 6.2 Plano de mídia

Responsabilidade do gateway Node:

- criar e encerrar sessões de voz;
- manter WebSockets de baixa latência;
- transportar áudio;
- normalizar formatos e codecs;
- conectar aos provedores de IA;
- emitir eventos técnicos;
- medir latência do caminho de áudio;
- aplicar timeouts de segurança;
- nunca se tornar a fonte durável de dados de negócio.

### 6.3 Regra de dependência

O Rails pode iniciar operações no gateway. O gateway não consulta diretamente
as tabelas do Rails. Contexto necessário deve ser enviado por contrato, usando
um snapshot da versão publicada do agente.

### 6.4 Organização proposta do repositório

```text
/
├── apps/
│   └── (removido)                # LPvoz Platform agora em repo separado (modusss/LPvoz)
├── services/
│   └── voice_gateway/            # TypeScript atual
├── contracts/
│   ├── internal-api.openapi.yml
│   ├── public-api.openapi.yml
│   └── events/
├── docs/
│   ├── PRODUCT_ARCHITECTURE_ROADMAP.md
│   └── adr/
└── README.md
```

A reorganização física não precisa ser a primeira alteração. Ela deve ocorrer
quando o Rails for criado, preservando o histórico e uma versão executável do
MVP atual.

---

## 7. Stack inicial

### 7.1 Aplicação

- Ruby on Rails 8;
- PostgreSQL;
- Hotwire, Turbo e Stimulus;
- CSS próprio ou Tailwind CSS;
- Active Job;
- Solid Queue;
- Active Storage;
- armazenamento S3 compatível;
- autenticação com solução consolidada;
- Pundit para políticas de acesso;
- Active Record Encryption;
- OpenAPI;
- testes com Minitest ou RSpec, escolhendo apenas um padrão.

### 7.2 Gateway

- Node.js LTS;
- TypeScript;
- Express ou servidor HTTP equivalente;
- biblioteca `ws`;
- SDK Twilio;
- APIs oficiais de OpenAI e ElevenLabs;
- validação de contratos;
- logs estruturados;
- testes de contrato e integração.

### 7.3 Infraestrutura inicial

- processo Rails web;
- processo Rails worker;
- processo voice gateway;
- PostgreSQL;
- object storage;
- proxy HTTPS;
- gerenciador de segredos;
- monitoramento de erros;
- métricas e logs centralizados.

Redis só deve ser adicionado quando houver uma necessidade comprovada, como
Action Cable em escala ou rate limiting distribuído.

---

## 8. Multi-tenancy

### 8.1 Estratégia

O produto começa com um workspace, mas as tabelas de negócio já recebem
`workspace_id`.

Entidades fundamentais:

- `Workspace`;
- `User`;
- `Membership`;
- `Role`;
- `ProviderConnection`;
- `ApiKey`;
- `WebhookEndpoint`;
- `AuditEvent`.

### 8.2 Regras

- toda consulta operacional deve ser escopada pelo workspace;
- IDs públicos devem ser opacos;
- credenciais pertencem ao workspace;
- números e canais pertencem ao workspace;
- uma chave de API possui escopos explícitos;
- jobs carregam o workspace como parte do contexto;
- webhooks externos nunca aceitam um `workspace_id` informado livremente;
- testes devem cobrir acesso cruzado entre workspaces.

### 8.3 O que fica para depois

- cobrança;
- planos;
- limites comerciais;
- white-label;
- domínio personalizado;
- onboarding autônomo;
- marketplace.

---

## 9. Modelo de domínio

### 9.1 Identidade e acesso

| Entidade | Responsabilidade |
| --- | --- |
| `Workspace` | Fronteira de dados e configuração |
| `User` | Identidade humana |
| `Membership` | Relação entre usuário e workspace |
| `Role` | Permissões administrativas e operacionais |
| `ApiKey` | Acesso programável com escopos |
| `AuditEvent` | Histórico de alterações e ações sensíveis |

### 9.2 Conexões e canais

| Entidade | Responsabilidade |
| --- | --- |
| `ProviderConnection` | Credenciais e configuração de um provedor |
| `PhoneNumber` | Número de voz ou WhatsApp |
| `ChannelEndpoint` | Endereço utilizável por um canal |
| `WebhookEndpoint` | Destino de eventos para sistemas externos |
| `WebhookDelivery` | Tentativas, respostas e retentativas |

### 9.3 Contatos

| Entidade | Responsabilidade |
| --- | --- |
| `Contact` | Pessoa ou organização contatada |
| `ContactChannel` | Telefone, WhatsApp ou outro endereço |
| `ContactAttribute` | Informação personalizada |
| `Tag` | Segmentação |
| `Consent` | Finalidade, origem e prova de autorização |
| `SuppressionEntry` | Bloqueio por canal, finalidade ou total |
| `ContactImport` | Importação, validação e erros |

Requisitos:

- telefone normalizado em E.164;
- duplicidade controlada por workspace;
- origem do dado registrada;
- timezone explícito ou derivado;
- opt-out nunca removido silenciosamente;
- atributos sensíveis marcados;
- retenção e anonimização configuráveis.

### 9.4 Agentes

| Entidade | Responsabilidade |
| --- | --- |
| `Agent` | Identidade lógica do agente |
| `AgentVersion` | Snapshot imutável de configuração publicada |
| `KnowledgeDocument` | Documento ou conteúdo de apoio |
| `AgentTool` | Ferramenta permitida |
| `CollectionField` | Dado estruturado a coletar |
| `OutcomeDefinition` | Classificação possível |

Uma versão publicada contém:

- instruções;
- mensagem inicial;
- roteiro;
- idioma;
- provedor;
- modelo;
- voz;
- configurações de fala;
- regras de turn-taking;
- campos de coleta;
- classificações;
- ferramentas;
- referências ao conhecimento;
- versão do contrato de execução.

### 9.5 Campanhas e cadências

| Entidade | Responsabilidade |
| --- | --- |
| `Campaign` | Configuração e estado da campanha |
| `CampaignEnrollment` | Participação de um contato |
| `CampaignSchedule` | Dias, horários e timezone |
| `Cadence` | Definição do fluxo |
| `CadenceVersion` | Snapshot publicado do fluxo |
| `CadenceStep` | Ligação, mensagem, espera, condição ou encerramento |
| `StepExecution` | Execução de um passo para um contato |

### 9.6 Interações

| Entidade | Responsabilidade |
| --- | --- |
| `Conversation` | Histórico lógico entre contato e workspace |
| `CallAttempt` | Tentativa de ligação |
| `MessageAttempt` | Tentativa de mensagem |
| `ProviderEvent` | Evento bruto e normalizado |
| `Recording` | Metadados e referência segura do áudio |
| `Transcript` | Transcrição e segmentos |
| `ConversationSummary` | Resumo gerado |
| `Outcome` | Classificação aplicada |
| `CollectedDatum` | Valor coletado durante a conversa |
| `CostEntry` | Custo por fornecedor e operação |

### 9.7 Tarefas programáveis

| Entidade | Responsabilidade |
| --- | --- |
| `Task` | Comando externo ou interno rastreável |
| `TaskExecution` | Tentativa de execução |
| `OutboxEvent` | Evento transacional a ser publicado |

Tipos iniciais:

- `outbound_call`;
- `whatsapp_text`;
- `whatsapp_audio`;
- `campaign_enrollment`;
- `human_handoff`;
- `external_webhook`.

---

## 10. Máquinas de estado

### 10.1 Agente

```text
draft → published → archived
  ↑          |
  └─ novo rascunho baseado na versão publicada
```

Uma versão publicada nunca volta a ser editável.

### 10.2 Campanha

```text
draft → scheduled → running ⇄ paused → completed
                       └──────────────→ canceled
```

### 10.3 Inscrição de contato

```text
pending → eligible → running → completed
             ├────→ suppressed
             ├────→ invalid
             └────→ canceled
```

### 10.4 Tentativa de chamada

```text
scheduled → queued → initiated → ringing → in_progress → completed
                    ├──────────→ busy
                    ├──────────→ no_answer
                    ├──────────→ failed
                    ├──────────→ voicemail
                    └──────────→ canceled
```

`completed` representa conclusão técnica. O resultado humano fica em
`Outcome`.

### 10.5 Mensagem

```text
scheduled → queued → sent → delivered → read → replied
                    └────→ failed
                    └────→ undelivered
```

### 10.6 Tarefa

```text
pending → scheduled → running → succeeded
                            ├─→ failed
                            └─→ canceled
```

Transições devem acontecer por serviços de domínio, com validação e registro
em auditoria.

---

## 11. Fluxos essenciais

### 11.1 Ligação individual

1. operador ou API cria uma tarefa;
2. Rails valida workspace, contato, consentimento e supressão;
3. Rails seleciona uma versão publicada;
4. Rails cria `CallAttempt`;
5. job solicita a chamada ao gateway;
6. gateway cria a chamada na Twilio;
7. eventos técnicos retornam ao Rails;
8. gateway conecta o áudio ao provedor de IA;
9. resultado, dados e métricas são persistidos;
10. próxima ação é avaliada;
11. webhooks externos são publicados.

### 11.2 Campanha

1. contatos são importados ou inscritos pela API;
2. cada inscrição passa por elegibilidade;
3. jobs são agendados respeitando horários e limites;
4. o sistema controla concorrência;
5. cada resultado decide o próximo passo;
6. a campanha pode ser pausada sem perder estado;
7. inscrições terminais não recebem novas ações;
8. custos e métricas são agregados.

### 11.3 Não atendeu e WhatsApp

1. tentativa termina como `no_answer`;
2. regra da cadência consulta consentimento para WhatsApp;
3. sistema seleciona um template permitido;
4. mensagem é enfileirada;
5. status de envio é persistido;
6. resposta abre ou atualiza uma conversa;
7. IA ou humano responde conforme a política;
8. opt-out encerra todas as ações aplicáveis.

### 11.4 Mensagem de voz no WhatsApp

1. webhook informa nova mídia;
2. job baixa a mídia de forma autenticada;
3. arquivo é armazenado temporariamente;
4. áudio é transcrito;
5. políticas e contexto do agente são aplicados;
6. resposta é gerada;
7. resposta pode ser enviada em texto ou áudio;
8. mídia temporária é removida conforme retenção;
9. conversa e custos são atualizados.

Esse fluxo se refere a mensagens de voz. Chamadas ao vivo pelo WhatsApp não
fazem parte do escopo inicial.

### 11.5 Opt-out

1. pedido é identificado por IA, operador, API ou palavra-chave;
2. `SuppressionEntry` é criada de forma transacional;
3. jobs pendentes são cancelados;
4. campanhas deixam de considerar o contato;
5. confirmação apropriada pode ser enviada;
6. evento é registrado e disponibilizado à integração.

---

## 12. Cadências

### 12.1 Primeira versão

A cadência será editada como uma lista ordenada. Não haverá canvas gráfico no
primeiro marco.

Exemplo:

```text
1. Realizar ligação
2. Se não atender, esperar 2 horas
3. Enviar WhatsApp
4. Se responder, solicitar atendimento humano
5. Se não responder, esperar 1 dia
6. Realizar última ligação
7. Encerrar
```

### 12.2 Passos iniciais

- ligação;
- WhatsApp;
- espera;
- condição;
- webhook;
- atribuição humana;
- atualização de contato;
- encerramento.

### 12.3 Editor visual futuro

O canvas gráfico só deve ser construído quando:

- os tipos de passo estiverem estáveis;
- regras condicionais tiverem uso real;
- versionamento estiver validado;
- reprocessamento estiver implementado;
- existirem fluxos complexos que justifiquem a interface.

O canvas será uma representação da mesma estrutura de domínio, não um segundo
motor de execução.

---

## 13. API pública

### 13.1 Convenções

- base `/api/v1`;
- JSON;
- IDs públicos opacos;
- timestamps ISO 8601;
- telefones E.164;
- paginação por cursor;
- `Idempotency-Key` em mutações;
- erros estruturados;
- rate limit por workspace e chave;
- autenticação por bearer token;
- escopos;
- OpenAPI como contrato;
- webhooks assinados.

### 13.2 Endpoints iniciais

```http
POST   /api/v1/contacts
GET    /api/v1/contacts/:id
PATCH  /api/v1/contacts/:id
POST   /api/v1/contacts/:id/consents
POST   /api/v1/contacts/:id/suppressions

POST   /api/v1/tasks
GET    /api/v1/tasks/:id
POST   /api/v1/tasks/:id/cancel

POST   /api/v1/campaigns/:id/enrollments
GET    /api/v1/campaigns/:id
GET    /api/v1/campaigns/:id/enrollments

GET    /api/v1/calls/:id
GET    /api/v1/conversations/:id
POST   /api/v1/conversations/:id/messages
```

### 13.3 Exemplo de tarefa

```json
{
  "kind": "outbound_call",
  "contact_id": "ct_01J...",
  "agent_id": "agt_01J...",
  "scheduled_for": "2026-07-30T15:00:00-03:00",
  "metadata": {
    "external_customer_id": "987"
  }
}
```

### 13.4 Resposta

```json
{
  "id": "tsk_01J...",
  "kind": "outbound_call",
  "status": "scheduled",
  "scheduled_for": "2026-07-30T15:00:00-03:00"
}
```

### 13.5 Eventos externos

- `task.started`;
- `task.succeeded`;
- `task.failed`;
- `call.started`;
- `call.ringing`;
- `call.answered`;
- `call.completed`;
- `call.failed`;
- `contact.classified`;
- `data.collected`;
- `message.sent`;
- `message.delivered`;
- `message.received`;
- `opt_out.created`;
- `human_handoff.requested`;
- `campaign.completed`.

### 13.6 Entrega de webhook

Cada entrega deve registrar:

- evento;
- URL;
- headers não sensíveis;
- assinatura;
- tentativa;
- status HTTP;
- duração;
- resposta truncada;
- próxima tentativa;
- estado final.

Retentativas usam backoff e não bloqueiam operações principais.

---

## 14. Contrato Rails ↔ Voice Gateway

### 14.1 Responsabilidades

O Rails envia um comando completo e recebe um identificador do gateway.

Exemplo conceitual:

```http
POST /internal/v1/calls
Authorization: Bearer <credencial interna>
Idempotency-Key: call-attempt-id
```

```json
{
  "call_attempt_id": "cal_01J...",
  "to": "+5571999999999",
  "from": "+557130000000",
  "provider": "elevenlabs",
  "time_limit_seconds": 180,
  "agent_snapshot": {
    "instructions": "...",
    "first_message": "...",
    "language": "pt-BR",
    "voice": {},
    "turn_taking": {},
    "collection_fields": [],
    "outcomes": []
  },
  "callback_url": "https://platform.example/internal/v1/voice-events"
}
```

### 14.2 Eventos internos

- `call.created`;
- `call.ringing`;
- `call.connected`;
- `call.audio_started`;
- `call.audio_stopped`;
- `call.completed`;
- `call.provider_error`;
- `realtime.connected`;
- `realtime.disconnected`;
- `latency.sampled`;
- `transcript.partial`;
- `transcript.final`;
- `outcome.detected`;
- `data.collected`.

### 14.3 Segurança

- credencial exclusiva entre serviços;
- assinatura HMAC dos callbacks;
- timestamp e proteção contra replay;
- allowlist de origem quando aplicável;
- rotação de credenciais;
- payload limitado;
- nenhuma chave de provedor enviada ao Rails client-side;
- logs sem conteúdo sensível por padrão.

---

## 15. Processamento assíncrono

### 15.1 Jobs iniciais

- `EvaluateEnrollmentJob`;
- `ScheduleCampaignStepJob`;
- `StartCallJob`;
- `ProcessCallEventJob`;
- `FinalizeCallJob`;
- `SendWhatsAppMessageJob`;
- `ProcessWhatsAppWebhookJob`;
- `TranscribeAudioJob`;
- `AnalyzeConversationJob`;
- `GenerateSummaryJob`;
- `ScheduleNextStepJob`;
- `DeliverWebhookJob`;
- `ReconcileProviderCostJob`;
- `ApplyRetentionPolicyJob`.

### 15.2 Regras

- jobs não usam `sleep`;
- ações futuras usam `set(wait_until:)`;
- argumentos de jobs usam IDs, não objetos grandes;
- jobs revalidam o estado antes de agir;
- jobs podem ser executados novamente;
- chamadas externas possuem timeout;
- falhas transitórias são separadas de falhas permanentes;
- jobs esgotados ficam visíveis para intervenção;
- cancelamento de campanha impede novos passos;
- prioridades separam webhooks, voz e análises.

### 15.3 Outbox

Mudanças que exigem publicação de eventos devem criar um `OutboxEvent` na
mesma transação. Um job publica o evento e registra o resultado.

Isso evita perder eventos quando o processo falha entre o commit do banco e o
enfileiramento.

### 15.4 Concorrência

Limites independentes:

- por workspace;
- por campanha;
- por número de origem;
- por provedor;
- por tipo de tarefa;
- por orçamento;
- por janela de horário.

---

## 16. Adaptadores de provedores

### 16.1 Voz

Interface lógica:

```ruby
VoiceProviders::Adapter
# start_call
# end_call
# normalize_event
# fetch_cost
# capabilities
```

Implementações iniciais:

- Twilio para telefonia;
- OpenAI Realtime para conversa;
- ElevenLabs Agent para conversa e voz.

### 16.2 WhatsApp

Interface lógica:

```ruby
MessagingProviders::WhatsApp::Adapter
# send_text
# send_template
# send_audio
# download_media
# validate_webhook
# normalize_event
```

Estratégia:

1. começar com um adaptador compatível com a conta disponível;
2. validar o fluxo;
3. implementar Meta Cloud API quando onboarding multiempresa se tornar
   necessário.

### 16.3 Regras para abstrações

- não criar uma abstração universal de comunicação;
- modelar capacidades reais;
- expor `capabilities`;
- guardar payload bruto para diagnóstico;
- normalizar apenas campos usados pelo domínio;
- testes de contrato por adaptador.

---

## 17. Interface do produto

### 17.1 Navegação inicial

```text
Dashboard
Operação
  Agentes
  Contatos
  Campanhas
  Chamadas
  Conversas
Recursos
  Números e canais
  Conexões
  API e webhooks
Administração
  Usuários
  Auditoria
  Retenção
```

### 17.2 Dashboard

Métricas:

- contatos únicos;
- tentativas;
- chamadas atendidas;
- conversas úteis;
- não atendidas;
- ocupado;
- caixa postal;
- falhas;
- opt-outs;
- duração;
- custo;
- custo por conversa útil;
- contatos qualificados;
- transferências;
- latência mediana;
- falhas por provedor.

### 17.3 Agentes

Abas:

1. Geral;
2. Instruções e roteiro;
3. Conhecimento;
4. Voz e modelo;
5. Coleta de dados;
6. Classificações;
7. Ferramentas;
8. Integrações;
9. Teste.

Recursos:

- rascunho;
- diferenças em relação ao publicado;
- publicar;
- histórico;
- restaurar como novo rascunho;
- ligação de teste;
- chat de teste.

### 17.4 Campanhas

Lista:

- nome;
- agente e versão;
- estado;
- horário;
- contatos;
- tentativas;
- progresso;
- custo;
- ações.

Detalhes:

- contatos;
- tentativa atual;
- próxima ação;
- status;
- classificação;
- gravação;
- resumo;
- dados coletados;
- erros;
- filtros e exportação.

### 17.5 Contatos

- busca;
- importação;
- tags;
- atributos;
- consentimentos;
- supressões;
- histórico;
- campanhas;
- exportação;
- anonimização quando aplicável.

### 17.6 Decisões de simplificação

Na expansão da plataforma após o piloto clínico:

- `Contatos` substitui Leads e Hub de Leads;
- filtros e classificações substituem um funil completo;
- cadência usa lista ordenada;
- gráficos usam agregações simples;
- inbox WhatsApp própria entra somente depois de uma campanha de voz validada.

---

## 18. Segurança, privacidade e conformidade

Esta seção define requisitos de arquitetura e não substitui análise jurídica.

### 18.1 Dados pessoais

- coletar apenas o necessário;
- registrar finalidade e origem;
- limitar acesso;
- criptografar dados identificáveis;
- registrar exportação e exclusão;
- configurar retenção;
- evitar PII em logs;
- permitir anonimização;
- manter inventário de suboperadores.

### 18.2 Dados de saúde

Dados referentes à saúde são dados pessoais sensíveis. Fluxos com pacientes
devem possuir:

- finalidade explícita;
- base legal revisada;
- campos mínimos;
- acesso mais restrito;
- retenção específica;
- proibição inicial de diagnóstico;
- proibição de coleta clínica livre;
- transferência humana;
- revisão dos contratos com provedores;
- avaliação de impacto quando aplicável.

Campanhas comerciais e fluxos de pacientes não devem compartilhar livremente
prompts, bases de conhecimento ou exportações.

### 18.3 Ligações

- identificação da organização;
- informação de que o interlocutor é uma IA;
- possibilidade de encerramento;
- horários e frequência;
- números de origem válidos;
- requisitos de 0303 quando aplicáveis;
- autenticação de chamadas conforme evolução regulatória;
- prevenção de chamadas curtas abusivas;
- limites por campanha;
- opt-out.

### 18.4 Gravações

Gravação:

- desativada por padrão;
- habilitada por finalidade e campanha;
- acompanhada do aviso necessário;
- armazenada fora do banco;
- criptografada;
- acessada por URL temporária;
- protegida por autorização;
- removida por política de retenção;
- nunca exposta diretamente pela URL do provedor.

### 18.5 WhatsApp

- conexão oficial;
- templates e categorias válidas;
- registro de consentimento;
- controle de janela de atendimento;
- opt-out;
- limitação de frequência;
- armazenamento mínimo de mídia;
- handoff humano;
- validação contínua das políticas da plataforma.

### 18.6 Segredos

- gerenciador de segredos em produção;
- credenciais criptografadas;
- nenhuma chave em repositório;
- chaves separadas por ambiente;
- menor privilégio;
- rotação;
- auditoria de leitura e alteração.

---

## 19. Observabilidade e custos

### 19.1 Logs

Logs estruturados com:

- request ID;
- workspace ID;
- task ID;
- call attempt ID;
- provider event ID;
- job ID;
- duração;
- estado;
- código de erro.

Conteúdo de conversa, telefone completo, prompt e credenciais não entram em
logs comuns.

### 19.2 Métricas técnicas

- tempo até tocar;
- tempo até atendimento;
- tempo até primeiro áudio;
- latência de ASR;
- latência do LLM;
- latência de TTS;
- desconexões;
- erros de webhook;
- retentativas;
- profundidade das filas;
- jobs atrasados;
- chamadas simultâneas;
- disponibilidade por provedor.

### 19.3 Métricas de negócio

- taxa de contato;
- taxa de atendimento;
- taxa de conversa útil;
- taxa de qualificação;
- taxa de retorno;
- opt-out;
- reclamações;
- custo por tentativa;
- custo por atendimento;
- custo por resultado;
- conversão por agente e versão;
- desempenho por horário;
- desempenho por canal.

### 19.4 Ledger de custos

`CostEntry` deve suportar:

- fornecedor;
- produto;
- unidade;
- quantidade;
- moeda;
- custo estimado;
- custo final;
- referência externa;
- chamada ou mensagem associada;
- data de competência.

Saldo exibido pelo produto não deve depender apenas de estimativas locais.

---

## 20. Estratégia de testes

### 20.1 Rails

- testes de modelo e validação;
- serviços de domínio;
- políticas de acesso;
- request specs da API;
- jobs idempotentes;
- máquinas de estado;
- isolamento multi-tenant;
- callbacks fora de ordem;
- opt-out;
- campanhas pausadas;
- contratos dos adaptadores.

### 20.2 Gateway

- codec e transporte;
- mensagens WebSocket;
- configurações dos provedores;
- timeouts;
- encerramento;
- assinatura de webhooks;
- reconexão;
- normalização de erros;
- testes com respostas gravadas e sanitizadas.

### 20.3 Contratos

- OpenAPI validado;
- fixtures versionadas;
- consumer-driven contract tests entre Rails e gateway;
- eventos compatíveis entre versões;
- compatibilidade retroativa durante implantação.

### 20.4 End-to-end

Ambiente de teste com:

- número autorizado;
- campanha pequena;
- provedor fake;
- provedor real sob comando manual;
- verificação de estados;
- simulação de callbacks repetidos;
- simulação de callback fora de ordem;
- cancelamento;
- opt-out;
- falha de fornecedor.

Testes automáticos não devem disparar chamadas ou gerar áudio pago sem uma flag
explícita.

---

## 21. Roadmap orientado a marcos

Esta seção preserva a evolução candidata da plataforma após validação. Ela não
é a fila ativa de implementação. O roadmap executável do MVP determina a ordem
vigente e exige ligação individual, integração clínica e piloto medido antes de
campanhas ou canais próprios.

O roadmap não é um calendário fixo. Um marco só termina quando seus critérios
de aceite forem atendidos.

### Marco 0 — Contratos e gateway interno

**Objetivo:** transformar o MVP atual em um serviço de voz consumível pelo
Rails.

**Entregas:**

- contrato de chamada interna;
- identificador idempotente;
- callbacks assinados;
- eventos normalizados;
- healthcheck e readiness;
- métricas básicas;
- tratamento consistente de falhas;
- documentação de execução local;
- preservação do dashboard atual durante a transição.

**Critérios de aceite:**

- criar e encerrar uma ligação por API interna;
- repetir a mesma requisição sem duplicar chamada;
- receber estados no consumidor;
- identificar provedor e erro;
- executar testes sem chamada paga;
- manter 100% das credenciais no servidor.

**Não inclui:**

- campanhas;
- banco Rails;
- WhatsApp;
- multiempresa na interface.

### Marco 1 — Fundação Rails e ligação individual

**Objetivo:** substituir o dashboard experimental por um núcleo persistente.

**Entregas:**

- aplicação Rails;
- workspace, usuário e membership;
- autenticação;
- conexões de provedores;
- contatos;
- consentimentos e supressões;
- agentes;
- versões e publicação;
- ligação individual;
- timeline de eventos;
- classificação;
- dados coletados;
- custos;
- auditoria;
- dashboard básico.

**Critérios de aceite:**

- agente pode ser criado, testado e publicado;
- contato pode ser criado pela interface e API;
- versão publicada é imutável;
- ligação aparece com todos os estados;
- opt-out impede uma nova ligação;
- evento repetido não altera dados incorretamente;
- custo é associado à tentativa;
- operador consegue diagnosticar falha sem acessar consoles externos.

### Marco 2 — Campanha linear

**Objetivo:** executar uma campanha pequena, controlada e pausável.

**Entregas:**

- importação CSV;
- inscrições;
- elegibilidade;
- calendário;
- timezone;
- tentativas;
- regras lineares;
- filas;
- concorrência;
- orçamento;
- pausa, retomada e cancelamento;
- relatórios;
- exportação.

**Critérios de aceite:**

- campanha com até 100 contatos;
- nenhuma duplicidade;
- limite de concorrência respeitado;
- pausa impede novos inícios;
- contatos suprimidos são ignorados;
- janelas de contato são respeitadas;
- falhas podem ser reprocessadas;
- progresso e custos são reconciliáveis.

### Marco 3 — WhatsApp e conversa unificada

**Objetivo:** combinar acompanhamento escrito e mensagens de voz.

**Entregas:**

- conexão WhatsApp;
- templates;
- envio de texto;
- webhooks inbound;
- mídia;
- áudio recebido;
- transcrição;
- resposta em texto;
- resposta em áudio;
- inbox;
- handoff humano;
- opt-out multicanal.

**Critérios de aceite:**

- não atendido recebe mensagem somente quando elegível;
- mensagem tem status rastreável;
- resposta entra na conversa correta;
- áudio pode ser transcrito;
- operador assume a conversa;
- opt-out cancela passos futuros.

### Marco 4 — API externa e integrações

**Objetivo:** permitir uso confiável pelo sistema próprio e por outros
sistemas.

**Entregas:**

- `/api/v1`;
- chaves e escopos;
- idempotência;
- tarefas;
- webhooks;
- painel de entregas;
- OpenAPI;
- exemplos Ruby;
- sandbox;
- rate limiting;
- metadata e IDs externos.

**Critérios de aceite:**

- sistema externo cria contato e tarefa;
- consulta status;
- recebe resultado assinado;
- repetição não duplica;
- chave não autorizada é bloqueada;
- falha de webhook pode ser reenviada.

### Marco 5 — Plataforma multiempresa

**Objetivo:** transformar o uso interno validado em produto.

**Entregas candidatas:**

- onboarding de workspace;
- limites;
- planos;
- billing;
- Embedded Signup do WhatsApp;
- relatórios por tenant;
- white-label;
- domínios;
- integrações com CRMs;
- SSO;
- controles avançados de retenção.

**Entrada no marco:**

- uso interno recorrente;
- custos compreendidos;
- suporte operacional documentado;
- demanda confirmada de organizações externas;
- processos jurídicos e de segurança revisados.

### Marco 6 — Editor visual e ecossistema

**Objetivo:** oferecer automações mais complexas após o motor estar estável.

**Entregas candidatas:**

- canvas visual;
- branches;
- templates de cadência;
- simulação;
- validação de grafo;
- migração de versões;
- marketplace de agentes;
- marketplace de integrações;
- analytics avançado.

---

## 22. Ordem concreta dos próximos passos

1. consolidar o commit divergente no repositório canônico LPVoz;
2. congelar a expansão de campanhas e canais;
3. especificar `VoiceOperation`, `CallAttempt`, `CallEvent` e `CallOutcome`;
4. criar testes de idempotência e eventos fora de ordem;
5. implementar um adaptador falso sem custo externo;
6. conectar Rails ao gateway por contrato interno assinado;
7. persistir a primeira ligação individual de ponta a ponta;
8. integrar um agendamento de teste do LPÓticas;
9. acrescentar a cadência mínima e solicitar o WhatsApp existente;
10. executar e medir o piloto clínico;
11. autorizar campanhas somente se o gate do piloto for aprovado.

A sequência detalhada e os critérios de saída estão no
[`MVP_EXECUTION_ROADMAP.md`](MVP_EXECUTION_ROADMAP.md).

---

## 23. Riscos e mitigação

| Risco | Mitigação |
| --- | --- |
| Construir recursos demais | Roadmap por critérios de aceite |
| Duplicar chamadas | Idempotência, constraints e ledger de comandos |
| Callbacks fora de ordem | Eventos brutos, sequência lógica e transições válidas |
| Bloqueio por chamadas abusivas | Limites, janelas, 0303 e autenticação quando aplicáveis |
| Custos imprevisíveis | Budget, concurrency e `CostEntry` |
| Dependência de provedor | Adaptadores e contratos próprios |
| Vazamento de dados | Criptografia, autorização, logs mínimos e retenção |
| Uso indevido com pacientes | Modo restrito, dados mínimos e revisão jurídica |
| Complexidade do editor visual | Lista ordenada antes do canvas |
| Sobrecarga de infraestrutura | Monólito modular e Solid Queue |
| Diferença entre status técnico e humano | `CallAttempt` separado de `Outcome` |
| Gravações expostas | Object storage privado e URLs temporárias |
| Falha de webhook externo | Outbox, retentativa e painel de entregas |
| Mudança de API de fornecedor | Testes de contrato e versionamento |

---

## 24. Decisões aprovadas

1. Rails será o núcleo do produto.
2. O gateway Node existente será preservado.
3. A plataforma será preparada para multi-tenancy desde a modelagem.
4. Billing e white-label não fazem parte do início.
5. Agentes terão rascunho e versões publicadas imutáveis.
6. Campanhas usarão versões publicadas.
7. O primeiro editor de cadência será linear.
8. API e webhooks são requisitos estruturais.
9. WhatsApp começa por mensagens e áudios, não chamadas ao vivo.
10. Opt-out e supressão são centrais e multicanal.
11. Gravação será opcional e desativada por padrão.
12. Prontuário, diagnóstico e prescrição não entram no primeiro caso de uso;
    somente o contexto mínimo de identificação e agenda é permitido.
13. O roadmap avança por evidência de uso e critérios de aceite.
14. LPVoz permanece separado do LPÓticas e inicia por um corte vertical clínico.
15. WhatsApp do piloto é executado pelo LPÓticas.
16. Campanhas somente avançam depois da operação individual e do piloto.

---

## 25. Decisões ainda abertas

Estas decisões devem ser resolvidas próximo ao momento em que se tornarem
necessárias:

- serviço de object storage;
- hospedagem;
- política inicial de retenção;
- ferramenta de observabilidade;
- necessidade e momento de PostgreSQL Row Level Security;
- modelo de handoff humano;
- forma de representar consentimento/base legal por canal e finalidade;
- valores-alvo e tamanho da coorte do piloto clínico;
- forma de cobrança futura.

Uma decisão aberta não deve impedir o Marco 0 quando não for necessária para
ele.

---

## 26. Definition of Done global

Uma entrega operacional só está concluída quando:

- possui regra de autorização;
- possui isolamento por workspace;
- possui validação;
- é idempotente quando executa ação externa;
- registra auditoria quando aplicável;
- trata falha transitória e permanente;
- não expõe segredo;
- possui testes;
- possui métricas ou logs de diagnóstico;
- documenta impacto de custo;
- considera opt-out e retenção;
- atualiza OpenAPI quando altera contrato;
- atualiza este documento ou ADR quando altera arquitetura.

---

## 27. Governança do documento

### 27.1 Quando atualizar

- mudança de escopo de um marco;
- novo provedor estrutural;
- mudança do papel de Rails ou gateway;
- novo tipo de dado sensível;
- mudança de estratégia multi-tenant;
- mudança de contrato público;
- alteração de ordem do roadmap;
- entrada em um novo marco.

### 27.2 ADRs registradas

```text
docs/adr/0001-rails-control-plane-node-media-plane.md
docs/adr/0002-multi-tenancy-by-workspace.md
docs/adr/0003-lpvoz-separate-clinical-vertical-slice.md
docs/adr/0004-structured-realtime-outcome-and-linear-cadence.md
```

### 27.3 Registro de progresso

Cada marco deve possuir:

- checklist de entregas;
- critérios de aceite;
- riscos encontrados;
- decisões tomadas;
- métricas do teste real;
- itens explicitamente adiados.

### 27.4 Progresso atual

- o commit adicional da implementação experimental foi incorporado localmente
  ao repositório canônico LPVoz por fast-forward em 2 de agosto de 2026;
- aplicação Rails 8 do LPvoz extraída para repositório próprio (`modusss/LPvoz`);
- nome do produto definido como **LPvoz**;
- PostgreSQL, Hotwire, Tailwind e Solid Queue preparados;
- ADR 0001 registrada para a separação entre plano de controle e plano de mídia;
- ADR 0002 registrada para multi-tenancy por workspace;
- ADR 0003 registrada para o LPVoz separado com primeiro corte clínico;
- login interno sem cadastro público implementado;
- sessões, recuperação de senha e perfis de membership implementados;
- dashboard operacional protegido implementado;
- CRUD de tarefas, filtros, agendamento e transições de status implementados;
- isolamento de tarefas por workspace coberto por testes;
- o commit experimental adicional contém agentes, versões, cadências lineares,
  contatos e campanhas CRUD;
- operação individual, tentativa, evento, resultado, custo e supressão formam
  um ledger durável no Rails;
- Rails e gateway usam comando e callbacks HMAC versionados;
- gateway recupera do Rails contexto perdido antes de iniciar a mídia;
- OpenAI Realtime publica resultado estruturado por function tool;
- instalações externas possuem segredo criptografado, rotação, callbacks com
  retentativa e reenvio manual;
- cadência clínica linear limita duas tentativas, respeita janela e solicita o
  fallback ao LPÓticas sem implementar WhatsApp próprio;
- dashboard usa fatos persistidos e separa atendimento técnico de resultado;
- campanhas continuam sem executor e bloqueadas pelo gate do piloto.

---

## 28. Referências

- [Ruby on Rails — Active Job e Solid Queue](https://guides.rubyonrails.org/active_job_basics.html)
- [Twilio Programmable Voice](https://www.twilio.com/docs/voice/api)
- [Twilio Call Resource e status callbacks](https://www.twilio.com/docs/voice/api/call-resource)
- [Twilio Recordings](https://www.twilio.com/docs/voice/api/recording)
- [OpenAI Realtime API](https://platform.openai.com/docs/api-reference/realtime)
- [ElevenLabs Agents](https://elevenlabs.io/docs/eleven-agents/overview)
- [WhatsApp Business Platform](https://business.whatsapp.com/)
- [ANPD — Glossário e dados pessoais sensíveis](https://www.gov.br/anpd/pt-br/documentos-e-publicacoes/glossario-anpd)
- [Anatel — Telemarketing ativo e 0303](https://www.gov.br/anatel/pt-br/regulado/numeracao/telemarketing-ativo-prefixo-0303)
- [Anatel — Medidas contra chamadas abusivas](https://www.gov.br/anatel/pt-br/consumidor/chamadas-abusivas/medidas-cautelares)
- [Anatel — Autenticação e identificação de chamadas](https://www.gov.br/anatel/pt-br/regulado/acompanhamento-e-controle/autenticacao-e-identificacao-de-chamadas)

---

## 29. Próximo checkpoint

O próximo checkpoint deixou de ser fundação interna e passa a ser integração
clínica controlada:

1. implementar no LPÓticas o client assinado e o consumer idempotente;
2. correlacionar uma referência opaca a um agendamento inteiramente fictício;
3. receber `call.outcome_ready` e `follow_up.requested` no histórico correto;
4. provar que reagendamento ou opt-out cancela ações pendentes;
5. definir metas e autorizações antes de qualquer paciente real.

M5 (campanhas) e M6 (expansão de produto) permanecem bloqueados até a decisão
formal do piloto.

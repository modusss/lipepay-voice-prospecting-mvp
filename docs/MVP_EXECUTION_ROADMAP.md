# LPVoz — Roadmap executável do MVP

| Campo | Valor |
| --- | --- |
| Status | LPVoz implementado até o gate de integração/piloto externo |
| Atualizado em | 2 de agosto de 2026 |
| Caso de uso inicial | Confirmação e recuperação de comparecimento clínico |
| Produto integrador inicial | LPÓticas / `clinic_management` |
| Regra de precedência | Este documento governa a ordem do MVP |

Este documento converte a visão de produto em uma sequência pequena, testável e
orientada à validação. A visão de longo prazo continua em
[`PRODUCT_ARCHITECTURE_ROADMAP.md`](PRODUCT_ARCHITECTURE_ROADMAP.md), mas não
autoriza antecipar campanhas, canvas, CRM, inbox ou novos canais antes dos gates
definidos aqui.

## 1. Decisão

O LPVoz será um serviço separado do LPÓticas e poderá atender outros produtos no
futuro. A primeira entrega, porém, será uma experiência clínica vertical:

- o LPÓticas escolhe o paciente e solicita o contato;
- o LPVoz executa e registra a operação de voz;
- o Voice Gateway transporta áudio sem guardar estado de negócio;
- o LPVoz devolve fatos e resultados ao LPÓticas;
- o LPÓticas atualiza atendimento, agenda e WhatsApp usando os recursos que já
  possui.

Isso valida a fronteira de integração desde o começo sem construir uma
plataforma genérica antes de provar o benefício clínico.

```mermaid
flowchart LR
    Clinic["LPÓticas / clinic_management"] -->|"operação idempotente"| Control["LPVoz Rails"]
    Control -->|"snapshot publicado"| Gateway["Voice Gateway Node"]
    Gateway --> Voice["Telefonia + IA de voz"]
    Voice -->|"eventos técnicos"| Gateway
    Gateway -->|"callbacks assinados"| Control
    Control -->|"resultado normalizado"| Clinic
    Clinic -->|"WhatsApp e agenda"| Patient["Paciente"]
```

## 2. Estado verificado em 2 de agosto de 2026

O estado abaixo descreve o código inspecionado nesta data. Ele deve ser
atualizado quando a consolidação ou um marco alterar o que realmente existe.

| Componente | Estado atual | Consequência |
| --- | --- | --- |
| `modusss/LPVoz` | Repositório canônico com operação individual durável, integração por tenant, cadência clínica linear e painel factual | Pronto para o teste integrado com o LPÓticas |
| `modusss/lipepay-voice-prospecting-mvp` | Fonte histórica do commit já incorporado ao LPVoz | Não deve receber novas features |
| Voice Gateway | Contrato interno assinado, Twilio, OpenAI Realtime, ElevenLabs, allowlist, recuperação de contexto no Rails e resultado estruturado | Plano de mídia não é fonte oficial de estado de negócio |
| Campanhas | Estrutura administrativa congelada e fora da navegação principal | Continua bloqueada até aprovação do piloto M4 |
| LPÓticas | Domínio clínico, agenda e WhatsApp Evolution/Meta já existentes | Continua fonte oficial desses dados e executa o fallback de WhatsApp |

## 3. Regra de produto

O próximo recurso só entra quando fechar um ciclo real:

> solicitar → ligar → receber eventos → persistir → classificar → devolver o
> resultado → medir.

Interfaces que apenas configuram um recurso não significam que o recurso está
operacional. Em particular, uma campanha marcada como ativa não representa
discagem, controle de concorrência, retentativa ou reconciliação.

## 4. Escopo do MVP

### 4.1 Manter e aproveitar

- autenticação, workspaces, memberships e isolamento por tenant;
- `Agent` e `AgentVersion`, com publicação imutável;
- identidade, conhecimento, roteiro, voz, classificação e coleta de dados do
  agente;
- Voice Gateway Node.js/TypeScript;
- `TEST_MODE`, allowlist, duração máxima e webhooks assinados;
- esqueleto linear de cadência, sem canvas;
- testes Rails e Node existentes.

### 4.2 Congelar, ocultar ou retirar da navegação principal

Os itens abaixo não precisam ser apagados. Eles devem ficar sem expansão e, se
confundirem o piloto, fora da navegação operacional:

- campanhas e `CampaignContact` antes do executor individual;
- ativação de campanha que não inicia operações reais;
- canvas visual e ramificações arbitrárias;
- CRM próprio, funil, hub de leads e inbox multicanal;
- conexão própria com WhatsApp, Meta Embedded Signup e gestão de templates;
- importação em massa e exportações sofisticadas;
- marketplace de integrações, white-label, billing e planos;
- múltiplos modelos e provedores configuráveis sem necessidade validada;
- webhooks arbitrários criados pelo usuário;
- gravação de todas as ligações por padrão;
- dashboard amplo com métricas ainda não sustentadas por fatos persistidos.

### 4.3 Acrescentar agora

- operação de voz individual persistida e idempotente;
- tentativas e eventos append-only;
- resultado normalizado separado do status técnico;
- ledger de custos por tentativa;
- supressão e elegibilidade por canal e finalidade;
- instalação de integração por workspace;
- entrega de callbacks com retentativa e reconciliação;
- auditoria de mudanças e ações externas;
- provedor falso para testes sem custo;
- contrato mínimo LPÓticas ↔ LPVoz;
- handoff para o WhatsApp existente no LPÓticas;
- painel operacional restrito ao piloto.

## 5. Fronteiras de responsabilidade

| Domínio | Fonte oficial | Observação |
| --- | --- | --- |
| Paciente, responsável pelo telefone e lead clínico | LPÓticas | Um telefone pode representar mais de um paciente |
| Agendamento, presença, falta e reagendamento | LPÓticas | LPVoz recebe somente o contexto necessário |
| Consentimento/base legal clínica | LPÓticas | LPVoz aplica a decisão recebida e registra evidência mínima |
| Agente e versão publicada | LPVoz | A operação referencia um snapshot imutável |
| Operação, tentativa, evento, resultado e custo de voz | LPVoz | Estado durável e auditável |
| Áudio em tempo real | Voice Gateway | Serviço sem estado de negócio durável |
| Mensagem WhatsApp do piloto | LPÓticas | Usa Meta oficial ou Evolution conforme regra existente |
| Gravação e transcrição | LPVoz, quando habilitadas | Retenção explícita; desativadas por padrão no piloto |

O LPVoz não recebe prontuário, prescrição, diagnóstico ou histórico clínico
completo. O contexto deve ser minimizado para identificação, agenda e objetivo
da chamada.

## 6. Modelo mínimo de domínio

### `VoiceOperation`

Representa um pedido único vindo da interface ou de um sistema externo.

Campos essenciais:

- `workspace_id`;
- `public_id`;
- `external_reference`;
- `idempotency_key`;
- `purpose`;
- `status`;
- `contact_snapshot` minimizado;
- `context_snapshot` minimizado;
- `agent_version_id`;
- `scheduled_for`;
- `requested_at`, `started_at`, `completed_at`;
- `metadata` limitada e validada.

### `CallAttempt`

Registra cada tentativa real, sem sobrescrever tentativas anteriores:

- número sequencial;
- provedor e identificador externo;
- status técnico;
- timestamps de discagem, toque, atendimento e término;
- duração total e duração atendida;
- código e motivo normalizados da falha;
- versão do contrato usada.

### `CallEvent`

Ledger append-only de callbacks normalizados:

- `event_id` externo ou hash de deduplicação;
- tipo, origem e horário informado pelo provedor;
- horário de recebimento;
- payload sanitizado;
- assinatura validada;
- estado de processamento.

### `CallOutcome`

Resultado de negócio, separado do status técnico:

- classificação;
- resumo;
- dados coletados segundo schema da versão do agente;
- confiança ou necessidade de revisão;
- próxima ação solicitada;
- identidade confirmada, pessoa errada ou não determinada.

### Entidades de suporte

- `CostEntry`: valor, moeda, unidade, provedor e período;
- `SuppressionEntry`: canal, finalidade, origem, vigência e evidência;
- `IntegrationInstallation`: tenant externo, credencial e versão de contrato;
- `IntegrationDelivery`: evento, tentativa, resposta e próxima retentativa;
- `AuditEvent`: ator, ação, alvo, mudanças e correlação.

## 7. Contrato mínimo LPÓticas → LPVoz

### 7.1 Criar operação

```http
POST /internal/v1/voice_operations
Idempotency-Key: clinic-appointment-<opaque-id>-confirmation-v1
X-LPvoz-Installation: lpi_<opaque-id>
X-LPvoz-Timestamp: 2026-08-02T14:00:00Z
X-LPvoz-Signature: sha256=<signature>
Content-Type: application/json
```

```json
{
  "external_reference": "appointment_<opaque-id>",
  "purpose": "appointment_confirmation",
  "agent_key": "clinic_confirmation",
  "cadence_key": "clinic-confirmation-v1",
  "scheduled_for": "2026-08-03T09:00:00-03:00",
  "contact": {
    "phone": "+5577000000000",
    "display_name": "Nome mínimo para abordagem"
  },
  "context": {
    "appointment_date": "2026-08-04",
    "appointment_time": "14:30",
    "service_location_name": "Unidade Centro"
  }
}
```

### 7.2 Resposta

```json
{
  "id": "vop_01...",
  "status": "accepted",
  "external_reference": "appointment_<opaque-id>"
}
```

Repetir a mesma chave com o mesmo payload retorna a mesma operação. Repetir a
chave com conteúdo incompatível retorna conflito e não inicia nova ligação.

### 7.3 Eventos LPVoz → LPÓticas

O conjunto inicial é pequeno:

- `voice_operation.accepted`;
- `call.ringing`;
- `call.answered`;
- `call.completed`;
- `call.failed`;
- `call.outcome_ready`;
- `follow_up.requested`.

Todo evento inclui:

- `event_id` único;
- `event_type` e `occurred_at`;
- `voice_operation_id`;
- `external_reference`;
- `attempt_number`, quando aplicável;
- `contract_version`;
- corpo assinado e identificador de correlação.

Eventos podem chegar repetidos ou fora de ordem. Consumidores deduplicam por
`event_id` e nunca fazem o estado regredir.

## 8. Cadência mínima do piloto

O motor inicial é uma lista versionada, não um canvas:

1. `call` — realizar uma ligação;
2. `wait` — aguardar intervalo definido;
3. `call` — realizar a última tentativa, se ainda elegível;
4. `request_whatsapp` — pedir ao LPÓticas o envio de uma mensagem existente;
5. `human_handoff` ou `end`.

Condições permitidas no primeiro fluxo:

- atendeu ou não atendeu;
- pessoa correta, pessoa errada ou identidade não confirmada;
- confirmou, solicitou reagendamento ou pediu contato humano;
- falha técnica retentável ou terminal;
- supressão criada.

Não haverá linguagem genérica de expressões nem nós executáveis arbitrários.

## 9. Roadmap por marcos e gates

### M0 — Consolidar os repositórios

**Estado:** concluído localmente em 2 de agosto de 2026; publicação remota ainda
depende de push explícito.

**Objetivo:** existir uma única linha de desenvolvimento.

**Entregas:**

- `modusss/LPVoz` como repositório canônico de destino;
- inventário do commit adicional do repositório experimental;
- incorporação preservando histórico e testes;
- tag do último estado experimental;
- congelamento do repositório antigo após confirmação do destino;
- documentação e CI apontando para a mesma árvore.

**Gate de saída:** clones novos, CI e desenvolvimento local usam a mesma revisão;
nenhuma feature continua sendo criada em paralelo.

### M1 — Ligação individual durável

**Estado:** concluído no LPVoz em 2 de agosto de 2026.

**Objetivo:** completar uma operação individual sem depender de memória local.

**Entregas:**

- entidades do modelo mínimo;
- API interna idempotente;
- snapshot de `AgentVersion`;
- callbacks autenticados;
- eventos deduplicados e tolerantes a ordem diferente;
- adaptador falso e testes de contrato;
- tela de detalhe com timeline e diagnóstico;
- custo associado à tentativa.

**Gate de saída:** a mesma requisição nunca cria duas ligações; reiniciar Rails ou
Node não perde a operação; callbacks repetidos não corrompem o estado; todo
teste padrão roda sem chamada paga.

### M2 — Integração clínica vertical

**Estado:** lado LPVoz concluído; gate ponta a ponta aguarda implementação do
consumer e teste com agendamento fictício no LPÓticas.

**Objetivo:** o LPÓticas solicitar uma ligação e receber um resultado utilizável.

**Entregas:**

- instalação da integração por tenant;
- assinatura HMAC com timestamp, rotação e proteção contra replay;
- endpoint de criação no LPVoz;
- endpoint consumidor no LPÓticas;
- mapeamento de paciente, responsável e agendamento por referências opacas;
- classificações clínicas mínimas;
- auditoria e reenvio manual de callback.

**Gate de saída:** um agendamento de teste percorre o fluxo ponta a ponta e o
resultado aparece no histórico clínico correto sem expor dados além do
necessário.

### M3 — Cadência mínima e WhatsApp existente

**Estado:** runtime LPVoz concluído; envio real e cancelamento originado no
LPÓticas aguardam o teste integrado do M2.

**Objetivo:** recuperar não atendimento sem criar outro produto de mensagens.

**Entregas:**

- `call`, `wait`, `request_whatsapp`, `human_handoff` e `end`;
- limite de tentativas e janela de horário;
- cancelamento quando o agendamento mudar ou houver supressão;
- solicitação idempotente de WhatsApp ao LPÓticas;
- timeline única da operação no LPVoz e referência no LPÓticas.

**Gate de saída:** não atendimento segue a regra publicada uma única vez;
WhatsApp é enviado pelo canal já selecionado no LPÓticas; reagendamento ou
opt-out cancela ações pendentes.

### M4 — Piloto controlado e medição

**Estado:** funil factual, custos e revisão estão preparados no LPVoz; pacientes
reais, metas e decisão do piloto permanecem bloqueados por validação operacional
e jurídica externa.

**Objetivo:** decidir com evidências se voz melhora o comparecimento.

**Entregas:**

- grupo piloto pequeno e autorizado;
- comparação com o fluxo atual;
- revisão humana amostral de classificações;
- dashboard de funil factual;
- custo por contato, confirmação e comparecimento incremental;
- registro de incidentes e feedback da clínica.

**Gate de saída:** decisão formal de continuar, ajustar ou interromper baseada
nas métricas da seção 10.

### M5 — Campanhas reutilizando o mesmo executor

**Entrada obrigatória:** M4 aprovado e operação individual estável.

**Entregas:** inscrições em lote, agenda, concorrência, pausa, retomada,
orçamento, CSV e agregações. Uma campanha somente cria `VoiceOperation`s; ela
não ganha um segundo motor de chamadas.

**Gate de saída:** pausar impede novos inícios; limites e janelas são respeitados;
resultados reconciliam com as operações individuais.

### M6 — Crescimento orgânico do produto

Somente demanda observada pode puxar:

- WhatsApp próprio e inbox;
- canvas visual;
- integrações genéricas e API pública;
- provedores adicionais;
- onboarding self-service, billing e white-label;
- casos de uso fora do LPÓticas.

Cada item exige problema, usuário, métrica, risco e critério de retirada.

## 10. Métricas e decisão do piloto

### 10.1 Funil factual

- pacientes elegíveis;
- operações aceitas;
- tentativas iniciadas;
- chamadas que tocaram;
- chamadas atendidas;
- identidade confirmada;
- confirmação, reagendamento, recusa e pessoa errada;
- mensagens de fallback solicitadas e entregues;
- comparecimentos e faltas posteriores.

### 10.2 Qualidade e segurança

- duplicidades bloqueadas;
- classificações corrigidas por humano;
- callbacks reprocessados;
- opt-outs e contatos indevidos;
- falhas por provedor e motivo;
- latência até primeira fala;
- incidentes de dados ou retenção.

### 10.3 Economia

- custo total e por tentativa;
- custo por conversa útil;
- custo por confirmação;
- custo por comparecimento incremental;
- tempo humano poupado e tempo gasto em exceções.

### 10.4 Regra de decisão

Os valores-alvo serão definidos antes do piloto com a operação clínica. Não se
declara sucesso apenas por taxa de atendimento. A decisão considera benefício
incremental, custo, qualidade percebida, risco e carga de exceções.

## 11. Segurança, privacidade e operação

- `TEST_MODE` e allowlist permanecem obrigatórios até a autorização do piloto;
- gravação e transcrição ficam desabilitadas por padrão;
- quando habilitadas, finalidade, acesso e retenção são configurados;
- prompts não recebem prontuário ou informação clínica desnecessária;
- segredos são separados por integração e podem ser rotacionados;
- callbacks usam assinatura, timestamp, nonce/evento e idempotência;
- logs não registram telefone completo, prompt, áudio ou credenciais;
- chamada identifica de forma clara que o contato é automatizado;
- opt-out tem efeito antes de qualquer nova ação;
- operação deve validar requisitos jurídicos e regulatórios aplicáveis antes de
  usar pacientes reais.

## 12. Definition of Done de cada marco

Um marco só termina quando:

- critérios de aceite automatizáveis possuem testes;
- caminhos de falha e reprocessamento foram exercitados;
- observabilidade permite explicar o resultado sem acessar banco manualmente;
- documentação reflete o estado realmente entregue;
- dados sensíveis e segredos não aparecem em logs, fixtures ou exemplos;
- nenhuma chamada ou mensagem paga ocorre em testes padrão;
- migrações, rollback operacional e compatibilidade de contrato foram revistos;
- o próximo marco continua bloqueado até o gate ser aceito.

## 13. Ordem imediata do backlog

1. ~~congelar expansão de campanhas e canais~~;
2. ~~implementar operação, tentativa, evento, resultado, custo e supressão~~;
3. ~~fechar os contratos assinados LPÓticas ↔ LPVoz ↔ Voice Gateway~~;
4. ~~implementar instalação, callback, reenvio e auditoria~~;
5. ~~implementar resultado estruturado e cadência clínica mínima~~;
6. implementar o consumer no LPÓticas;
7. executar um agendamento inteiramente fictício ponta a ponta;
8. revisar consentimento, identificação, retenção e regras aplicáveis;
9. autorizar e medir uma coorte piloto pequena;
10. decidir formalmente se M5 pode iniciar.

## 14. Evidência de implementação local

Em 2 de agosto de 2026, o LPVoz possui:

- API canônica em `/internal/v1`, descrita em
  [`contracts/internal-api.openapi.yml`](../contracts/internal-api.openapi.yml);
- segredos de instalação criptografados, rotação, HMAC com janela de cinco
  minutos e idempotência;
- operação, tentativas, eventos append-only, resultado, custo e supressão;
- recuperação do contexto imutável pelo gateway após perda da memória local;
- função `record_call_outcome` no OpenAI Realtime com schema restrito;
- cadência `call → wait → call → request_whatsapp/handoff → end`, limitada a
  duas tentativas e janela configurável;
- cancelamento externo e manual que invalida ações pendentes;
- painel de funil factual, timeline e reenvio manual de callback;
- adaptadores falsos para chamadas e callbacks nos testes.

Validação executada: 103 testes Rails com 373 asserções, 32 testes Node,
RuboCop sem ofensas e Brakeman sem alertas. Esses números são evidência do
estado local, não substituem o gate integrado nem o piloto real.

## 15. Governança

- este arquivo define a ordem executável;
- a arquitetura longa não pode furar os gates deste documento;
- decisões irreversíveis ou de fronteira recebem ADR;
- o estado verificado deve ser atualizado no mesmo change set que alterar um
  marco;
- itens congelados só retornam com evidência do piloto ou necessidade técnica
  do fluxo atual.

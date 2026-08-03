# ADR 0004: resultado estruturado no Realtime e cadência linear

- **Status:** aceito
- **Data:** 2 de agosto de 2026
- **Decisores:** produto e engenharia LipePay

## Contexto

O status técnico da telefonia não informa se a pessoa correta confirmou o
comparecimento, solicitou reagendamento ou pediu opt-out. Também não é seguro
derivar esse resultado de texto livre no controller. O piloto precisa de no
máximo duas tentativas e de fallback pelo WhatsApp já existente no LPÓticas,
sem construir canvas ou um segundo produto de mensagens.

## Decisão

O agente OpenAI Realtime recebe a função estreita `record_call_outcome`. O
gateway valida os argumentos, publica `call.outcome_submitted` com assinatura
HMAC e nunca grava o resultado somente em memória. O Rails deduplica o evento,
cria um `CallOutcome` e publica `call.outcome_ready` para a instalação externa.

A cadência executável usa o snapshot imutável de `CadenceVersion` e somente as
ações `call`, `wait`, `request_whatsapp`, `human_handoff` e `end`. Cada ação tem
ledger próprio e chave única por operação/posição. O runtime limita a duas
tentativas, respeita a janela configurada e torna jobs pendentes inertes após
cancelamento ou supressão.

## Consequências

- classificação e status técnico permanecem conceitos separados;
- uma repetição de evento ou job não duplica resultado, tarefa ou fallback;
- WhatsApp continua fora do LPVoz no piloto;
- resultados com baixa confiança podem ser marcados para revisão;
- novos tipos de nós e ramificações não entram antes da validação clínica.

## Referências

- [Realtime com tools](https://developers.openai.com/api/docs/guides/realtime-mcp)
- [Function calling em conversas Realtime](https://developers.openai.com/api/docs/guides/realtime-conversations#function-calling)
- [`MVP_EXECUTION_ROADMAP.md`](../MVP_EXECUTION_ROADMAP.md)

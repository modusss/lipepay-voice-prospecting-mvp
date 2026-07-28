# LipePay Voice Prospecting MVP

Serviço experimental para iniciar uma chamada pela Twilio e conectar a pessoa atendida diretamente a um agente de voz do OpenAI Realtime por SIP TLS.

O objetivo desta primeira versão é validar qualidade, latência e fluxo de conversa usando somente números autorizados. Não use este MVP para campanhas ou pacientes reais antes da revisão de consentimento, LGPD, identificação da chamada e regras da Anatel.

## Fluxo

```text
POST /api/calls
      |
      v
Twilio liga para o número autorizado
      |
      v
Pessoa atende
      |
      v
Twilio <Dial><Sip> --> sip:proj_...@sip.api.openai.com (TLS)
                              |
                              v
                 POST /openai/webhook
                              |
                              v
                 serviço aceita a sessão
                              |
                              v
                 agente inicia a conversa
```

Não há transcodificação de áudio no nosso servidor. Twilio e OpenAI trocam SIP/RTP diretamente; o serviço cuida do controle da chamada e dos webhooks.

## Pré-requisitos

- Node.js 22 ou superior.
- Conta Twilio com saldo, número habilitado para voz e permissão de chamadas para o Brasil.
- Projeto OpenAI com acesso ao Realtime.
- Um endereço HTTPS público para os webhooks. Durante o desenvolvimento, pode ser um túnel ngrok.

## Instalação

```bash
npm install
cp .env.example .env
```

Preencha o `.env`. Para o primeiro teste:

- Mantenha `TEST_MODE=true`.
- Coloque somente o seu telefone em `TEST_DESTINATION_ALLOWLIST`.
- Mantenha `MAX_CALL_DURATION_SECONDS=180` no primeiro teste.
- Use números no formato E.164: `+55`, DDD e número.
- Gere um `INTERNAL_API_TOKEN` longo e aleatório.
- Não coloque diagnósticos, tratamentos ou dados clínicos no prompt.

## Webhook da OpenAI

No painel do projeto OpenAI:

1. Acesse **Settings → Project → Webhooks**.
2. Crie um webhook apontando para:

   ```text
   https://SEU-DOMINIO/openai/webhook
   ```

3. Selecione o evento `realtime.call.incoming`.
4. Copie o signing secret para `OPENAI_WEBHOOK_SECRET`.
5. Copie o ID `proj_...` do projeto para `OPENAI_PROJECT_ID`.

## Executar localmente

Terminal 1:

```bash
npm run dev
```

Terminal 2, usando ngrok como exemplo:

```bash
ngrok http 3000
```

Atualize `PUBLIC_BASE_URL` no `.env` com o endereço HTTPS fornecido pelo túnel e reinicie o serviço.

Healthcheck:

```bash
curl http://localhost:3000/health
```

## Fazer a primeira chamada

O número precisa estar em `TEST_DESTINATION_ALLOWLIST`.

```bash
curl -X POST http://localhost:3000/api/calls \
  -H "Authorization: Bearer SEU_INTERNAL_API_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "to": "+5571999999999",
    "leadId": "teste-fillype",
    "firstName": "Fillype"
  }'
```

Resposta esperada:

```json
{
  "callSid": "CA...",
  "status": "queued",
  "leadId": "teste-fillype"
}
```

Quando a pessoa atender, a Twilio solicitará o TwiML ao serviço, abrirá a chamada SIP para o OpenAI e o agente fará a saudação inicial.

## Comandos

```bash
npm run dev
npm run typecheck
npm test
npm run build
npm run check
```

## Proteções já incluídas

- Allowlist obrigatória em `TEST_MODE`.
- Duração máxima configurável, limitada a 15 minutos.
- Token interno para iniciar chamadas.
- Verificação de assinatura dos webhooks Twilio.
- Verificação de assinatura dos webhooks OpenAI.
- SIP sobre TLS entre Twilio e OpenAI.
- Segredos somente por variáveis de ambiente.
- Logs sem telefone, nome ou conteúdo da conversa.
- Deduplicação básica de webhooks OpenAI.

## Limitações intencionais do MVP

- Contexto de leads fica apenas em memória e é perdido ao reiniciar.
- Ainda não há banco, painel, fila, agendamento ou retentativas.
- Ainda não há transferência para humano.
- Ainda não persistimos transcrição nem gravação.
- O controle de consentimento e opt-out ainda não foi implementado.
- O endpoint interno usa um token único; produção deve usar autenticação do LipePay.

## Próximas iterações

1. Testar uma chamada para o próprio telefone.
2. Registrar duração, status final e motivo de falha.
3. Adicionar ferramenta de transferência para atendente.
4. Integrar leads e permissões do LipePay.
5. Persistir consentimento e opt-out.
6. Implementar limites por clínica, usuário, campanha e horário.
7. Definir retenção e proteção de transcrições conforme LGPD.

## Referências

- [OpenAI Realtime API com SIP](https://developers.openai.com/api/docs/guides/realtime-sip)
- [OpenAI Webhooks](https://developers.openai.com/api/docs/guides/webhooks)
- [Twilio TwiML `<Sip>`](https://www.twilio.com/docs/voice/twiml/sip)
- [Twilio Call Resource](https://www.twilio.com/docs/voice/api/call-resource)

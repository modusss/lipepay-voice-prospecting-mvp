# LipePay Voice Gateway (MVP)

Voice Gateway Node.js/TypeScript para Twilio, OpenAI Realtime ou ElevenLabs.
Para OpenAI, o transporte padrão usa Media Streams bidirecional; SIP TLS
permanece disponível como alternativa.

O plano de controle Rails (**LPvoz**) vive em repositório separado:
[modusss/LPvoz](https://github.com/modusss/LPvoz) (checkout local típico:
`~/Desktop/lpvoz`). Este repositório concentra o media plane e o contrato
interno usado entre Rails e gateway.

O objetivo atual é validar confirmação e recuperação de comparecimento usando
somente números autorizados. Não use este MVP para campanhas ou pacientes reais
antes da revisão de consentimento, LGPD, identificação da chamada e regras
aplicáveis.

O caminho ativo está no
[Roadmap executável do MVP](docs/MVP_EXECUTION_ROADMAP.md). A
[Arquitetura do Produto](docs/PRODUCT_ARCHITECTURE_ROADMAP.md) preserva a visão
de longo prazo, mas não antecipa campanhas, WhatsApp próprio ou canvas antes da
validação clínica.

## Componentes

- **LPvoz Platform** (repo separado): aplicação Rails — plano de controle e
  fonte oficial dos dados de negócio.
- **Voice Gateway** (este repo): áudio em tempo real na raiz (`src/`).
- [Contrato interno](contracts/internal-api.openapi.yml): operações, comandos e
  eventos assinados entre LPÓticas, Rails e gateway.

## Fluxo

```text
POST Rails /internal/v1/voice_operations
      |
      v
Rails persiste e comanda POST Gateway /internal/v1/calls
      |
      v
Twilio liga e publica estados técnicos no Rails
      |
      v
Twilio <Connect><Stream> --> wss://SEU-DOMINIO/twilio/media-stream
                                      |
                                      v
                           serviço encaminha áudio PCMU
                                      |
                                      v
                         OpenAI Realtime WebSocket
                                      |
                                      v
                           agente chama record_call_outcome
                                      |
                                      v
                         Rails persiste e devolve o resultado
```

Twilio e OpenAI usam PCMU/μ-law a 8 kHz, portanto o serviço encaminha os blocos Base64 nos dois sentidos sem transcodificação. Defina `VOICE_TRANSPORT=sip` para retornar ao fluxo SIP direto.

## Pré-requisitos

- Node.js 22 ou superior.
- Conta Twilio com saldo, número habilitado para voz e permissão de chamadas para o Brasil.
- Projeto OpenAI com acesso ao Realtime.
- Opcionalmente, conta ElevenLabs com um ElevenLabs Agent configurado.
- Um endereço HTTPS público para os webhooks. Durante o desenvolvimento, pode ser um túnel ngrok.

## Instalação

```bash
npm install
cp .env.example .env
```

Preencha o `.env`. Para o primeiro teste:

- Mantenha `TEST_MODE=true`.
- Use `VOICE_TRANSPORT=media-stream` para evitar a dependência do ingresso SIP.
- Coloque somente o seu telefone em `TEST_DESTINATION_ALLOWLIST`.
- Mantenha `MAX_CALL_DURATION_SECONDS=180` no primeiro teste.
- Use números no formato E.164: `+55`, DDD e número.
- Gere um `INTERNAL_API_TOKEN` longo e aleatório.
- Não coloque diagnósticos, tratamentos ou dados clínicos no prompt.

### Habilitar ElevenLabs

Crie um ElevenLabs Agent e configure nele:

- formato de entrada `μ-law 8000 Hz`;
- formato de saída `μ-law 8000 Hz`;
- idioma português;
- autorização e overrides de **System prompt** e **First message**.
- overrides de **Language**, **Voice ID**, **LLM**, **Stability**,
  **Speed** e **Similarity boost**;

Na chave da API, mantenha as restrições e libere:

- **ElevenAgents → Write**;
- **Voices → Write** — inclui leitura e permite adicionar à conta a voz
  brasileira selecionada na biblioteca pública;
- **Text to Speech → Access** — gera a amostra com os ajustes finos
  selecionados no dashboard.

Depois, adicione ao `.env`:

```text
ELEVENLABS_API_KEY=sua-chave
ELEVENLABS_AGENT_ID=agent_xxxxx
```

Reinicie o servidor. A opção **ElevenLabs Agent** ficará disponível no seletor de provedor. A chave nunca é enviada ao navegador.

## Webhook da OpenAI para o modo SIP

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

Inicie só o Voice Gateway (porta `3100` por padrão):

```bash
./start.sh
```

Ou, em desenvolvimento com reload:

```bash
npm run dev
```

Para o plano de controle Rails, use o repositório LPvoz separado (por exemplo
`~/Desktop/lpvoz`) e aponte `CONTROL_PLANE_CALLBACK_URL` /
`VOICE_GATEWAY_URL` entre os dois serviços.

Com ngrok:

```bash
ngrok http 3100
```

Atualize `PUBLIC_BASE_URL` no `.env` com o endereço HTTPS fornecido pelo túnel e reinicie o serviço.

Healthcheck:

```bash
curl http://localhost:3100/health
```

## Dashboard local

Com o servidor em execução, abra:

```text
http://localhost:3100/dashboard
```

O dashboard permite:

- selecionar um número da allowlist;
- alternar por chamada entre OpenAI Realtime e ElevenLabs Agent;
- no ElevenLabs, listar somente vozes nativas em português do Brasil,
  incluindo opções femininas e masculinas da biblioteca pública, agrupadas
  por gênero e origem;
- com OpenAI Realtime ou ElevenLabs Agent selecionado, escrever uma mensagem
  personalizada, gerar e reproduzir a amostra e baixar o áudio em MP3 ou
  OGG/Opus compatível com áudio do WhatsApp;
  no ElevenLabs, somente a voz escolhida da biblioteca é adicionada à conta,
  e a prévia usa Flash v2.5 quando o modelo do Agent não cobre português;
  se o texto tiver Audio Tags (`[pause]`, `[softly]`, `[amigável]`…), a
  prévia sobe automaticamente para `eleven_v3` (único modelo que as
  interpreta; nos demais a ElevenLabs lê os colchetes em voz alta);
- ajustar o Style da amostra ElevenLabs de 0 a 1; esse parâmetro pertence ao
  TTS de teste e não é enviado à ligação porque o Agent não o aceita como
  override por chamada;
- ajustar por chamada voz, LLM, primeira mensagem, estabilidade,
  similaridade, velocidade, palavras importantes para reconhecimento e
  mensagem durante espera;
- informar o nome do contato;
- usar o prompt padrão ou escrever instruções exclusivas para a chamada;
- escolher voz, modelo, duração, velocidade e esforço de raciocínio;
- alternar entre Server VAD e Semantic VAD;
- ajustar sensibilidade, pausa, áudio anterior, interrupções e tempo ocioso;
- ativar redução de ruído conforme o tipo de microfone;
- iniciar e encerrar uma ligação;
- acompanhar o status e o histórico recente da sessão;
- consultar modelo, voz, VAD e duração máxima ativos.

Por segurança, o dashboard e suas ações aceitam somente conexões locais. As chaves e o `INTERNAL_API_TOKEN` nunca são enviados ao navegador. O histórico fica apenas na memória e é apagado quando o servidor reinicia.

## Fazer a primeira chamada

O número precisa estar em `TEST_DESTINATION_ALLOWLIST`.

```bash
curl -X POST http://localhost:3100/api/calls \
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

Quando a pessoa atender, a Twilio solicitará o TwiML. No modo OpenAI, abrirá um WebSocket bidirecional com este serviço; no modo ElevenLabs, o servidor registrará a chamada na API oficial do ElevenLabs e devolverá o TwiML de conexão do agente.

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
- Verificação de assinatura do upgrade WebSocket da Twilio.
- Verificação de assinatura dos webhooks OpenAI.
- WSS nos dois trechos do Media Stream.
- SIP sobre TLS disponível como transporte opcional.
- Segredos somente por variáveis de ambiente.
- Logs sem telefone, nome ou conteúdo da conversa.
- Deduplicação básica de webhooks OpenAI.

## Limitações intencionais do MVP

- Contexto de leads fica apenas em memória e é perdido ao reiniciar.
- Ainda não há banco, fila, agendamento ou retentativas.
- Ainda não há transferência para humano.
- Ainda não persistimos transcrição nem gravação.
- O Media Stream passa pelo processo Node local; produção precisa de observabilidade, limites de conexão e implantação resiliente.
- O controle de consentimento e opt-out ainda não foi implementado.
- O endpoint interno usa um token único; produção deve usar autenticação do LipePay.

## Próximas iterações

1. Persistir uma operação individual, suas tentativas, eventos e resultado.
2. Garantir idempotência e callbacks assinados com testes sem chamada paga.
3. Integrar um agendamento de teste do `clinic_management`.
4. Adicionar a cadência mínima usando o WhatsApp já existente no LPÓticas.
5. Executar um piloto controlado e decidir a expansão por métricas.

Campanhas, inbox própria e canvas ficam congelados até os gates correspondentes
do roadmap executável.

## Referências

- [OpenAI Realtime API com WebSocket](https://developers.openai.com/api/docs/guides/realtime-websocket)
- [OpenAI Realtime conversations](https://developers.openai.com/api/docs/guides/realtime-conversations)
- [OpenAI Realtime API com SIP](https://developers.openai.com/api/docs/guides/realtime-sip)
- [OpenAI Webhooks](https://developers.openai.com/api/docs/guides/webhooks)
- [Twilio Media Streams](https://www.twilio.com/docs/voice/media-streams)
- [Twilio Media Streams WebSocket messages](https://www.twilio.com/docs/voice/media-streams/websocket-messages)
- [Twilio TwiML `<Sip>`](https://www.twilio.com/docs/voice/twiml/sip)
- [Twilio Call Resource](https://www.twilio.com/docs/voice/api/call-resource)
- [ElevenLabs: registrar chamadas Twilio](https://elevenlabs.io/docs/eleven-agents/phone-numbers/twilio-integration/register-call)
- [ElevenLabs Agent WebSocket](https://elevenlabs.io/docs/eleven-agents/api-reference/eleven-agents/websocket)

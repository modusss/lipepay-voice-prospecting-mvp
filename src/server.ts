import { createApp } from "./app.js";
import { loadConfig } from "./config.js";
import { OpenAIRealtimeGateway } from "./gateways/openai-realtime.js";
import { TwilioGateway } from "./gateways/twilio.js";

const config = loadConfig();
const telephony = new TwilioGateway(
  config.twilio.accountSid,
  config.twilio.authToken,
);
const realtime = new OpenAIRealtimeGateway(
  config.openai.apiKey,
  config.openai.webhookSecret,
);
const app = createApp({ config, telephony, realtime });

const server = app.listen(config.port, () => {
  console.info(`Servidor iniciado na porta ${config.port}.`, {
    publicBaseUrl: config.publicBaseUrl,
    testMode: config.testMode,
  });
});

function shutdown(signal: string) {
  console.info(`Encerrando após ${signal}.`);
  server.close((error) => {
    if (error !== undefined) {
      console.error("Falha ao encerrar servidor.", { message: error.message });
      process.exitCode = 1;
    }
  });
}

process.on("SIGINT", () => shutdown("SIGINT"));
process.on("SIGTERM", () => shutdown("SIGTERM"));

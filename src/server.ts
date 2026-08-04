import { createServer } from "node:http";
import { createApp } from "./app.js";
import { loadConfig } from "./config.js";
import { LeadContextStore } from "./domain.js";
import { ElevenLabsApiGateway } from "./gateways/elevenlabs.js";
import { HttpControlPlaneGateway } from "./gateways/control-plane.js";
import { OpenAIRealtimeGateway } from "./gateways/openai-realtime.js";
import { TwilioGateway } from "./gateways/twilio.js";
import { TwilioRealtimeMediaBridge } from "./media-stream-bridge.js";

const config = loadConfig();
const leadStore = new LeadContextStore();
const telephony = new TwilioGateway(
  config.twilio.accountSid,
  config.twilio.authToken,
);
const realtime = new OpenAIRealtimeGateway(
  config.openai.apiKey,
  config.openai.webhookSecret,
);
const elevenLabs =
  config.elevenLabs === undefined
    ? undefined
    : new ElevenLabsApiGateway(
        config.elevenLabs.apiKey,
        config.elevenLabs.agentId,
      );
const controlPlane =
  config.controlPlane === undefined
    ? undefined
    : new HttpControlPlaneGateway(
      config.controlPlane.callbackUrl,
      config.controlPlane.contextUrl,
      config.gatewaySharedSecret,
      );
const app = createApp({
  config,
  telephony,
  realtime,
  leadStore,
  ...(elevenLabs === undefined ? {} : { elevenLabs }),
  ...(controlPlane === undefined ? {} : { controlPlane }),
});
const server = createServer(app);
const mediaBridge =
  config.voiceTransport === "media-stream"
    ? new TwilioRealtimeMediaBridge({
        config,
        telephony,
        leadStore,
        ...(controlPlane === undefined ? {} : { controlPlane }),
      })
    : undefined;

mediaBridge?.attach(server);

server.listen(config.port, config.host, () => {
  console.info(`Servidor iniciado em ${config.host}:${config.port}.`, {
    publicBaseUrl: config.publicBaseUrl,
    testMode: config.testMode,
    voiceTransport: config.voiceTransport,
    elevenLabs: elevenLabs === undefined ? "não configurado" : "disponível",
  });
});

function shutdown(signal: string) {
  console.info(`Encerrando após ${signal}.`);
  mediaBridge?.close();
  server.close((error) => {
    if (error !== undefined) {
      console.error("Falha ao encerrar servidor.", { message: error.message });
      process.exitCode = 1;
    }
  });
}

process.on("SIGINT", () => shutdown("SIGINT"));
process.on("SIGTERM", () => shutdown("SIGTERM"));

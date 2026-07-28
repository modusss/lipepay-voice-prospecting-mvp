import request from "supertest";
import { describe, expect, it, vi } from "vitest";
import { createApp } from "../src/app.js";
import type { AppConfig } from "../src/config.js";
import type {
  RealtimeGateway,
  TelephonyGateway,
} from "../src/contracts.js";

function createConfig(
  overrides: Partial<AppConfig> = {},
): AppConfig {
  return {
    port: 3000,
    publicBaseUrl: "https://voice.example.test",
    internalApiToken: "internal-token-with-at-least-24-characters",
    maxCallDurationSeconds: 180,
    testMode: true,
    testDestinationAllowlist: new Set(["+5571999999999"]),
    twilio: {
      accountSid: `AC${"a".repeat(32)}`,
      authToken: "twilio-auth-token-for-tests",
      phoneNumber: "+557130000000",
      validateSignatures: false,
    },
    openai: {
      apiKey: "openai-api-key-for-tests",
      projectId: "proj_test123",
      webhookSecret: "whsec_test123456789",
      realtimeModel: "gpt-realtime-2.1",
      voice: "marin",
      instructions:
        "Você é uma assistente virtual de teste e deve falar em português.",
    },
    ...overrides,
  };
}

function createTelephonyMock(): TelephonyGateway {
  return {
    createCall: vi.fn().mockResolvedValue({
      sid: "CA123",
      status: "queued",
    }),
    validateWebhook: vi.fn().mockReturnValue(true),
  };
}

function createRealtimeMock(
  event: unknown = { type: "ignored.event" },
): RealtimeGateway {
  return {
    unwrapWebhook: vi.fn().mockResolvedValue(event),
    acceptCall: vi.fn().mockResolvedValue(undefined),
    startGreeting: vi.fn(),
  };
}

describe("voice prospecting app", () => {
  it("expõe o healthcheck sem segredos", async () => {
    const app = createApp({
      config: createConfig(),
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
    });

    const response = await request(app).get("/health");

    expect(response.status).toBe(200);
    expect(response.body).toEqual({
      ok: true,
      service: "lipepay-voice-prospecting-mvp",
      testMode: true,
    });
  });

  it("protege a criação de chamadas com token interno", async () => {
    const app = createApp({
      config: createConfig(),
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
    });

    const response = await request(app)
      .post("/api/calls")
      .send({ to: "+5571999999999" });

    expect(response.status).toBe(401);
  });

  it("bloqueia destinos fora da allowlist no modo de teste", async () => {
    const config = createConfig();
    const app = createApp({
      config,
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
    });

    const response = await request(app)
      .post("/api/calls")
      .set("Authorization", `Bearer ${config.internalApiToken}`)
      .send({ to: "+5571888888888" });

    expect(response.status).toBe(403);
  });

  it("cria uma chamada permitida e retorna o SID", async () => {
    const config = createConfig();
    const telephony = createTelephonyMock();
    const app = createApp({
      config,
      telephony,
      realtime: createRealtimeMock(),
    });

    const response = await request(app)
      .post("/api/calls")
      .set("Authorization", `Bearer ${config.internalApiToken}`)
      .send({
        to: "+5571999999999",
        leadId: "lead-test",
        firstName: "Fillype",
      });

    expect(response.status).toBe(202);
    expect(response.body).toEqual({
      callSid: "CA123",
      status: "queued",
      leadId: "lead-test",
    });
    expect(telephony.createCall).toHaveBeenCalledWith({
      to: "+5571999999999",
      from: "+557130000000",
      twimlUrl:
        "https://voice.example.test/twilio/connect-openai?leadId=lead-test",
      statusCallbackUrl:
        "https://voice.example.test/twilio/call-status",
      timeLimitSeconds: 180,
    });
  });

  it("gera TwiML com SIP TLS para o projeto OpenAI", async () => {
    const config = createConfig();
    const telephony = createTelephonyMock();
    const app = createApp({
      config,
      telephony,
      realtime: createRealtimeMock(),
    });

    await request(app)
      .post("/api/calls")
      .set("Authorization", `Bearer ${config.internalApiToken}`)
      .send({
        to: "+5571999999999",
        leadId: "lead-sip",
      });

    const response = await request(app)
      .post("/twilio/connect-openai?leadId=lead-sip")
      .type("form")
      .send({ CallSid: "CA123" });

    expect(response.status).toBe(200);
    expect(response.type).toContain("text/xml");
    expect(response.text).toContain(
      "sip:proj_test123@sip.api.openai.com;transport=tls;region=br1",
    );
    expect(response.text).toContain("x-lead-id=lead-sip");
  });

  it("aceita o webhook Realtime e dispara a saudação", async () => {
    const event = {
      id: "evt_123",
      type: "realtime.call.incoming",
      data: {
        call_id: "rtc_123",
        sip_headers: [{ name: "X-Lead-Id", value: "lead-openai" }],
      },
    };
    const config = createConfig();
    const realtime = createRealtimeMock(event);
    const app = createApp({
      config,
      telephony: createTelephonyMock(),
      realtime,
    });

    const response = await request(app)
      .post("/openai/webhook")
      .set("Content-Type", "application/json")
      .send(JSON.stringify(event));

    expect(response.status).toBe(200);
    expect(realtime.acceptCall).toHaveBeenCalledWith("rtc_123", {
      model: "gpt-realtime-2.1",
      voice: "marin",
      instructions: expect.stringContaining("assistente virtual"),
    });
    expect(realtime.startGreeting).toHaveBeenCalledWith(
      "rtc_123",
      expect.stringContaining("Inicie a conversa agora"),
    );
  });
});

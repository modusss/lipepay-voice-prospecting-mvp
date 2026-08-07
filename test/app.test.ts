import { createHmac } from "node:crypto";
import request from "supertest";
import { describe, expect, it, vi } from "vitest";
import { createApp } from "../src/app.js";
import type { AppConfig } from "../src/config.js";
import type {
  ElevenLabsGateway,
  ControlPlaneGateway,
  RealtimeGateway,
  TelephonyGateway,
} from "../src/contracts.js";
import { LeadContextStore } from "../src/domain.js";

function createConfig(
  overrides: Partial<AppConfig> = {},
): AppConfig {
  return {
    host: "127.0.0.1",
    port: 3000,
    publicBaseUrl: "https://voice.example.test",
    internalApiToken: "internal-token-with-at-least-24-characters",
    gatewaySharedSecret: "gateway-shared-secret-with-32-characters",
    maxCallDurationSeconds: 180,
    voiceTransport: "media-stream",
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
      vadThreshold: 0.65,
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
    endCall: vi.fn().mockResolvedValue({
      sid: `CA${"1".repeat(32)}`,
      status: "completed",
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
    generateVoicePreview: vi.fn().mockResolvedValue({
      audio: new Uint8Array([73, 68, 51]),
      contentType: "audio/mpeg",
    }),
    startGreeting: vi.fn(),
  };
}

function createElevenLabsMock(): ElevenLabsGateway {
  return {
    registerTwilioCall: vi
      .fn()
      .mockResolvedValue(
        '<?xml version="1.0" encoding="UTF-8"?><Response><Connect><Stream url="wss://elevenlabs.example.test"/></Connect></Response>',
      ),
    getOptions: vi.fn().mockResolvedValue({
      voices: [
        {
          id: "voice_ptbr",
          name: "Voz Brasil",
          accent: "brazilian",
          gender: "female",
          locale: "pt-BR",
          previewUrl: "https://audio.example.test/voz.mp3",
          source: "account",
        },
      ],
      llms: [{ id: "gpt-5-mini", label: "GPT 5 Mini" }],
      defaults: {
        voiceId: "voice_ptbr",
        llm: "gpt-5-mini",
        ttsModelId: "eleven_flash_v2_5",
        stability: 0.55,
        speed: 0.95,
        similarityBoost: 0.85,
      },
    }),
    importSharedVoice: vi.fn().mockResolvedValue("voice_imported"),
    generateVoicePreview: vi.fn().mockResolvedValue({
      audio: new Uint8Array([73, 68, 51]),
      contentType: "audio/mpeg",
    }),
  };
}

function createControlPlaneMock(): ControlPlaneGateway {
  return {
    publishEvent: vi.fn().mockResolvedValue(undefined),
    fetchCallContext: vi.fn().mockResolvedValue(undefined),
  };
}

function gatewaySignature(
  rawBody: string,
  timestamp: string,
  secret: string,
): string {
  const digest = createHmac("sha256", secret)
    .update(`${timestamp}.${rawBody}`)
    .digest("hex");
  return `sha256=${digest}`;
}

function createCallSettings(
  provider: "openai" | "elevenlabs" = "openai",
) {
  return {
    provider,
    voice: "marin",
    model: "gpt-realtime-2.1",
    maxCallDurationSeconds: 180,
    outputSpeed: 1,
    reasoningEffort: "auto",
    noiseReduction: "off",
    vad: {
      type: "server_vad",
      threshold: 0.65,
      prefixPaddingMs: 300,
      silenceDurationMs: 500,
      idleTimeoutMs: null,
      interruptResponse: true,
    },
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
      voiceTransport: "media-stream",
    });
  });

  it("serve o dashboard somente no acesso local", async () => {
    const config = createConfig();
    const app = createApp({
      config,
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
    });

    const localResponse = await request(app).get("/dashboard");
    const forwardedResponse = await request(app)
      .get("/dashboard")
      .set("X-Forwarded-For", "203.0.113.10");

    expect(localResponse.status).toBe(200);
    expect(localResponse.text).toContain("Dashboard de ligações");
    expect(localResponse.text).not.toContain(config.internalApiToken);
    expect(localResponse.text).not.toContain(config.openai.apiKey);
    expect(
      localResponse.headers["content-security-policy"],
    ).toContain("media-src 'self' https: blob:");
    expect(forwardedResponse.status).toBe(403);
  });

  it("evita cache incompatível dos recursos do dashboard", async () => {
    const app = createApp({
      config: createConfig(),
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
    });

    const dashboardResponse = await request(app).get("/dashboard");
    const scriptResponse = await request(app).get(
      "/dashboard-assets/dashboard.js?v=20260729-5",
    );

    expect(dashboardResponse.status).toBe(200);
    expect(dashboardResponse.text).toContain(
      "/dashboard-assets/dashboard.js?v=20260805-5",
    );
    expect(dashboardResponse.text).toContain(
      'id="voice-preview-text"',
    );
    expect(dashboardResponse.text).toContain(
      'id="download-voice-preview"',
    );
    expect(dashboardResponse.text).toContain(
      '<option value="opus">WhatsApp — OGG/Opus</option>',
    );
    expect(scriptResponse.status).toBe(200);
    expect(scriptResponse.headers["cache-control"]).toContain("no-store");
  });

  it("expõe configuração segura para o dashboard local", async () => {
    const config = createConfig();
    const app = createApp({
      config,
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
    });

    const response = await request(app).get("/api/dashboard");

    expect(response.status).toBe(200);
    expect(response.body).toMatchObject({
      ok: true,
      testMode: true,
      voiceTransport: "media-stream",
      providers: {
        openai: { available: true },
        elevenlabs: { available: false },
      },
      realtimeModel: "gpt-realtime-2.1",
      voice: "marin",
      vadThreshold: 0.65,
      maxCallDurationSeconds: 180,
      callDefaults: {
        provider: "openai",
        voice: "marin",
        model: "gpt-realtime-2.1",
        maxCallDurationSeconds: 180,
        outputSpeed: 1,
        reasoningEffort: "auto",
        noiseReduction: "off",
        elevenlabs: {
          stability: 0.5,
          speed: 1,
          similarityBoost: 0.8,
        },
        vad: {
          type: "server_vad",
          threshold: 0.65,
          prefixPaddingMs: 300,
          silenceDurationMs: 500,
          idleTimeoutMs: null,
          interruptResponse: true,
        },
      },
      allowedDestinations: ["+5571999999999"],
      calls: [],
    });
    expect(JSON.stringify(response.body)).not.toContain(
      config.internalApiToken,
    );
    expect(JSON.stringify(response.body)).not.toContain(
      config.openai.apiKey,
    );
  });

  it("cria uma chamada pelo dashboard com prompt exclusivo", async () => {
    const config = createConfig();
    const telephony = createTelephonyMock();
    const leadStore = new LeadContextStore();
    const app = createApp({
      config,
      telephony,
      realtime: createRealtimeMock(),
      leadStore,
    });
    const instructions =
      "Converse de forma natural e faça somente uma pergunta por vez durante este teste.";
    const settings = {
      provider: "openai",
      voice: "cedar",
      model: "gpt-realtime-2.1-mini",
      maxCallDurationSeconds: 300,
      outputSpeed: 0.9,
      reasoningEffort: "low",
      noiseReduction: "near_field",
      vad: {
        type: "semantic_vad",
        eagerness: "low",
        interruptResponse: false,
      },
    };

    const response = await request(app)
      .post("/api/dashboard/calls")
      .set("X-LipePay-Dashboard", "local")
      .send({
        to: "+5571999999999",
        firstName: "Fillype",
        instructions,
        settings,
      });

    expect(response.status).toBe(202);
    expect(leadStore.get(response.body.leadId)).toMatchObject({
      firstName: "Fillype",
      instructions,
      settings,
    });
    expect(telephony.createCall).toHaveBeenCalledWith(
      expect.objectContaining({
        timeLimitSeconds: 300,
      }),
    );

    const dashboard = await request(app).get("/api/dashboard");
    expect(dashboard.body.calls).toEqual([
      expect.objectContaining({
        callSid: "CA123",
        firstName: "Fillype",
        destination: "+55 •••••• 9999",
        status: "queued",
      }),
    ]);
  });

  it("não inicia ElevenLabs antes das credenciais serem configuradas", async () => {
    const telephony = createTelephonyMock();
    const app = createApp({
      config: createConfig(),
      telephony,
      realtime: createRealtimeMock(),
    });

    const response = await request(app)
      .post("/api/dashboard/calls")
      .set("X-LipePay-Dashboard", "local")
      .send({
        to: "+5571999999999",
        settings: createCallSettings("elevenlabs"),
      });

    expect(response.status).toBe(409);
    expect(response.body).toEqual({
      error: "ElevenLabs ainda não está configurado no servidor.",
    });
    expect(telephony.createCall).not.toHaveBeenCalled();
  });

  it("alterna a chamada para o ElevenLabs e envia o prompt ao agente", async () => {
    const config = createConfig({
      elevenLabs: {
        apiKey: "elevenlabs-api-key-for-tests",
        agentId: "agent_test123",
      },
    });
    const elevenLabs = createElevenLabsMock();
    const app = createApp({
      config,
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
      elevenLabs,
    });
    const instructions =
      "Atenda em português e faça uma pergunta curta por vez nesta chamada de validação.";
    const firstMessage =
      "Olá, Fillype. Aqui é a assistente virtual da LipePay.";

    const callResponse = await request(app)
      .post("/api/dashboard/calls")
      .set("X-LipePay-Dashboard", "local")
      .send({
        to: "+5571999999999",
        leadId: "lead-elevenlabs",
        firstName: "Fillype",
        instructions,
        settings: {
          ...createCallSettings("elevenlabs"),
          elevenlabs: {
            voiceId: "voice_ptbr",
            llm: "gpt-5-mini",
            stability: 0.55,
            speed: 0.95,
            similarityBoost: 0.85,
            firstMessage,
            keywords: ["LipePay", "LPOticas"],
            softTimeoutMessage: "Entendi, deixe-me verificar.",
          },
        },
      });
    const twimlResponse = await request(app)
      .post("/twilio/connect-agent?leadId=lead-elevenlabs")
      .type("form")
      .send({
        From: "+557130000000",
        To: "+5571999999999",
        CallSid: "CA123",
      });

    expect(callResponse.status).toBe(202);
    expect(twimlResponse.status).toBe(200);
    expect(twimlResponse.type).toContain("text/xml");
    expect(twimlResponse.text).toContain(
      "wss://elevenlabs.example.test",
    );
    expect(elevenLabs.registerTwilioCall).toHaveBeenCalledWith({
      from: "+557130000000",
      to: "+5571999999999",
      instructions: expect.stringContaining(instructions),
      firstMessage,
      settings: {
        voiceId: "voice_ptbr",
        llm: "gpt-5-mini",
        stability: 0.55,
        speed: 0.95,
        similarityBoost: 0.85,
        keywords: ["LipePay", "LPOticas"],
        softTimeoutMessage: "Entendi, deixe-me verificar.",
      },
    });

    const dashboard = await request(app).get("/api/dashboard");
    const options = await request(app).get(
      "/api/dashboard/elevenlabs/options",
    );
    expect(dashboard.body.providers.elevenlabs.available).toBe(true);
    expect(options.status).toBe(200);
    expect(options.body).toMatchObject({
      ok: true,
      voices: [
        {
          id: "voice_ptbr",
          name: "Voz Brasil",
          accent: "brazilian",
          gender: "female",
          locale: "pt-BR",
          source: "account",
        },
      ],
      defaults: {
        voiceId: "voice_ptbr",
        stability: 0.55,
      },
    });
    expect(JSON.stringify(options.body)).not.toContain(
      config.elevenLabs?.apiKey,
    );
  });

  it("adiciona uma voz brasileira da biblioteca antes de ligar", async () => {
    const config = createConfig({
      elevenLabs: {
        apiKey: "elevenlabs-api-key-for-tests",
        agentId: "agent_test123",
      },
    });
    const telephony = createTelephonyMock();
    const elevenLabs = createElevenLabsMock();
    const app = createApp({
      config,
      telephony,
      realtime: createRealtimeMock(),
      elevenLabs,
    });

    const callResponse = await request(app)
      .post("/api/dashboard/calls")
      .set("X-LipePay-Dashboard", "local")
      .send({
        to: "+5571999999999",
        leadId: "lead-library-voice",
        settings: {
          ...createCallSettings("elevenlabs"),
          elevenlabs: {
            voiceId: "voice_library",
            voiceSource: "library",
            voiceOwnerId: "owner_brazilian_voice_123456",
            voiceName: "Voz Brasileira Feminina",
            stability: 0.55,
            speed: 0.95,
            similarityBoost: 0.85,
          },
        },
      });
    const twimlResponse = await request(app)
      .post("/twilio/connect-agent?leadId=lead-library-voice")
      .type("form")
      .send({
        From: "+557130000000",
        To: "+5571999999999",
        CallSid: "CA123",
      });

    expect(callResponse.status).toBe(202);
    expect(elevenLabs.importSharedVoice).toHaveBeenCalledWith({
      voiceId: "voice_library",
      publicOwnerId: "owner_brazilian_voice_123456",
      name: "Voz Brasileira Feminina",
    });
    expect(telephony.createCall).toHaveBeenCalledOnce();
    expect(twimlResponse.status).toBe(200);
    expect(elevenLabs.registerTwilioCall).toHaveBeenCalledWith(
      expect.objectContaining({
        settings: expect.objectContaining({
          voiceId: "voice_imported",
        }),
      }),
    );
  });

  it("aceita amostra OpenAI com até 1.200 caracteres", async () => {
    const realtime = createRealtimeMock();
    const text = "a".repeat(1_200);
    const app = createApp({
      config: createConfig(),
      telephony: createTelephonyMock(),
      realtime,
    });

    const response = await request(app)
      .post("/api/dashboard/openai/preview")
      .set("X-LipePay-Dashboard", "local")
      .send({
        voice: "marin",
        text,
        speed: 1.1,
      });

    expect(response.status).toBe(200);
    expect(response.type).toBe("audio/mpeg");
    expect(realtime.generateVoicePreview).toHaveBeenCalledWith({
      voice: "marin",
      text,
      speed: 1.1,
      format: "mp3",
    });
  });

  it("aceita amostra ElevenLabs com até 1.200 caracteres", async () => {
    const config = createConfig({
      elevenLabs: {
        apiKey: "elevenlabs-api-key-for-tests",
        agentId: "agent_test123",
      },
    });
    const elevenLabs = createElevenLabsMock();
    const text = "a".repeat(1_200);
    const app = createApp({
      config,
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
      elevenLabs,
    });

    const response = await request(app)
      .post("/api/dashboard/elevenlabs/preview")
      .set("X-LipePay-Dashboard", "local")
      .send({
        voiceId: "voice_library",
        voiceSource: "library",
        voiceOwnerId: "owner_brazilian_voice_123456",
        voiceName: "Voz Brasileira Feminina",
        text,
        modelId: "eleven_flash_v2_5",
        stability: 0.3,
        similarityBoost: 0.8,
        speed: 1.1,
        style: 0.4,
      });

    expect(response.status).toBe(200);
    expect(response.type).toBe("audio/mpeg");
    expect(response.headers["x-lipepay-voice-id"]).toBe(
      "voice_imported",
    );
    expect(elevenLabs.importSharedVoice).toHaveBeenCalledWith({
      voiceId: "voice_library",
      publicOwnerId: "owner_brazilian_voice_123456",
      name: "Voz Brasileira Feminina",
    });
    expect(elevenLabs.generateVoicePreview).toHaveBeenCalledWith({
      voiceId: "voice_imported",
      text,
      modelId: "eleven_flash_v2_5",
      stability: 0.3,
      similarityBoost: 0.8,
      speed: 1.1,
      style: 0.4,
      format: "mp3",
    });
  });

  it("não dispara a ligação quando falta permissão para importar a voz", async () => {
    const config = createConfig({
      elevenLabs: {
        apiKey: "elevenlabs-api-key-for-tests",
        agentId: "agent_test123",
      },
    });
    const telephony = createTelephonyMock();
    const elevenLabs = createElevenLabsMock();
    vi.mocked(elevenLabs.importSharedVoice).mockRejectedValueOnce(
      new Error(
        "Não foi possível adicionar a voz brasileira à conta (HTTP 401). Ative Voices → Write na chave da ElevenLabs.",
      ),
    );
    const app = createApp({
      config,
      telephony,
      realtime: createRealtimeMock(),
      elevenLabs,
    });

    const response = await request(app)
      .post("/api/dashboard/calls")
      .set("X-LipePay-Dashboard", "local")
      .send({
        to: "+5571999999999",
        settings: {
          ...createCallSettings("elevenlabs"),
          elevenlabs: {
            voiceId: "voice_library",
            voiceSource: "library",
            voiceOwnerId: "owner_brazilian_voice_123456",
            voiceName: "Voz Brasileira Feminina",
            stability: 0.55,
            speed: 0.95,
            similarityBoost: 0.85,
          },
        },
      });

    expect(response.status).toBe(409);
    expect(response.body.error).toContain("Voices → Write");
    expect(telephony.createCall).not.toHaveBeenCalled();
  });

  it("exige cabeçalho local nas ações mutáveis do dashboard", async () => {
    const app = createApp({
      config: createConfig(),
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
    });

    const response = await request(app)
      .post("/api/dashboard/calls")
      .send({ to: "+5571999999999" });

    expect(response.status).toBe(403);
    expect(response.body).toEqual({ error: "Origem não autorizada." });
  });

  it("encerra uma chamada ativa pelo dashboard", async () => {
    const telephony = createTelephonyMock();
    const app = createApp({
      config: createConfig(),
      telephony,
      realtime: createRealtimeMock(),
    });
    const callSid = `CA${"1".repeat(32)}`;

    const response = await request(app)
      .post(`/api/dashboard/calls/${callSid}/end`)
      .set("X-LipePay-Dashboard", "local");

    expect(response.status).toBe(200);
    expect(telephony.endCall).toHaveBeenCalledWith(callSid);
    expect(response.body).toEqual({
      callSid,
      status: "completed",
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
        "https://voice.example.test/twilio/connect-agent?leadId=lead-test",
      statusCallbackUrl:
        "https://voice.example.test/twilio/call-status",
      timeLimitSeconds: 180,
    });
  });

  it("cria uma chamada interna assinada de forma idempotente", async () => {
    const config = createConfig();
    const telephony = createTelephonyMock();
    const app = createApp({
      config,
      telephony,
      realtime: createRealtimeMock(),
    });
    const payload = {
      operationId: "vop_aaaaaaaaaaaaaaaaaaaaaaaa",
      attemptId: "cat_bbbbbbbbbbbbbbbbbbbbbbbb",
      to: "+5571999999999",
      leadId: "cat_bbbbbbbbbbbbbbbbbbbbbbbb",
      firstName: "Ana",
      instructions:
        "Confirme o comparecimento com clareza, sem solicitar dados clínicos.",
    };
    const rawBody = JSON.stringify(payload);
    const timestamp = new Date().toISOString();
    const signature = gatewaySignature(
      rawBody,
      timestamp,
      config.gatewaySharedSecret,
    );

    const first = await request(app)
      .post("/internal/v1/calls")
      .set("Content-Type", "application/json")
      .set("Idempotency-Key", "4cb17cae-5f6e-4acd-980d-4bbcc35c41e0")
      .set("X-LPvoz-Timestamp", timestamp)
      .set("X-LPvoz-Signature", signature)
      .send(rawBody);
    const second = await request(app)
      .post("/internal/v1/calls")
      .set("Content-Type", "application/json")
      .set("Idempotency-Key", "4cb17cae-5f6e-4acd-980d-4bbcc35c41e0")
      .set("X-LPvoz-Timestamp", timestamp)
      .set("X-LPvoz-Signature", signature)
      .send(rawBody);

    expect(first.status).toBe(202);
    expect(second.status).toBe(202);
    expect(second.body).toEqual(first.body);
    expect(telephony.createCall).toHaveBeenCalledTimes(1);
    expect(telephony.createCall).toHaveBeenCalledWith(
      expect.objectContaining({
        twimlUrl:
          "https://voice.example.test/twilio/connect-agent?leadId=cat_bbbbbbbbbbbbbbbbbbbbbbbb&operationId=vop_aaaaaaaaaaaaaaaaaaaaaaaa&attemptId=cat_bbbbbbbbbbbbbbbbbbbbbbbb",
        statusCallbackUrl:
          "https://voice.example.test/twilio/call-status?operationId=vop_aaaaaaaaaaaaaaaaaaaaaaaa&attemptId=cat_bbbbbbbbbbbbbbbbbbbbbbbb",
      }),
    );
  });

  it("recupera do Rails o contexto perdido antes de responder o TwiML", async () => {
    const controlPlane = createControlPlaneMock();
    vi.mocked(controlPlane.fetchCallContext).mockResolvedValue({
      operationId: "vop_aaaaaaaaaaaaaaaaaaaaaaaa",
      attemptId: "cat_bbbbbbbbbbbbbbbbbbbbbbbb",
      leadId: "cat_bbbbbbbbbbbbbbbbbbbbbbbb",
      to: "+5571999999999",
      firstName: "Ana",
      instructions:
        "Confirme o comparecimento sem solicitar informações clínicas.",
    });
    const app = createApp({
      config: createConfig(),
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
      controlPlane,
      leadStore: new LeadContextStore(),
    });

    const response = await request(app)
      .post(
        "/twilio/connect-agent?leadId=cat_bbbbbbbbbbbbbbbbbbbbbbbb&operationId=vop_aaaaaaaaaaaaaaaaaaaaaaaa&attemptId=cat_bbbbbbbbbbbbbbbbbbbbbbbb",
      )
      .send({});

    expect(response.status).toBe(200);
    expect(controlPlane.fetchCallContext).toHaveBeenCalledWith({
      operationId: "vop_aaaaaaaaaaaaaaaaaaaaaaaa",
      attemptId: "cat_bbbbbbbbbbbbbbbbbbbbbbbb",
    });
    expect(response.text).toContain("<Parameter name=\"leadId\"");
    expect(response.text).toContain("operationId");
  });

  it("rejeita assinatura interna inválida", async () => {
    const app = createApp({
      config: createConfig(),
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
    });

    const response = await request(app)
      .post("/internal/v1/calls")
      .set("Content-Type", "application/json")
      .set("Idempotency-Key", "4cb17cae-5f6e-4acd-980d-4bbcc35c41e0")
      .set("X-LPvoz-Timestamp", new Date().toISOString())
      .set("X-LPvoz-Signature", "sha256=invalid")
      .send(JSON.stringify({ to: "+5571999999999" }));

    expect(response.status).toBe(401);
  });

  it("lista vozes OpenAI do Voice Lab com HMAC válido", async () => {
    const config = createConfig();
    const app = createApp({
      config,
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
    });
    const rawBody = "";
    const timestamp = new Date().toISOString();
    const signature = gatewaySignature(
      rawBody,
      timestamp,
      config.gatewaySharedSecret,
    );

    const response = await request(app)
      .get("/internal/v1/voice_lab/openai/voices")
      .set("X-LPvoz-Timestamp", timestamp)
      .set("X-LPvoz-Signature", signature);

    expect(response.status).toBe(200);
    expect(response.body.ok).toBe(true);
    expect(response.body.voices).toEqual(
      expect.arrayContaining([
        expect.objectContaining({
          id: "marin",
          label: expect.stringContaining("Marin"),
        }),
      ]),
    );
  });

  it("rejeita catálogo de vozes do Voice Lab sem assinatura", async () => {
    const app = createApp({
      config: createConfig(),
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
    });

    const response = await request(app).get(
      "/internal/v1/voice_lab/openai/voices",
    );

    expect(response.status).toBe(401);
  });

  it("gera preview OpenAI do Voice Lab com HMAC", async () => {
    const config = createConfig();
    const realtime = createRealtimeMock();
    vi.mocked(realtime.generateVoicePreview).mockResolvedValue({
      audio: Buffer.from("fake"),
      contentType: "audio/mpeg",
    });
    const app = createApp({
      config,
      telephony: createTelephonyMock(),
      realtime,
    });
    const payload = {
      voice: "marin",
      text: "Olá, este é um teste de voz da LipePay para ouvir.",
      speed: 1,
      format: "mp3",
    };
    const rawBody = JSON.stringify(payload);
    const timestamp = new Date().toISOString();
    const signature = gatewaySignature(
      rawBody,
      timestamp,
      config.gatewaySharedSecret,
    );

    const response = await request(app)
      .post("/internal/v1/voice_lab/openai/preview")
      .set("Content-Type", "application/json")
      .set("X-LPvoz-Timestamp", timestamp)
      .set("X-LPvoz-Signature", signature)
      .send(rawBody);

    expect(response.status).toBe(200);
    expect(response.type).toContain("audio/mpeg");
    expect(realtime.generateVoicePreview).toHaveBeenCalledWith({
      voice: "marin",
      text: "Olá, este é um teste de voz da LipePay para ouvir.",
      speed: 1,
      format: "mp3",
    });
  });

  it("aceita settings parciais na chamada interna assinada", async () => {
    const config = createConfig();
    const telephony = createTelephonyMock();
    const leadStore = new LeadContextStore();
    const app = createApp({
      config,
      telephony,
      realtime: createRealtimeMock(),
      leadStore,
    });
    const payload = {
      operationId: "vop_aaaaaaaaaaaaaaaaaaaaaaaa",
      attemptId: "cat_bbbbbbbbbbbbbbbbbbbbbbbb",
      to: "+5571999999999",
      leadId: "cat_bbbbbbbbbbbbbbbbbbbbbbbb",
      settings: {
        provider: "openai",
        voice: "cedar",
      },
    };
    const rawBody = JSON.stringify(payload);
    const timestamp = new Date().toISOString();
    const signature = gatewaySignature(
      rawBody,
      timestamp,
      config.gatewaySharedSecret,
    );

    const response = await request(app)
      .post("/internal/v1/calls")
      .set("Content-Type", "application/json")
      .set("Idempotency-Key", "partial-settings-key-001")
      .set("X-LPvoz-Timestamp", timestamp)
      .set("X-LPvoz-Signature", signature)
      .send(rawBody);

    expect(response.status).toBe(202);
    expect(telephony.createCall).toHaveBeenCalledTimes(1);
    expect(leadStore.get("cat_bbbbbbbbbbbbbbbbbbbbbbbb")).toMatchObject({
      settings: {
        provider: "openai",
        voice: "cedar",
      },
    });
  });

  it("publica o status Twilio normalizado no plano de controle", async () => {
    const controlPlane = createControlPlaneMock();
    const app = createApp({
      config: createConfig(),
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
      controlPlane,
    });

    const response = await request(app)
      .post(
        "/twilio/call-status?operationId=vop_aaaaaaaaaaaaaaaaaaaaaaaa&attemptId=cat_bbbbbbbbbbbbbbbbbbbbbbbb",
      )
      .type("form")
      .send({
        CallSid: "CA123",
        CallStatus: "no-answer",
        SequenceNumber: "4",
        CallDuration: "18",
      });

    expect(response.status).toBe(204);
    expect(controlPlane.publishEvent).toHaveBeenCalledWith(
      expect.objectContaining({
        event_id: "twilio_CA123_4_no_answer",
        event_type: "call.no_answer",
        operation_id: "vop_aaaaaaaaaaaaaaaaaaaaaaaa",
        attempt_id: "cat_bbbbbbbbbbbbbbbbbbbbbbbb",
        source: "twilio",
        data: { duration_seconds: 18 },
      }),
    );
  });

  it("gera TwiML com Media Stream bidirecional", async () => {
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
      .post("/twilio/connect-agent?leadId=lead-sip")
      .type("form")
      .send({ CallSid: "CA123" });

    expect(response.status).toBe(200);
    expect(response.type).toContain("text/xml");
    expect(response.text).toContain("<Connect>");
    expect(response.text).toContain(
      'url="wss://voice.example.test/twilio/media-stream"',
    );
    expect(response.text).toContain(
      '<Parameter name="leadId" value="lead-sip"/>',
    );
    expect(response.text).toContain("<Hangup/>");
    expect(response.text).not.toContain("<Sip>");
  });

  it("mantém SIP TLS como transporte opcional", async () => {
    const config = createConfig({ voiceTransport: "sip" });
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
      .post("/twilio/connect-agent?leadId=lead-sip")
      .type("form")
      .send({ CallSid: "CA123" });

    expect(response.status).toBe(200);
    expect(response.type).toContain("text/xml");
    expect(response.text).toContain(
      "sip:proj_test123@sip.api.openai.com;transport=tls",
    );
    expect(response.text).toContain("x-lead-id=lead-sip");
    expect(response.text).not.toContain("<Say");
    expect(response.text).toContain("<Dial");
    expect(response.text).toContain(
      'action="https://voice.example.test/twilio/dial-status"',
    );
  });

  it("registra o resultado da ponte SIP e encerra a chamada", async () => {
    const info = vi.spyOn(console, "info").mockImplementation(() => {});
    const app = createApp({
      config: createConfig(),
      telephony: createTelephonyMock(),
      realtime: createRealtimeMock(),
    });

    const response = await request(app)
      .post("/twilio/dial-status")
      .type("form")
      .send({
        CallSid: "CAparent",
        DialCallSid: "CAchild",
        DialCallStatus: "failed",
        DialSipResponseCode: "487",
      });

    expect(response.status).toBe(200);
    expect(response.type).toContain("text/xml");
    expect(response.text).toContain("<Hangup/>");
    expect(info).toHaveBeenCalledWith(
      "Resultado da ponte SIP Twilio/OpenAI.",
      {
        parentCallSid: "CAparent",
        childCallSid: "CAchild",
        dialCallStatus: "failed",
        sipResponseCode: "487",
      },
    );
    info.mockRestore();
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

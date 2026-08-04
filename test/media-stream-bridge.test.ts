import { EventEmitter } from "node:events";
import { describe, expect, it, vi } from "vitest";
import WebSocket from "ws";
import type { AppConfig } from "../src/config.js";
import type { ControlPlaneGateway } from "../src/contracts.js";
import { LeadContextStore } from "../src/domain.js";
import { TwilioRealtimeMediaBridge } from "../src/media-stream-bridge.js";

class FakeWebSocket extends EventEmitter {
  readyState: number = WebSocket.OPEN;
  readonly sent: string[] = [];
  closedWith: { code?: number; reason?: string } | undefined;

  send(data: string): void {
    this.sent.push(data);
  }

  close(code?: number, reason?: string): void {
    this.readyState = WebSocket.CLOSED;
    this.closedWith = {
      ...(code === undefined ? {} : { code }),
      ...(reason === undefined ? {} : { reason }),
    };
  }

  emitJson(value: object): void {
    this.emit("message", Buffer.from(JSON.stringify(value)));
  }
}

function createConfig(): AppConfig {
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
  };
}

function parseSent(socket: FakeWebSocket): unknown[] {
  return socket.sent.map((message) => JSON.parse(message));
}

describe("TwilioRealtimeMediaBridge", () => {
  it("encaminha áudio PCMU nos dois sentidos e limpa áudio ao interromper", () => {
    const twilioSocket = new FakeWebSocket();
    const openAISocket = new FakeWebSocket();
    const leadStore = new LeadContextStore();
    const factory = vi.fn(
      (_url: string, _headers: Record<string, string>) =>
        openAISocket as unknown as WebSocket,
    );
    leadStore.set({
      id: "lead-media",
      to: "+5571999999999",
      firstName: "Fillype",
      createdAt: Date.now(),
    });

    const bridge = new TwilioRealtimeMediaBridge({
      config: createConfig(),
      telephony: {
        validateWebhook: vi.fn().mockReturnValue(true),
      },
      leadStore,
      openAISocketFactory: factory,
    });

    bridge.handleTwilioConnection(
      twilioSocket as unknown as WebSocket,
    );
    twilioSocket.emitJson({
      event: "start",
      streamSid: "MZstream",
      start: {
        streamSid: "MZstream",
        callSid: "CAcall",
        customParameters: {
          leadId: "lead-media",
        },
        mediaFormat: {
          encoding: "audio/x-mulaw",
          sampleRate: 8_000,
          channels: 1,
        },
      },
    });

    expect(factory).toHaveBeenCalledOnce();
    expect(factory.mock.calls[0]?.[0]).toBe(
      "wss://api.openai.com/v1/realtime?model=gpt-realtime-2.1",
    );
    expect(factory.mock.calls[0]?.[1]).toMatchObject({
      Authorization: "Bearer openai-api-key-for-tests",
      "OpenAI-Safety-Identifier": expect.stringMatching(/^[a-f0-9]{64}$/),
    });

    openAISocket.emit("open");
    twilioSocket.emitJson({
      event: "media",
      media: {
        payload: "caller-audio",
      },
    });

    const sessionUpdate = parseSent(openAISocket)[0];
    expect(sessionUpdate).toMatchObject({
      type: "session.update",
      session: {
        output_modalities: ["audio"],
        audio: {
          input: {
            format: { type: "audio/pcmu" },
            turn_detection: {
              type: "server_vad",
              threshold: 0.65,
              create_response: true,
              interrupt_response: true,
            },
          },
          output: {
            format: { type: "audio/pcmu" },
            voice: "marin",
          },
        },
      },
    });

    openAISocket.emitJson({ type: "session.updated" });
    expect(parseSent(openAISocket)).toEqual(
      expect.arrayContaining([
        {
          type: "input_audio_buffer.append",
          audio: "caller-audio",
        },
        {
          type: "response.create",
          response: {
            instructions: expect.stringContaining(
              "Inicie a conversa agora",
            ),
          },
        },
      ]),
    );

    openAISocket.emitJson({
      type: "response.output_audio.delta",
      delta: "assistant-audio",
    });
    openAISocket.emitJson({
      type: "input_audio_buffer.speech_started",
    });

    expect(parseSent(twilioSocket)).toEqual([
      {
        event: "media",
        streamSid: "MZstream",
        media: {
          payload: "assistant-audio",
        },
      },
      {
        event: "clear",
        streamSid: "MZstream",
      },
    ]);

    twilioSocket.emitJson({ event: "stop" });
    expect(openAISocket.closedWith).toEqual({
      code: 1000,
      reason: "Chamada Twilio encerrada",
    });
  });

  it("rejeita Stream sem lead válido", () => {
    const twilioSocket = new FakeWebSocket();
    const factory = vi.fn(
      (_url: string, _headers: Record<string, string>) =>
        new FakeWebSocket() as unknown as WebSocket,
    );
    const bridge = new TwilioRealtimeMediaBridge({
      config: createConfig(),
      telephony: {
        validateWebhook: vi.fn().mockReturnValue(true),
      },
      leadStore: new LeadContextStore(),
      openAISocketFactory: factory,
    });

    bridge.handleTwilioConnection(
      twilioSocket as unknown as WebSocket,
    );
    twilioSocket.emitJson({
      event: "start",
      streamSid: "MZstream",
      start: {
        streamSid: "MZstream",
        callSid: "CAcall",
        customParameters: {
          leadId: "missing-lead",
        },
        mediaFormat: {
          encoding: "audio/x-mulaw",
          sampleRate: 8_000,
          channels: 1,
        },
      },
    });

    expect(factory).not.toHaveBeenCalled();
    expect(twilioSocket.closedWith).toEqual({
      code: 1008,
      reason: "Lead inválido",
    });
  });

  it("aplica ajustes de áudio e Semantic VAD específicos da chamada", () => {
    const twilioSocket = new FakeWebSocket();
    const openAISocket = new FakeWebSocket();
    const leadStore = new LeadContextStore();
    const factory = vi.fn(
      (_url: string, _headers: Record<string, string>) =>
        openAISocket as unknown as WebSocket,
    );
    leadStore.set({
      id: "lead-settings",
      to: "+5571999999999",
      createdAt: Date.now(),
      settings: {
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
      },
    });

    const bridge = new TwilioRealtimeMediaBridge({
      config: createConfig(),
      telephony: {
        validateWebhook: vi.fn().mockReturnValue(true),
      },
      leadStore,
      openAISocketFactory: factory,
    });

    bridge.handleTwilioConnection(
      twilioSocket as unknown as WebSocket,
    );
    twilioSocket.emitJson({
      event: "start",
      streamSid: "MZsettings",
      start: {
        streamSid: "MZsettings",
        callSid: "CAsettings",
        customParameters: {
          leadId: "lead-settings",
        },
        mediaFormat: {
          encoding: "audio/x-mulaw",
          sampleRate: 8_000,
          channels: 1,
        },
      },
    });

    expect(factory.mock.calls[0]?.[0]).toBe(
      "wss://api.openai.com/v1/realtime?model=gpt-realtime-2.1-mini",
    );

    openAISocket.emit("open");
    expect(parseSent(openAISocket)[0]).toMatchObject({
      type: "session.update",
      session: {
        model: "gpt-realtime-2.1-mini",
        reasoning: {
          effort: "low",
        },
        audio: {
          input: {
            noise_reduction: {
              type: "near_field",
            },
            turn_detection: {
              type: "semantic_vad",
              eagerness: "low",
              create_response: true,
              interrupt_response: false,
            },
          },
          output: {
            voice: "cedar",
            speed: 0.9,
          },
        },
      },
    });
  });

  it("publica uma classificação estruturada solicitada pelo agente", async () => {
    const twilioSocket = new FakeWebSocket();
    const openAISocket = new FakeWebSocket();
    const leadStore = new LeadContextStore();
    const controlPlane: ControlPlaneGateway = {
      publishEvent: vi.fn().mockResolvedValue(undefined),
      fetchCallContext: vi.fn().mockResolvedValue(undefined),
    };
    leadStore.set({
      id: "lead-outcome",
      to: "+5571999999999",
      operationId: `vop_${"a".repeat(24)}`,
      attemptId: `cat_${"b".repeat(24)}`,
      createdAt: Date.now(),
    });
    const bridge = new TwilioRealtimeMediaBridge({
      config: createConfig(),
      telephony: { validateWebhook: vi.fn().mockReturnValue(true) },
      leadStore,
      controlPlane,
      openAISocketFactory: () => openAISocket as unknown as WebSocket,
    });

    bridge.handleTwilioConnection(twilioSocket as unknown as WebSocket);
    twilioSocket.emitJson({
      event: "start",
      streamSid: "MZoutcome",
      start: {
        streamSid: "MZoutcome",
        callSid: "CAoutcome",
        customParameters: { leadId: "lead-outcome" },
        mediaFormat: {
          encoding: "audio/x-mulaw",
          sampleRate: 8_000,
          channels: 1,
        },
      },
    });
    openAISocket.emit("open");
    expect(parseSent(openAISocket)[0]).toMatchObject({
      session: {
        tools: [
          expect.objectContaining({
            type: "function",
            name: "record_call_outcome",
          }),
        ],
      },
    });

    openAISocket.emitJson({
      type: "response.done",
      response: {
        output: [
          {
            type: "function_call",
            name: "record_call_outcome",
            call_id: "call_outcome_1",
            arguments: JSON.stringify({
              classification: "confirmed",
              identity_status: "confirmed",
              summary: "Comparecimento confirmado.",
              collected_data: { appointment_confirmed: true },
              confidence: 0.96,
              needs_review: false,
              next_action: "end",
            }),
          },
        ],
      },
    });

    await vi.waitFor(() => {
      expect(controlPlane.publishEvent).toHaveBeenCalledWith(
        expect.objectContaining({
          event_id: "openai_call_outcome_1_outcome",
          event_type: "call.outcome_submitted",
          operation_id: `vop_${"a".repeat(24)}`,
          attempt_id: `cat_${"b".repeat(24)}`,
          data: expect.objectContaining({ classification: "confirmed" }),
        }),
      );
    });
    expect(parseSent(openAISocket)).toEqual(
      expect.arrayContaining([
        expect.objectContaining({
          type: "conversation.item.create",
          item: expect.objectContaining({
            type: "function_call_output",
            call_id: "call_outcome_1",
          }),
        }),
      ]),
    );
  });
});

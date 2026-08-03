import { createHash } from "node:crypto";
import type { IncomingMessage, Server } from "node:http";
import type { Duplex } from "node:stream";
import WebSocket, { WebSocketServer } from "ws";
import type { AppConfig } from "./config.js";
import type { ControlPlaneGateway, TelephonyGateway } from "./contracts.js";
import { callOutcomeSchema, LeadContextStore } from "./domain.js";
import {
  buildAgentInstructions,
  openingInstructions,
} from "./prompt.js";

type OpenAISocketFactory = (
  url: string,
  headers: Record<string, string>,
) => WebSocket;

type TwilioMediaMessage = {
  event?: string;
  streamSid?: string;
  media?: {
    payload?: string;
  };
  start?: {
    streamSid?: string;
    callSid?: string;
    customParameters?: Record<string, string>;
    mediaFormat?: {
      encoding?: string;
      sampleRate?: number;
      channels?: number;
    };
  };
};

type OpenAIRealtimeEvent = {
  type?: string;
  delta?: string;
  response?: {
    output?: Array<{
      type?: string;
      name?: string;
      call_id?: string;
      arguments?: string;
    }>;
  };
  error?: {
    code?: string;
    message?: string;
  };
};

type MediaStreamBridgeOptions = {
  config: AppConfig;
  telephony: Pick<TelephonyGateway, "validateWebhook">;
  leadStore: LeadContextStore;
  controlPlane?: ControlPlaneGateway;
  openAISocketFactory?: OpenAISocketFactory;
};

const MAX_QUEUED_MEDIA_CHUNKS = 250;

export class TwilioRealtimeMediaBridge {
  readonly #config: AppConfig;
  readonly #telephony: Pick<TelephonyGateway, "validateWebhook">;
  readonly #leadStore: LeadContextStore;
  readonly #controlPlane: ControlPlaneGateway | undefined;
  readonly #openAISocketFactory: OpenAISocketFactory;
  readonly #webSocketServer = new WebSocketServer({ noServer: true });
  readonly #openAISockets = new Set<WebSocket>();
  #server: Server | undefined;

  constructor(options: MediaStreamBridgeOptions) {
    this.#config = options.config;
    this.#telephony = options.telephony;
    this.#leadStore = options.leadStore;
    this.#controlPlane = options.controlPlane;
    this.#openAISocketFactory =
      options.openAISocketFactory ??
      ((url, headers) => new WebSocket(url, { headers }));

    this.#webSocketServer.on("connection", (socket) => {
      this.handleTwilioConnection(socket);
    });
  }

  attach(server: Server): void {
    if (this.#server !== undefined) {
      throw new Error("A ponte Media Streams já está anexada a um servidor.");
    }

    this.#server = server;
    server.on("upgrade", this.#handleUpgrade);
  }

  close(): void {
    if (this.#server !== undefined) {
      this.#server.off("upgrade", this.#handleUpgrade);
      this.#server = undefined;
    }

    for (const socket of this.#webSocketServer.clients) {
      socket.close(1001, "Servidor encerrando");
    }
    for (const socket of this.#openAISockets) {
      socket.close(1001, "Servidor encerrando");
    }

    this.#webSocketServer.close();
  }

  handleTwilioConnection(twilioSocket: WebSocket): void {
    let openAISocket: WebSocket | undefined;
    let streamSid: string | undefined;
    let callSid: string | undefined;
    let realtimeReady = false;
    let greetingSent = false;
    let closed = false;
    const queuedMedia: string[] = [];
    const processedFunctionCalls = new Set<string>();

    const sendToOpenAI = (event: object) => {
      if (
        openAISocket !== undefined &&
        openAISocket.readyState === WebSocket.OPEN
      ) {
        openAISocket.send(JSON.stringify(event));
      }
    };

    const sendToTwilio = (event: object) => {
      if (twilioSocket.readyState === WebSocket.OPEN) {
        twilioSocket.send(JSON.stringify(event));
      }
    };

    const closeSockets = (
      source: "twilio" | "openai" | "bridge",
    ) => {
      if (closed) {
        return;
      }
      closed = true;

      if (
        source !== "twilio" &&
        twilioSocket.readyState < WebSocket.CLOSING
      ) {
        twilioSocket.close(1011, "Sessão Realtime encerrada");
      }
      if (
        source !== "openai" &&
        openAISocket !== undefined &&
        openAISocket.readyState < WebSocket.CLOSING
      ) {
        openAISocket.close(1000, "Chamada Twilio encerrada");
      }
    };

    const connectToOpenAI = async (
      leadId: string,
      currentCallSid: string,
      operationId?: string,
      attemptId?: string,
    ) => {
      let lead = this.#leadStore.get(leadId);
      if (
        lead === undefined &&
        operationId !== undefined &&
        attemptId !== undefined &&
        this.#controlPlane !== undefined
      ) {
        const recovered = await this.#controlPlane.fetchCallContext({
          operationId,
          attemptId,
        });
        if (recovered !== undefined) {
          this.#leadStore.set({
            ...recovered,
            id: recovered.leadId,
            createdAt: Date.now(),
          });
          lead = this.#leadStore.get(leadId);
        }
      }
      if (lead === undefined) {
        console.error("Media Stream rejeitado por contexto de lead ausente.", {
          callSid: currentCallSid,
        });
        twilioSocket.close(1008, "Lead inválido");
        return;
      }

      const instructions = buildAgentInstructions(
        this.#config.openai.instructions,
        lead,
      );
      const settings = lead.settings;
      const realtimeModel =
        settings?.model ?? this.#config.openai.realtimeModel;
      const voice = settings?.voice ?? this.#config.openai.voice;
      const outputSpeed = settings?.outputSpeed ?? 1;
      const noiseReduction = settings?.noiseReduction ?? "off";
      const vad = settings?.vad ?? {
        type: "server_vad" as const,
        threshold: this.#config.openai.vadThreshold,
        prefixPaddingMs: 300,
        silenceDurationMs: 500,
        idleTimeoutMs: null,
        interruptResponse: true,
      };
      const turnDetection =
        vad.type === "server_vad"
          ? {
              type: "server_vad",
              threshold: vad.threshold,
              prefix_padding_ms: vad.prefixPaddingMs,
              silence_duration_ms: vad.silenceDurationMs,
              idle_timeout_ms: vad.idleTimeoutMs,
              create_response: true,
              interrupt_response: vad.interruptResponse,
            }
          : {
              type: "semantic_vad",
              eagerness: vad.eagerness,
              create_response: true,
              interrupt_response: vad.interruptResponse,
            };
      const safetyIdentifier = createHash("sha256")
        .update(`lipepay:${lead.to}`)
        .digest("hex");
      const realtimeUrl =
        "wss://api.openai.com/v1/realtime?model=" +
        encodeURIComponent(realtimeModel);

      openAISocket = this.#openAISocketFactory(realtimeUrl, {
        Authorization: `Bearer ${this.#config.openai.apiKey}`,
        "OpenAI-Safety-Identifier": safetyIdentifier,
      });
      this.#openAISockets.add(openAISocket);

      openAISocket.on("open", () => {
        sendToOpenAI({
          type: "session.update",
          session: {
            type: "realtime",
            model: realtimeModel,
            output_modalities: ["audio"],
            instructions,
            tools: [callOutcomeTool],
            tool_choice: "auto",
            ...(settings?.reasoningEffort !== undefined &&
            settings.reasoningEffort !== "auto"
              ? {
                  reasoning: {
                    effort: settings.reasoningEffort,
                  },
                }
              : {}),
            audio: {
              input: {
                format: {
                  type: "audio/pcmu",
                },
                noise_reduction:
                  noiseReduction === "off"
                    ? null
                    : { type: noiseReduction },
                turn_detection: turnDetection,
              },
              output: {
                format: {
                  type: "audio/pcmu",
                },
                voice,
                speed: outputSpeed,
              },
            },
          },
        });
      });

      openAISocket.on("message", (data) => {
        let event: OpenAIRealtimeEvent;
        try {
          event = JSON.parse(data.toString()) as OpenAIRealtimeEvent;
        } catch {
          console.warn("Evento Realtime Media Stream inválido.", {
            callSid: currentCallSid,
          });
          return;
        }

        if (event.type === "session.updated") {
          realtimeReady = true;
          for (const payload of queuedMedia.splice(0)) {
            sendToOpenAI({
              type: "input_audio_buffer.append",
              audio: payload,
            });
          }

          if (!greetingSent) {
            greetingSent = true;
            sendToOpenAI({
              type: "response.create",
              response: {
                instructions: openingInstructions,
              },
            });
          }

          console.info("Media Stream conectado ao OpenAI Realtime.", {
            callSid: currentCallSid,
          });
          return;
        }

        if (
          event.type === "response.output_audio.delta" &&
          typeof event.delta === "string" &&
          streamSid !== undefined
        ) {
          sendToTwilio({
            event: "media",
            streamSid,
            media: {
              payload: event.delta,
            },
          });
          return;
        }

        if (event.type === "response.done") {
          const calls = event.response?.output ?? [];
          for (const call of calls) {
            if (
              call.type === "function_call" &&
              call.name === "record_call_outcome" &&
              call.call_id !== undefined &&
              call.arguments !== undefined &&
              !processedFunctionCalls.has(call.call_id)
            ) {
              void this.recordCallOutcome({
                callId: call.call_id,
                rawArguments: call.arguments,
                lead,
                sendToOpenAI,
                processedFunctionCalls,
              });
            }
          }
          return;
        }

        if (
          event.type === "input_audio_buffer.speech_started" &&
          streamSid !== undefined
        ) {
          sendToTwilio({
            event: "clear",
            streamSid,
          });
          return;
        }

        if (event.type === "error") {
          console.error("Evento de erro do Realtime Media Stream.", {
            callSid: currentCallSid,
            code: event.error?.code,
            message: event.error?.message,
          });
          closeSockets("bridge");
        }
      });

      openAISocket.on("unexpected-response", (_request, response) => {
        let responseBody = "";
        response.setEncoding("utf8");
        response.on("data", (chunk: string) => {
          if (responseBody.length < 2_000) {
            responseBody += chunk;
          }
        });
        response.on("end", () => {
          console.error("OpenAI recusou o Media Stream Realtime.", {
            callSid: currentCallSid,
            statusCode: response.statusCode,
            responseBody: responseBody.slice(0, 2_000),
          });
        });
      });

      openAISocket.on("error", (error) => {
        console.error("Falha no Realtime Media Stream.", {
          callSid: currentCallSid,
          message: error.message,
        });
      });

      openAISocket.on("close", (code) => {
        if (openAISocket !== undefined) {
          this.#openAISockets.delete(openAISocket);
        }
        console.info("Realtime Media Stream encerrado.", {
          callSid: currentCallSid,
          code,
        });
        closeSockets("openai");
      });
    };

    twilioSocket.on("message", (data) => {
      let message: TwilioMediaMessage;
      try {
        message = JSON.parse(data.toString()) as TwilioMediaMessage;
      } catch {
        twilioSocket.close(1003, "Mensagem Twilio inválida");
        return;
      }

      if (message.event === "start") {
        const leadId = message.start?.customParameters?.leadId;
        streamSid = message.start?.streamSid ?? message.streamSid;
        callSid = message.start?.callSid;
        const mediaFormat = message.start?.mediaFormat;

        if (
          leadId === undefined ||
          streamSid === undefined ||
          callSid === undefined ||
          mediaFormat?.encoding !== "audio/x-mulaw" ||
          mediaFormat.sampleRate !== 8_000 ||
          mediaFormat.channels !== 1
        ) {
          twilioSocket.close(1008, "Configuração de Stream inválida");
          return;
        }

        console.info("Media Stream Twilio iniciado.", { callSid });
        void connectToOpenAI(
          leadId,
          callSid,
          message.start?.customParameters?.operationId,
          message.start?.customParameters?.attemptId,
        );
        return;
      }

      if (
        message.event === "media" &&
        typeof message.media?.payload === "string"
      ) {
        if (realtimeReady) {
          sendToOpenAI({
            type: "input_audio_buffer.append",
            audio: message.media.payload,
          });
        } else {
          queuedMedia.push(message.media.payload);
          if (queuedMedia.length > MAX_QUEUED_MEDIA_CHUNKS) {
            queuedMedia.shift();
          }
        }
        return;
      }

      if (message.event === "stop") {
        console.info("Media Stream Twilio encerrado.", { callSid });
        closeSockets("twilio");
      }
    });

    twilioSocket.on("error", (error) => {
      console.error("Falha no WebSocket Media Stream da Twilio.", {
        callSid,
        message: error.message,
      });
    });

    twilioSocket.on("close", () => {
      closeSockets("twilio");
    });
  }

  private async recordCallOutcome(input: {
    callId: string;
    rawArguments: string;
    lead: ReturnType<LeadContextStore["get"]>;
    sendToOpenAI: (event: object) => void;
    processedFunctionCalls: Set<string>;
  }): Promise<void> {
    try {
      if (
        input.lead?.operationId === undefined ||
        input.lead.attemptId === undefined ||
        this.#controlPlane === undefined
      ) {
        throw new Error("Contexto durável da operação indisponível.");
      }

      const outcome = callOutcomeSchema.parse(
        JSON.parse(input.rawArguments),
      );
      await this.#controlPlane.publishEvent({
        event_id: `openai_${input.callId}_outcome`,
        event_type: "call.outcome_submitted",
        occurred_at: new Date().toISOString(),
        operation_id: input.lead.operationId,
        attempt_id: input.lead.attemptId,
        source: "voice_gateway",
        data: outcome,
      });
      input.processedFunctionCalls.add(input.callId);
      input.sendToOpenAI({
        type: "conversation.item.create",
        item: {
          type: "function_call_output",
          call_id: input.callId,
          output: JSON.stringify({ recorded: true }),
        },
      });
      input.sendToOpenAI({
        type: "response.create",
        response: {
          instructions: "Agradeça de forma breve e encerre a conversa.",
        },
      });
    } catch (error) {
      console.error("Falha ao registrar resultado estruturado da chamada.", {
        message: error instanceof Error ? error.message : "Erro desconhecido",
      });
      input.sendToOpenAI({
        type: "conversation.item.create",
        item: {
          type: "function_call_output",
          call_id: input.callId,
          output: JSON.stringify({
            recorded: false,
            error: "Resultado inválido ou temporariamente indisponível.",
          }),
        },
      });
    }
  }

  readonly #handleUpgrade = (
    request: IncomingMessage,
    socket: Duplex,
    head: Buffer,
  ) => {
    const requestPath = request.url ?? "/";
    const pathname = new URL(requestPath, "http://localhost").pathname;

    if (pathname !== "/twilio/media-stream") {
      rejectUpgrade(socket, 404, "Not Found");
      return;
    }

    if (this.#config.twilio.validateSignatures) {
      const signatureHeader = request.headers["x-twilio-signature"];
      const signature = Array.isArray(signatureHeader)
        ? signatureHeader[0] ?? ""
        : signatureHeader ?? "";
      const requestUrl =
        createPublicWebSocketBaseUrl(this.#config.publicBaseUrl) +
        requestPath;

      if (
        !this.#telephony.validateWebhook(signature, requestUrl, {})
      ) {
        console.warn("Upgrade Media Stream rejeitado por assinatura inválida.");
        rejectUpgrade(socket, 403, "Forbidden");
        return;
      }
    }

    this.#webSocketServer.handleUpgrade(
      request,
      socket,
      head,
      (webSocket) => {
        this.#webSocketServer.emit("connection", webSocket, request);
      },
    );
  };
}

const callOutcomeTool = {
  type: "function",
  name: "record_call_outcome",
  description:
    "Registra exatamente uma vez o resultado factual da conversa antes de encerrar a ligação.",
  parameters: {
    type: "object",
    additionalProperties: false,
    properties: {
      classification: {
        type: "string",
        enum: [
          "confirmed",
          "reschedule_requested",
          "human_contact_requested",
          "wrong_person",
          "opt_out",
          "declined",
          "needs_review",
        ],
      },
      identity_status: {
        type: "string",
        enum: ["confirmed", "wrong_person", "not_determined"],
      },
      summary: { type: "string" },
      collected_data: { type: "object", additionalProperties: true },
      confidence: { type: ["number", "null"], minimum: 0, maximum: 1 },
      needs_review: { type: "boolean" },
      next_action: {
        type: "string",
        enum: ["end", "human_handoff", "request_whatsapp"],
      },
    },
    required: [
      "classification",
      "identity_status",
      "summary",
      "collected_data",
      "needs_review",
      "next_action",
    ],
  },
} as const;

function createPublicWebSocketBaseUrl(publicBaseUrl: string): string {
  const url = new URL(publicBaseUrl);
  url.protocol = url.protocol === "https:" ? "wss:" : "ws:";
  return url.toString().replace(/\/+$/, "");
}

function rejectUpgrade(
  socket: Duplex,
  statusCode: number,
  statusText: string,
): void {
  socket.write(
    `HTTP/1.1 ${statusCode} ${statusText}\r\n` +
      "Connection: close\r\n" +
      "Content-Length: 0\r\n" +
      "\r\n",
  );
  socket.destroy();
}

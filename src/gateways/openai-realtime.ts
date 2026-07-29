import OpenAI from "openai";
import WebSocket from "ws";
import type {
  AcceptRealtimeCallInput,
  RealtimeGateway,
} from "../contracts.js";

export class OpenAIRealtimeGateway implements RealtimeGateway {
  readonly #client: OpenAI;
  readonly #apiKey: string;
  readonly #sockets = new Map<string, WebSocket>();
  readonly #pendingGreetings = new Set<string>();

  constructor(apiKey: string, webhookSecret: string) {
    this.#apiKey = apiKey;
    this.#client = new OpenAI({
      apiKey,
      webhookSecret,
    });
  }

  async unwrapWebhook(
    rawBody: string,
    headers: Record<string, string | string[] | undefined>,
  ): Promise<unknown> {
    return this.#client.webhooks.unwrap(rawBody, headers);
  }

  async acceptCall(
    callId: string,
    input: AcceptRealtimeCallInput,
  ): Promise<void> {
    const settings = input.settings;
    const vad = settings?.vad;
    const turnDetection =
      vad === undefined
        ? undefined
        : vad.type === "server_vad"
          ? {
              type: "server_vad" as const,
              threshold: vad.threshold,
              prefix_padding_ms: vad.prefixPaddingMs,
              silence_duration_ms: vad.silenceDurationMs,
              idle_timeout_ms: vad.idleTimeoutMs,
              create_response: true,
              interrupt_response: vad.interruptResponse,
            }
          : {
              type: "semantic_vad" as const,
              eagerness: vad.eagerness,
              create_response: true,
              interrupt_response: vad.interruptResponse,
            };

    await this.#client.realtime.calls.accept(callId, {
      type: "realtime",
      model: input.model,
      instructions: input.instructions,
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
          ...(settings?.noiseReduction === undefined ||
          settings.noiseReduction === "off"
            ? {}
            : {
                noise_reduction: {
                  type: settings.noiseReduction,
                },
              }),
          ...(turnDetection === undefined
            ? {}
            : { turn_detection: turnDetection }),
        },
        output: {
          voice: input.voice,
          ...(settings?.outputSpeed === undefined
            ? {}
            : { speed: settings.outputSpeed }),
        },
      },
    });
  }

  startGreeting(callId: string, instructions: string): void {
    if (this.#pendingGreetings.has(callId)) {
      return;
    }

    this.#pendingGreetings.add(callId);
    this.#connectGreetingSocket(callId, instructions, 0);
  }

  #connectGreetingSocket(
    callId: string,
    instructions: string,
    attempt: number,
  ): void {
    const socket = new WebSocket(
      `wss://api.openai.com/v1/realtime?call_id=${encodeURIComponent(callId)}`,
      {
        headers: {
          Authorization: `Bearer ${this.#apiKey}`,
          "OpenAI-Beta": "realtime=v1",
        },
      },
    );
    let retryScheduled = false;

    this.#sockets.set(callId, socket);

    socket.on("open", () => {
      socket.send(
        JSON.stringify({
          type: "response.create",
          response: {
            instructions,
          },
        }),
      );
      console.info("Realtime conectado e saudação enviada.", { callId });
    });

    socket.on("unexpected-response", (_request, response) => {
      const retryDelaysMs = [50, 100, 200, 400, 800, 1_200];

      if (
        response.statusCode === 404 &&
        attempt < retryDelaysMs.length
      ) {
        const delayMs = retryDelaysMs[attempt]!;
        retryScheduled = true;
        response.resume();

        if (this.#sockets.get(callId) === socket) {
          this.#sockets.delete(callId);
        }

        console.warn("Sessão Realtime ainda indisponível; tentando novamente.", {
          callId,
          attempt: attempt + 1,
          delayMs,
        });

        setTimeout(() => {
          this.#connectGreetingSocket(
            callId,
            instructions,
            attempt + 1,
          );
        }, delayMs);
        return;
      }

      let responseBody = "";
      response.setEncoding("utf8");
      response.on("data", (chunk: string) => {
        if (responseBody.length < 2_000) {
          responseBody += chunk;
        }
      });
      response.on("end", () => {
        console.error("OpenAI recusou o WebSocket Realtime.", {
          callId,
          statusCode: response.statusCode,
          responseBody: responseBody.slice(0, 2_000),
        });
      });
    });

    socket.on("message", (data) => {
      try {
        const event = JSON.parse(data.toString()) as {
          type?: string;
          error?: { code?: string; message?: string };
        };

        if (event.type === "error") {
          console.error("Evento de erro do Realtime.", {
            callId,
            code: event.error?.code,
            message: event.error?.message,
          });
        }
      } catch {
        console.warn("Evento Realtime não pôde ser interpretado.", { callId });
      }
    });

    socket.on("error", (error) => {
      if (!retryScheduled) {
        console.error("Falha no WebSocket Realtime.", {
          callId,
          message: error.message,
        });
      }
    });

    socket.on("close", (code) => {
      if (this.#sockets.get(callId) === socket) {
        this.#sockets.delete(callId);
      }
      if (!retryScheduled) {
        this.#pendingGreetings.delete(callId);
      }
      console.info("WebSocket Realtime encerrado.", { callId, code });
    });
  }
}

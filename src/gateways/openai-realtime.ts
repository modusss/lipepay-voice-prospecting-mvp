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
    await this.#client.realtime.calls.accept(callId, {
      type: "realtime",
      model: input.model,
      instructions: input.instructions,
      audio: {
        output: {
          voice: input.voice,
        },
      },
    });
  }

  startGreeting(callId: string, instructions: string): void {
    if (this.#sockets.has(callId)) {
      return;
    }

    const socket = new WebSocket(
      `wss://api.openai.com/v1/realtime?call_id=${encodeURIComponent(callId)}`,
      {
        headers: {
          Authorization: `Bearer ${this.#apiKey}`,
        },
      },
    );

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
      console.error("Falha no WebSocket Realtime.", {
        callId,
        message: error.message,
      });
    });

    socket.on("close", (code) => {
      this.#sockets.delete(callId);
      console.info("WebSocket Realtime encerrado.", { callId, code });
    });
  }
}

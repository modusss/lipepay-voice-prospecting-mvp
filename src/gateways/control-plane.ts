import type {
  ControlPlaneEvent,
  ControlPlaneGateway,
  RecoveredCallContext,
} from "../contracts.js";
import { signPayload } from "../signature.js";

export class HttpControlPlaneGateway implements ControlPlaneGateway {
  readonly #callbackUrl: string;
  readonly #contextUrl: string;
  readonly #sharedSecret: string;

  constructor(
    callbackUrl: string,
    contextUrl: string,
    sharedSecret: string,
  ) {
    this.#callbackUrl = callbackUrl;
    this.#contextUrl = contextUrl;
    this.#sharedSecret = sharedSecret;
  }

  async publishEvent(event: ControlPlaneEvent): Promise<void> {
    const rawBody = JSON.stringify(event);
    const timestamp = new Date().toISOString();
    const response = await fetch(this.#callbackUrl, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-lpvoz-timestamp": timestamp,
        "x-lpvoz-signature": signPayload(
          rawBody,
          timestamp,
          this.#sharedSecret,
        ),
      },
      body: rawBody,
      signal: AbortSignal.timeout(10_000),
    });

    if (!response.ok) {
      throw new Error(
        `Plano de controle recusou evento com HTTP ${response.status}.`,
      );
    }
  }

  async fetchCallContext(input: {
    operationId: string;
    attemptId: string;
  }): Promise<RecoveredCallContext | undefined> {
    const rawBody = JSON.stringify({
      operation_id: input.operationId,
      attempt_id: input.attemptId,
    });
    const timestamp = new Date().toISOString();
    const response = await fetch(this.#contextUrl, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-lpvoz-timestamp": timestamp,
        "x-lpvoz-signature": signPayload(
          rawBody,
          timestamp,
          this.#sharedSecret,
        ),
      },
      body: rawBody,
      signal: AbortSignal.timeout(10_000),
    });

    if (response.status === 404) return undefined;
    if (!response.ok) {
      throw new Error(
        `Plano de controle recusou contexto com HTTP ${response.status}.`,
      );
    }

    return (await response.json()) as RecoveredCallContext;
  }
}

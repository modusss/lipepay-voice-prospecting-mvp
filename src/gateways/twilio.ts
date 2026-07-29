import twilio from "twilio";
import type {
  CreatedTwilioCall,
  CreateTwilioCallInput,
  TelephonyGateway,
} from "../contracts.js";

export class TwilioGateway implements TelephonyGateway {
  readonly #client: ReturnType<typeof twilio>;
  readonly #authToken: string;

  constructor(accountSid: string, authToken: string) {
    this.#client = twilio(accountSid, authToken);
    this.#authToken = authToken;
  }

  async createCall(
    input: CreateTwilioCallInput,
  ): Promise<CreatedTwilioCall> {
    const call = await this.#client.calls.create({
      to: input.to,
      from: input.from,
      url: input.twimlUrl,
      method: "POST",
      statusCallback: input.statusCallbackUrl,
      statusCallbackMethod: "POST",
      statusCallbackEvent: ["initiated", "ringing", "answered", "completed"],
      timeLimit: input.timeLimitSeconds,
    });

    return {
      sid: call.sid,
      status: call.status,
    };
  }

  async endCall(callSid: string): Promise<CreatedTwilioCall> {
    const call = await this.#client.calls(callSid).update({
      status: "completed",
    });

    return {
      sid: call.sid,
      status: call.status,
    };
  }

  validateWebhook(
    signature: string,
    url: string,
    parameters: Record<string, string>,
  ): boolean {
    return twilio.validateRequest(
      this.#authToken,
      signature,
      url,
      parameters,
    );
  }
}

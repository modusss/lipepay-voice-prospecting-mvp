export type CreateTwilioCallInput = {
  to: string;
  from: string;
  twimlUrl: string;
  statusCallbackUrl: string;
  timeLimitSeconds: number;
};

export type CreatedTwilioCall = {
  sid: string;
  status: string;
};

export interface TelephonyGateway {
  createCall(input: CreateTwilioCallInput): Promise<CreatedTwilioCall>;
  validateWebhook(
    signature: string,
    url: string,
    parameters: Record<string, string>,
  ): boolean;
}

export type AcceptRealtimeCallInput = {
  model: string;
  voice: string;
  instructions: string;
};

export interface RealtimeGateway {
  unwrapWebhook(
    rawBody: string,
    headers: Record<string, string | string[] | undefined>,
  ): Promise<unknown>;
  acceptCall(
    callId: string,
    input: AcceptRealtimeCallInput,
  ): Promise<void>;
  startGreeting(callId: string, instructions: string): void;
}

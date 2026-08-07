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
  endCall(callSid: string): Promise<CreatedTwilioCall>;
  validateWebhook(
    signature: string,
    url: string,
    parameters: Record<string, string>,
  ): boolean;
}

export type RegisterElevenLabsCallInput = {
  from: string;
  to: string;
  instructions: string;
  firstMessage: string;
  settings?: {
    voiceId?: string;
    llm?: string;
    stability?: number;
    speed?: number;
    similarityBoost?: number;
    keywords?: string[];
    softTimeoutMessage?: string;
  };
};

export type ElevenLabsVoiceOption = {
  id: string;
  name: string;
  accent: "brazilian";
  gender: "female" | "male" | "neutral";
  locale: "pt-BR";
  previewUrl?: string;
  source: "account" | "library";
  publicOwnerId?: string;
};

export type ImportElevenLabsVoiceInput = {
  voiceId: string;
  publicOwnerId: string;
  name: string;
};

export type VoicePreviewFormat = "mp3" | "opus";

export type GenerateElevenLabsPreviewInput = {
  voiceId: string;
  text: string;
  modelId: string;
  stability: number;
  speed: number;
  similarityBoost: number;
  style: number;
  format: VoicePreviewFormat;
};

export type GeneratedElevenLabsPreview = {
  audio: Uint8Array;
  contentType: string;
};

export type ElevenLabsOptions = {
  voices: ElevenLabsVoiceOption[];
  llms: Array<{
    id: string;
    label: string;
  }>;
  defaults: {
    voiceId?: string;
    llm?: string;
    ttsModelId: string;
    stability: number;
    speed: number;
    similarityBoost: number;
  };
};

export interface ElevenLabsGateway {
  registerTwilioCall(
    input: RegisterElevenLabsCallInput,
  ): Promise<string>;
  getOptions(): Promise<ElevenLabsOptions>;
  importSharedVoice(input: ImportElevenLabsVoiceInput): Promise<string>;
  generateVoicePreview(
    input: GenerateElevenLabsPreviewInput,
  ): Promise<GeneratedElevenLabsPreview>;
}

export type AcceptRealtimeCallInput = {
  model: string;
  voice: string;
  instructions: string;
  settings?: CallSettings;
};

export type GenerateOpenAIVoicePreviewInput = {
  voice: string;
  text: string;
  speed: number;
  format: VoicePreviewFormat;
};

export type GeneratedVoicePreview = {
  audio: Uint8Array;
  contentType: string;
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
  generateVoicePreview(
    input: GenerateOpenAIVoicePreviewInput,
  ): Promise<GeneratedVoicePreview>;
  startGreeting(callId: string, instructions: string): void;
}

export type ControlPlaneEvent = {
  event_id: string;
  event_type: string;
  occurred_at: string;
  operation_id: string;
  attempt_id: string;
  source: "twilio" | "voice_gateway";
  data: Record<string, unknown>;
};

export type RecoveredCallContext = {
  operationId: string;
  attemptId: string;
  leadId: string;
  to: string;
  firstName?: string;
  instructions?: string;
  settings?: CallSettings;
};

export interface ControlPlaneGateway {
  publishEvent(event: ControlPlaneEvent): Promise<void>;
  fetchCallContext(input: {
    operationId: string;
    attemptId: string;
  }): Promise<RecoveredCallContext | undefined>;
}
import type { CallSettings } from "./domain.js";

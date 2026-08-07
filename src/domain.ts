import { z } from "zod";

export const OPENAI_REALTIME_VOICES = [
  "alloy",
  "ash",
  "ballad",
  "coral",
  "echo",
  "sage",
  "shimmer",
  "verse",
  "marin",
  "cedar",
] as const;

const realtimeVoiceSchema = z.enum(OPENAI_REALTIME_VOICES);

const serverVadSchema = z.object({
  type: z.literal("server_vad"),
  threshold: z.number().min(0).max(1),
  prefixPaddingMs: z.number().int().min(100).max(1_000),
  silenceDurationMs: z.number().int().min(200).max(2_000),
  idleTimeoutMs: z.number().int().min(5_000).max(60_000).nullable(),
  interruptResponse: z.boolean(),
});

const semanticVadSchema = z.object({
  type: z.literal("semantic_vad"),
  eagerness: z.enum(["low", "medium", "high", "auto"]),
  interruptResponse: z.boolean(),
});

const elevenLabsSettingsSchema = z.object({
  voiceId: z
    .string()
    .regex(/^[A-Za-z0-9_-]{8,64}$/)
    .optional(),
  voiceSource: z.enum(["account", "library"]).optional(),
  voiceOwnerId: z
    .string()
    .regex(/^[A-Za-z0-9_-]{16,128}$/)
    .optional(),
  voiceName: z.string().trim().min(1).max(120).optional(),
  llm: z.string().trim().min(1).max(120).optional(),
  stability: z.number().min(0).max(1).optional().default(0.5),
  speed: z.number().min(0.7).max(2).optional().default(1),
  similarityBoost: z.number().min(0).max(1).optional().default(0.8),
  firstMessage: z.string().trim().min(10).max(500).optional(),
  keywords: z
    .array(z.string().trim().min(1).max(50))
    .max(20)
    .optional(),
  softTimeoutMessage: z.string().trim().min(1).max(200).optional(),
}).superRefine((settings, context) => {
  if (
    settings.voiceSource === "library" &&
    (settings.voiceId === undefined ||
      settings.voiceOwnerId === undefined ||
      settings.voiceName === undefined)
  ) {
    context.addIssue({
      code: "custom",
      path: ["voiceId"],
      message:
        "A voz da biblioteca precisa de ID, proprietário e nome.",
    });
  }
});

export const elevenLabsPreviewSchema = z
  .object({
    voiceId: z.string().regex(/^[A-Za-z0-9_-]{8,64}$/),
    voiceSource: z.enum(["account", "library"]),
    voiceOwnerId: z
      .string()
      .regex(/^[A-Za-z0-9_-]{16,128}$/)
      .optional(),
    voiceName: z.string().trim().min(1).max(120),
    text: z.string().trim().min(1).max(1_200),
    modelId: z.string().trim().min(1).max(120),
    stability: z.number().min(0).max(1),
    speed: z.number().min(0.7).max(2),
    similarityBoost: z.number().min(0).max(1),
    style: z.number().min(0).max(1),
    format: z.enum(["mp3", "opus"]).default("mp3"),
  })
  .superRefine((preview, context) => {
    if (
      preview.voiceSource === "library" &&
      preview.voiceOwnerId === undefined
    ) {
      context.addIssue({
        code: "custom",
        path: ["voiceOwnerId"],
        message: "A voz da biblioteca precisa do proprietário.",
      });
    }
  });

export const openAIPreviewSchema = z.object({
  voice: realtimeVoiceSchema,
  text: z.string().trim().min(1).max(1_200),
  speed: z.number().min(0.25).max(4),
  format: z.enum(["mp3", "opus"]).default("mp3"),
});

export const callSettingsSchema = z.object({
  provider: z.enum(["openai", "elevenlabs"]).default("openai"),
  voice: realtimeVoiceSchema.optional(),
  model: z.enum(["gpt-realtime-2.1", "gpt-realtime-2.1-mini"]).optional(),
  maxCallDurationSeconds: z.number().int().min(30).max(900).optional(),
  outputSpeed: z.number().min(0.25).max(1.5).optional(),
  reasoningEffort: z
    .enum(["auto", "minimal", "low", "medium", "high"])
    .optional(),
  noiseReduction: z.enum(["off", "near_field", "far_field"]).optional(),
  elevenlabs: elevenLabsSettingsSchema.optional(),
  vad: z
    .discriminatedUnion("type", [serverVadSchema, semanticVadSchema])
    .optional(),
});

export type CallSettings = z.infer<typeof callSettingsSchema>;

export const outboundCallSchema = z.object({
  to: z.string().regex(/^\+[1-9]\d{7,14}$/, {
    message: "Use o formato E.164, por exemplo +5571999999999.",
  }),
  leadId: z
    .string()
    .regex(/^[A-Za-z0-9_-]{1,64}$/)
    .optional(),
  firstName: z.string().trim().min(1).max(80).optional(),
  instructions: z.string().trim().min(40).max(12_000).optional(),
  settings: callSettingsSchema.optional(),
});

export type OutboundCallRequest = z.infer<typeof outboundCallSchema>;

export const internalOutboundCallSchema = outboundCallSchema.extend({
  operationId: z.string().regex(/^vop_[a-f0-9]{24}$/),
  attemptId: z.string().regex(/^cat_[a-f0-9]{24}$/),
});

export const callOutcomeSchema = z.object({
  classification: z.enum([
    "confirmed",
    "reschedule_requested",
    "human_contact_requested",
    "wrong_person",
    "opt_out",
    "declined",
    "needs_review",
  ]),
  identity_status: z.enum([
    "confirmed",
    "wrong_person",
    "not_determined",
  ]),
  summary: z.string().trim().min(1).max(2_000),
  collected_data: z.record(z.string(), z.unknown()).default({}),
  confidence: z.number().min(0).max(1).nullable().optional(),
  needs_review: z.boolean(),
  next_action: z.enum([
    "end",
    "human_handoff",
    "request_whatsapp",
  ]),
});

export type CallOutcome = z.infer<typeof callOutcomeSchema>;

export type InternalOutboundCallRequest = z.infer<
  typeof internalOutboundCallSchema
>;

export type LeadContext = {
  id: string;
  to: string;
  operationId?: string;
  attemptId?: string;
  firstName?: string;
  instructions?: string;
  settings?: CallSettings;
  createdAt: number;
};

export class LeadContextStore {
  readonly #items = new Map<string, LeadContext>();
  readonly #ttlMs: number;

  constructor(ttlMs = 60 * 60 * 1_000) {
    this.#ttlMs = ttlMs;
  }

  set(context: LeadContext): void {
    this.#removeExpired();
    this.#items.set(context.id, context);
  }

  get(id: string): LeadContext | undefined {
    this.#removeExpired();
    return this.#items.get(id);
  }

  #removeExpired(): void {
    const cutoff = Date.now() - this.#ttlMs;

    for (const [id, item] of this.#items.entries()) {
      if (item.createdAt < cutoff) {
        this.#items.delete(id);
      }
    }
  }
}

export function createLeadId(): string {
  return crypto.randomUUID();
}

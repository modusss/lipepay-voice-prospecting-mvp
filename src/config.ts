import "dotenv/config";
import { z } from "zod";

const booleanFromEnv = z
  .enum(["true", "false"])
  .transform((value) => value === "true");

const optionalSecret = (minimumLength: number) =>
  z.preprocess(
    (value) =>
      typeof value === "string" && value.trim().length === 0
        ? undefined
        : value,
    z.string().min(minimumLength).optional(),
  );

const envSchema = z
  .object({
    HOST: z.ipv4().default("127.0.0.1"),
    PORT: z.coerce.number().int().min(1).max(65_535).default(3000),
    PUBLIC_BASE_URL: z.string().url(),
    INTERNAL_API_TOKEN: z.string().min(24),
    VOICE_GATEWAY_SHARED_SECRET: z.string().min(32),
    CONTROL_PLANE_CALLBACK_URL: z.preprocess(
      (value) =>
        typeof value === "string" && value.trim().length === 0
          ? undefined
          : value,
      z.string().url().optional(),
    ),
    MAX_CALL_DURATION_SECONDS: z.coerce
      .number()
      .int()
      .min(30)
      .max(900)
      .default(180),
    VOICE_TRANSPORT: z
      .enum(["media-stream", "sip"])
      .default("media-stream"),
    TEST_MODE: booleanFromEnv.default(true),
    TEST_DESTINATION_ALLOWLIST: z.string().default(""),

    TWILIO_ACCOUNT_SID: z.string().regex(/^AC[a-fA-F0-9]{32}$/),
    TWILIO_AUTH_TOKEN: z.string().min(20),
    TWILIO_PHONE_NUMBER: z.string().regex(/^\+[1-9]\d{7,14}$/),
    TWILIO_VALIDATE_SIGNATURES: booleanFromEnv.default(true),

    OPENAI_API_KEY: z.string().min(20),
    OPENAI_PROJECT_ID: z.string().regex(/^proj_[A-Za-z0-9_-]+$/),
    OPENAI_WEBHOOK_SECRET: z.string().min(16),
    OPENAI_REALTIME_MODEL: z.string().default("gpt-realtime-2.1"),
    OPENAI_VAD_THRESHOLD: z.coerce
      .number()
      .min(0)
      .max(1)
      .default(0.65),
    OPENAI_VOICE: z
      .enum([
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
      ])
      .default("marin"),

    ELEVENLABS_API_KEY: optionalSecret(20),
    ELEVENLABS_AGENT_ID: optionalSecret(8),

    AGENT_INSTRUCTIONS: z.string().min(40),
  })
  .superRefine((env, context) => {
    if (
      env.TEST_MODE &&
      env.TEST_DESTINATION_ALLOWLIST.split(",").every(
        (value) => value.trim().length === 0,
      )
    ) {
      context.addIssue({
        code: "custom",
        path: ["TEST_DESTINATION_ALLOWLIST"],
        message: "Informe ao menos um número quando TEST_MODE=true.",
      });
    }

    if (
      (env.ELEVENLABS_API_KEY === undefined) !==
      (env.ELEVENLABS_AGENT_ID === undefined)
    ) {
      context.addIssue({
        code: "custom",
        path: ["ELEVENLABS_API_KEY"],
        message:
          "Informe ELEVENLABS_API_KEY e ELEVENLABS_AGENT_ID juntos.",
      });
    }
  });

export type AppConfig = {
  host: string;
  port: number;
  publicBaseUrl: string;
  internalApiToken: string;
  gatewaySharedSecret: string;
  controlPlane?: {
    callbackUrl: string;
    contextUrl: string;
  };
  maxCallDurationSeconds: number;
  voiceTransport: "media-stream" | "sip";
  testMode: boolean;
  testDestinationAllowlist: ReadonlySet<string>;
  twilio: {
    accountSid: string;
    authToken: string;
    phoneNumber: string;
    validateSignatures: boolean;
  };
  openai: {
    apiKey: string;
    projectId: string;
    webhookSecret: string;
    realtimeModel: string;
    vadThreshold: number;
    voice:
      | "alloy"
      | "ash"
      | "ballad"
      | "coral"
      | "echo"
      | "sage"
      | "shimmer"
      | "verse"
      | "marin"
      | "cedar";
    instructions: string;
  };
  elevenLabs?: {
    apiKey: string;
    agentId: string;
  };
};

export function loadConfig(
  source: NodeJS.ProcessEnv = process.env,
): AppConfig {
  const env = envSchema.parse(source);

  return {
    host: env.HOST,
    port: env.PORT,
    publicBaseUrl: env.PUBLIC_BASE_URL.replace(/\/+$/, ""),
    internalApiToken: env.INTERNAL_API_TOKEN,
    gatewaySharedSecret: env.VOICE_GATEWAY_SHARED_SECRET,
    ...(env.CONTROL_PLANE_CALLBACK_URL === undefined
      ? {}
      : {
          controlPlane: {
            callbackUrl: env.CONTROL_PLANE_CALLBACK_URL,
            contextUrl: env.CONTROL_PLANE_CALLBACK_URL.replace(
              /voice_events\/?$/,
              "call_contexts",
            ),
          },
        }),
    maxCallDurationSeconds: env.MAX_CALL_DURATION_SECONDS,
    voiceTransport: env.VOICE_TRANSPORT,
    testMode: env.TEST_MODE,
    testDestinationAllowlist: new Set(
      env.TEST_DESTINATION_ALLOWLIST.split(",")
        .map((value) => value.trim())
        .filter(Boolean),
    ),
    twilio: {
      accountSid: env.TWILIO_ACCOUNT_SID,
      authToken: env.TWILIO_AUTH_TOKEN,
      phoneNumber: env.TWILIO_PHONE_NUMBER,
      validateSignatures: env.TWILIO_VALIDATE_SIGNATURES,
    },
    openai: {
      apiKey: env.OPENAI_API_KEY,
      projectId: env.OPENAI_PROJECT_ID,
      webhookSecret: env.OPENAI_WEBHOOK_SECRET,
      realtimeModel: env.OPENAI_REALTIME_MODEL,
      vadThreshold: env.OPENAI_VAD_THRESHOLD,
      voice: env.OPENAI_VOICE,
      instructions: env.AGENT_INSTRUCTIONS,
    },
    ...(env.ELEVENLABS_API_KEY !== undefined &&
    env.ELEVENLABS_AGENT_ID !== undefined
      ? {
          elevenLabs: {
            apiKey: env.ELEVENLABS_API_KEY,
            agentId: env.ELEVENLABS_AGENT_ID,
          },
        }
      : {}),
  };
}

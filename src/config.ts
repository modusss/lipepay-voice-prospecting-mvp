import "dotenv/config";
import { z } from "zod";

const booleanFromEnv = z
  .enum(["true", "false"])
  .transform((value) => value === "true");

const envSchema = z
  .object({
    PORT: z.coerce.number().int().min(1).max(65_535).default(3000),
    PUBLIC_BASE_URL: z.string().url(),
    INTERNAL_API_TOKEN: z.string().min(24),
    MAX_CALL_DURATION_SECONDS: z.coerce
      .number()
      .int()
      .min(30)
      .max(900)
      .default(180),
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
  });

export type AppConfig = {
  port: number;
  publicBaseUrl: string;
  internalApiToken: string;
  maxCallDurationSeconds: number;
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
};

export function loadConfig(
  source: NodeJS.ProcessEnv = process.env,
): AppConfig {
  const env = envSchema.parse(source);

  return {
    port: env.PORT,
    publicBaseUrl: env.PUBLIC_BASE_URL.replace(/\/+$/, ""),
    internalApiToken: env.INTERNAL_API_TOKEN,
    maxCallDurationSeconds: env.MAX_CALL_DURATION_SECONDS,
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
      voice: env.OPENAI_VOICE,
      instructions: env.AGENT_INSTRUCTIONS,
    },
  };
}

import { timingSafeEqual } from "node:crypto";
import express, {
  type NextFunction,
  type Request,
  type Response,
} from "express";
import twilio from "twilio";
import { ZodError } from "zod";
import type { AppConfig } from "./config.js";
import type {
  RealtimeGateway,
  TelephonyGateway,
} from "./contracts.js";
import {
  createLeadId,
  LeadContextStore,
  outboundCallSchema,
} from "./domain.js";
import {
  buildAgentInstructions,
  openingInstructions,
} from "./prompt.js";

type Dependencies = {
  config: AppConfig;
  telephony: TelephonyGateway;
  realtime: RealtimeGateway;
  leadStore?: LeadContextStore;
};

type IncomingRealtimeEvent = {
  id?: string;
  type?: string;
  data?: {
    call_id?: string;
    sip_headers?: Array<{ name?: string; value?: string }>;
  };
};

export function createApp(dependencies: Dependencies) {
  const { config, telephony, realtime } = dependencies;
  const leadStore = dependencies.leadStore ?? new LeadContextStore();
  const processedWebhookIds = new Set<string>();
  const app = express();

  app.disable("x-powered-by");
  app.set("trust proxy", 1);

  app.get("/health", (_request, response) => {
    response.json({
      ok: true,
      service: "lipepay-voice-prospecting-mvp",
      testMode: config.testMode,
    });
  });

  app.post(
    "/openai/webhook",
    express.text({ type: "application/json", limit: "256kb" }),
    async (request, response, next) => {
      try {
        const rawBody =
          typeof request.body === "string"
            ? request.body
            : JSON.stringify(request.body);
        const event = (await realtime.unwrapWebhook(
          rawBody,
          request.headers,
        )) as IncomingRealtimeEvent;

        if (event.id !== undefined && processedWebhookIds.has(event.id)) {
          response.sendStatus(200);
          return;
        }

        if (event.type !== "realtime.call.incoming") {
          response.sendStatus(200);
          return;
        }

        const callId = event.data?.call_id;
        if (callId === undefined || callId.length === 0) {
          response.status(400).json({ error: "Webhook sem call_id." });
          return;
        }

        const leadId = getSipHeader(event, "x-lead-id");
        const lead = leadId === undefined ? undefined : leadStore.get(leadId);
        const instructions = buildAgentInstructions(
          config.openai.instructions,
          lead,
        );

        await realtime.acceptCall(callId, {
          model: config.openai.realtimeModel,
          voice: config.openai.voice,
          instructions,
        });

        if (event.id !== undefined) {
          processedWebhookIds.add(event.id);
        }

        realtime.startGreeting(callId, openingInstructions);
        response.sendStatus(200);
      } catch (error) {
        next(error);
      }
    },
  );

  app.use(express.urlencoded({ extended: false, limit: "64kb" }));
  app.use(express.json({ limit: "64kb" }));

  app.post(
    "/api/calls",
    requireInternalToken(config.internalApiToken),
    async (request, response, next) => {
      try {
        const input = outboundCallSchema.parse(request.body);

        if (
          config.testMode &&
          !config.testDestinationAllowlist.has(input.to)
        ) {
          response.status(403).json({
            error:
              "Número bloqueado pelo TEST_MODE. Adicione-o à allowlist.",
          });
          return;
        }

        const leadId = input.leadId ?? createLeadId();
        leadStore.set({
          id: leadId,
          to: input.to,
          ...(input.firstName === undefined
            ? {}
            : { firstName: input.firstName }),
          createdAt: Date.now(),
        });

        const query = new URLSearchParams({ leadId });
        const call = await telephony.createCall({
          to: input.to,
          from: config.twilio.phoneNumber,
          twimlUrl: `${config.publicBaseUrl}/twilio/connect-openai?${query.toString()}`,
          statusCallbackUrl: `${config.publicBaseUrl}/twilio/call-status`,
          timeLimitSeconds: config.maxCallDurationSeconds,
        });

        response.status(202).json({
          callSid: call.sid,
          status: call.status,
          leadId,
        });
      } catch (error) {
        next(error);
      }
    },
  );

  app.post(
    "/twilio/connect-openai",
    validateTwilioWebhook(config, telephony),
    (request, response) => {
      const leadId =
        typeof request.query.leadId === "string"
          ? request.query.leadId
          : undefined;

      if (
        leadId === undefined ||
        !/^[A-Za-z0-9_-]{1,64}$/.test(leadId) ||
        leadStore.get(leadId) === undefined
      ) {
        response.status(400).type("text/plain").send("Lead inválido.");
        return;
      }

      const voiceResponse = new twilio.twiml.VoiceResponse();
      const dial = voiceResponse.dial({
        answerOnBridge: true,
        timeout: 20,
        timeLimit: config.maxCallDurationSeconds,
      });
      const sipQuery = new URLSearchParams({
        "x-lead-id": leadId,
      });
      const sipUri =
        `sip:${config.openai.projectId}@sip.api.openai.com` +
        `;transport=tls;region=br1?${sipQuery.toString()}`;

      dial.sip(sipUri);
      response.type("text/xml").send(voiceResponse.toString());
    },
  );

  app.post(
    "/twilio/call-status",
    validateTwilioWebhook(config, telephony),
    (request, response) => {
      console.info("Status de chamada Twilio.", {
        callSid: request.body.CallSid,
        callStatus: request.body.CallStatus,
      });
      response.sendStatus(204);
    },
  );

  app.use(
    (
      error: unknown,
      _request: Request,
      response: Response,
      _next: NextFunction,
    ) => {
      if (error instanceof ZodError) {
        response.status(400).json({
          error: "Requisição inválida.",
          issues: error.issues.map((issue) => ({
            path: issue.path.join("."),
            message: issue.message,
          })),
        });
        return;
      }

      console.error("Erro não tratado.", {
        message: error instanceof Error ? error.message : "Erro desconhecido",
      });
      response.status(500).json({ error: "Erro interno." });
    },
  );

  return app;
}

function requireInternalToken(expectedToken: string) {
  return (request: Request, response: Response, next: NextFunction) => {
    const authorization = request.header("authorization");
    const token = authorization?.startsWith("Bearer ")
      ? authorization.slice("Bearer ".length)
      : "";

    if (!safeTokenEquals(token, expectedToken)) {
      response.status(401).json({ error: "Não autorizado." });
      return;
    }

    next();
  };
}

function safeTokenEquals(actual: string, expected: string): boolean {
  const actualBuffer = Buffer.from(actual);
  const expectedBuffer = Buffer.from(expected);

  return (
    actualBuffer.length === expectedBuffer.length &&
    timingSafeEqual(actualBuffer, expectedBuffer)
  );
}

function validateTwilioWebhook(
  config: AppConfig,
  telephony: TelephonyGateway,
) {
  return (request: Request, response: Response, next: NextFunction) => {
    if (!config.twilio.validateSignatures) {
      next();
      return;
    }

    const signature = request.header("x-twilio-signature") ?? "";
    const requestUrl = `${config.publicBaseUrl}${request.originalUrl}`;
    const parameters = normalizeFormParameters(request.body);

    if (!telephony.validateWebhook(signature, requestUrl, parameters)) {
      response.status(403).type("text/plain").send("Assinatura inválida.");
      return;
    }

    next();
  };
}

function normalizeFormParameters(value: unknown): Record<string, string> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    return {};
  }

  return Object.fromEntries(
    Object.entries(value).flatMap(([key, item]) =>
      typeof item === "string" ? [[key, item]] : [],
    ),
  );
}

function getSipHeader(
  event: IncomingRealtimeEvent,
  name: string,
): string | undefined {
  return event.data?.sip_headers?.find(
    (header) => header.name?.toLowerCase() === name.toLowerCase(),
  )?.value;
}

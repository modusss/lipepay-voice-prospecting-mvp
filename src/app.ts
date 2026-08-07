import { timingSafeEqual } from "node:crypto";
import { resolve } from "node:path";
import express, {
  type NextFunction,
  type Request,
  type Response,
} from "express";
import twilio from "twilio";
import { ZodError } from "zod";
import {
  CallCommandStore,
  IdempotencyConflictError,
} from "./call-command-store.js";
import { CallHistoryStore } from "./call-history.js";
import type { AppConfig } from "./config.js";
import type {
  ElevenLabsGateway,
  ControlPlaneGateway,
  RealtimeGateway,
  TelephonyGateway,
} from "./contracts.js";
import {
  createLeadId,
  elevenLabsPreviewSchema,
  internalOutboundCallSchema,
  LeadContextStore,
  OPENAI_REALTIME_VOICES,
  openAIPreviewSchema,
  type InternalOutboundCallRequest,
  outboundCallSchema,
  type OutboundCallRequest,
} from "./domain.js";
import {
  buildAgentInstructions,
  buildOpeningMessage,
  openingInstructions,
} from "./prompt.js";
import { verifyPayloadSignature } from "./signature.js";

type Dependencies = {
  config: AppConfig;
  telephony: TelephonyGateway;
  realtime: RealtimeGateway;
  elevenLabs?: ElevenLabsGateway;
  controlPlane?: ControlPlaneGateway;
  leadStore?: LeadContextStore;
  commandStore?: CallCommandStore;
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
  const { config, telephony, realtime, elevenLabs, controlPlane } = dependencies;
  const leadStore = dependencies.leadStore ?? new LeadContextStore();
  const commandStore = dependencies.commandStore ?? new CallCommandStore();
  const elevenLabsAvailable =
    config.elevenLabs !== undefined && elevenLabs !== undefined;
  const callHistory = new CallHistoryStore();
  const processedWebhookIds = new Set<string>();
  const app = express();
  const dashboardDirectory = resolve(process.cwd(), "public");

  app.disable("x-powered-by");
  app.set("trust proxy", 1);

  app.get("/", requireLocalRequest, (_request, response) => {
    response.redirect("/dashboard");
  });

  app.get("/dashboard", requireLocalRequest, (_request, response) => {
    setDashboardSecurityHeaders(response);
    response.sendFile(resolve(dashboardDirectory, "dashboard.html"));
  });

  app.use(
    "/dashboard-assets",
    requireLocalRequest,
    express.static(dashboardDirectory, {
      etag: false,
      fallthrough: false,
      index: false,
      lastModified: false,
      maxAge: 0,
      setHeaders(response) {
        response.setHeader("Cache-Control", "no-store, max-age=0");
      },
    }),
  );

  app.get("/health", (_request, response) => {
    response.json({
      ok: true,
      service: "lipepay-voice-prospecting-mvp",
      testMode: config.testMode,
      voiceTransport: config.voiceTransport,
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
          model:
            lead?.settings?.model ?? config.openai.realtimeModel,
          voice: lead?.settings?.voice ?? config.openai.voice,
          instructions,
          ...(lead?.settings === undefined
            ? {}
            : { settings: lead.settings }),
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
  app.use(
    express.json({
      limit: "64kb",
      verify(request, _response, buffer) {
        (request as Request & { rawBody?: string }).rawBody =
          buffer.toString("utf8");
      },
    }),
  );

  const initiateCall = async (
    input: OutboundCallRequest | InternalOutboundCallRequest,
  ) => {
    if (
      input.settings?.provider === "elevenlabs" &&
      !elevenLabsAvailable
    ) {
      throw new VoiceProviderUnavailableError(
        "ElevenLabs ainda não está configurado no servidor.",
      );
    }

    let preparedInput = input;
    const selectedElevenLabsVoice = input.settings?.elevenlabs;
    if (
      input.settings?.provider === "elevenlabs" &&
      selectedElevenLabsVoice?.voiceSource === "library" &&
      selectedElevenLabsVoice.voiceId !== undefined &&
      selectedElevenLabsVoice.voiceOwnerId !== undefined &&
      selectedElevenLabsVoice.voiceName !== undefined &&
      elevenLabs !== undefined
    ) {
      try {
        const importedVoiceId = await elevenLabs.importSharedVoice({
          voiceId: selectedElevenLabsVoice.voiceId,
          publicOwnerId: selectedElevenLabsVoice.voiceOwnerId,
          name: selectedElevenLabsVoice.voiceName,
        });
        preparedInput = {
          ...input,
          settings: {
            ...input.settings,
            elevenlabs: {
              ...selectedElevenLabsVoice,
              voiceId: importedVoiceId,
              voiceSource: "account",
            },
          },
        };
      } catch (error) {
        throw new VoiceProviderUnavailableError(
          error instanceof Error
            ? error.message
            : "Não foi possível adicionar a voz brasileira.",
        );
      }
    }

    const leadId = preparedInput.leadId ?? createLeadId();
    leadStore.set({
      id: leadId,
      to: preparedInput.to,
      ...(
        "operationId" in preparedInput
          ? { operationId: preparedInput.operationId }
          : {}
      ),
      ...(
        "attemptId" in preparedInput
          ? { attemptId: preparedInput.attemptId }
          : {}
      ),
      ...(preparedInput.firstName === undefined
        ? {}
        : { firstName: preparedInput.firstName }),
      ...(preparedInput.instructions === undefined
        ? {}
        : { instructions: preparedInput.instructions }),
      ...(preparedInput.settings === undefined
        ? {}
        : { settings: preparedInput.settings }),
      createdAt: Date.now(),
    });

    const query = new URLSearchParams({ leadId });
    if ("operationId" in preparedInput && "attemptId" in preparedInput) {
      query.set("operationId", preparedInput.operationId);
      query.set("attemptId", preparedInput.attemptId);
    }
    const statusCallbackQuery =
      "operationId" in preparedInput && "attemptId" in preparedInput
        ? new URLSearchParams({
            operationId: preparedInput.operationId,
            attemptId: preparedInput.attemptId,
          })
        : undefined;
    const call = await telephony.createCall({
      to: preparedInput.to,
      from: config.twilio.phoneNumber,
      twimlUrl: `${config.publicBaseUrl}/twilio/connect-agent?${query.toString()}`,
      statusCallbackUrl:
        `${config.publicBaseUrl}/twilio/call-status` +
        (statusCallbackQuery === undefined
          ? ""
          : `?${statusCallbackQuery.toString()}`),
      timeLimitSeconds:
        preparedInput.settings?.maxCallDurationSeconds ??
        config.maxCallDurationSeconds,
    });

    callHistory.add({
      callSid: call.sid,
      leadId,
      ...(preparedInput.firstName === undefined
        ? {}
        : { firstName: preparedInput.firstName }),
      to: preparedInput.to,
      status: call.status,
      createdAt: Date.now(),
    });

    return {
      callSid: call.sid,
      status: call.status,
      leadId,
    };
  };

  app.get(
    "/api/dashboard",
    requireLocalRequest,
    (_request, response) => {
      response.set("Cache-Control", "no-store").json({
        ok: true,
        testMode: config.testMode,
        voiceTransport: config.voiceTransport,
        providers: {
          openai: {
            available: true,
          },
          elevenlabs: {
            available: elevenLabsAvailable,
          },
        },
        realtimeModel: config.openai.realtimeModel,
        voice: config.openai.voice,
        vadThreshold: config.openai.vadThreshold,
        maxCallDurationSeconds: config.maxCallDurationSeconds,
        defaultInstructions: config.openai.instructions,
        callDefaults: {
          provider: "openai",
          voice: config.openai.voice,
          model: config.openai.realtimeModel,
          maxCallDurationSeconds: config.maxCallDurationSeconds,
          outputSpeed: 1,
          reasoningEffort: "auto",
          noiseReduction: "off",
          elevenlabs: {
            stability: 0.5,
            speed: 1,
            similarityBoost: 0.8,
          },
          vad: {
            type: "server_vad",
            threshold: config.openai.vadThreshold,
            prefixPaddingMs: 300,
            silenceDurationMs: 500,
            idleTimeoutMs: null,
            interruptResponse: true,
          },
        },
        allowedDestinations: [
          ...config.testDestinationAllowlist.values(),
        ],
        calls: callHistory.list(),
      });
    },
  );

  app.get(
    "/api/dashboard/elevenlabs/options",
    requireLocalRequest,
    async (_request, response) => {
      response.set("Cache-Control", "no-store");
      if (elevenLabs === undefined) {
        response.status(503).json({
          error: "ElevenLabs ainda não está configurado no servidor.",
        });
        return;
      }

      try {
        response.json({
          ok: true,
          ...(await elevenLabs.getOptions()),
        });
      } catch (error) {
        console.error("Falha ao carregar opções do ElevenLabs.", {
          message:
            error instanceof Error ? error.message : "Erro desconhecido",
        });
        response.status(502).json({
          error:
            error instanceof Error
              ? error.message
              : "Não foi possível carregar as opções do ElevenLabs.",
        });
      }
    },
  );

  app.post(
    "/api/dashboard/openai/preview",
    requireLocalRequest,
    requireDashboardMutation,
    async (request, response, next) => {
      try {
        const input = openAIPreviewSchema.parse(request.body);
        const preview = await realtime.generateVoicePreview(input);
        response
          .set({
            "Cache-Control": "no-store",
            "Content-Type": preview.contentType,
          })
          .send(Buffer.from(preview.audio));
      } catch (error) {
        if (error instanceof ZodError) {
          next(error);
          return;
        }
        next(
          new VoiceProviderUnavailableError(
            error instanceof Error
              ? error.message
              : "Não foi possível gerar a amostra da voz OpenAI.",
          ),
        );
      }
    },
  );

  app.post(
    "/api/dashboard/elevenlabs/preview",
    requireLocalRequest,
    requireDashboardMutation,
    async (request, response, next) => {
      try {
        if (elevenLabs === undefined) {
          throw new VoiceProviderUnavailableError(
            "ElevenLabs ainda não está configurado no servidor.",
          );
        }

        const input = elevenLabsPreviewSchema.parse(request.body);
        let voiceId = input.voiceId;
        if (
          input.voiceSource === "library" &&
          input.voiceOwnerId !== undefined
        ) {
          voiceId = await elevenLabs.importSharedVoice({
            voiceId: input.voiceId,
            publicOwnerId: input.voiceOwnerId,
            name: input.voiceName,
          });
        }

        const preview = await elevenLabs.generateVoicePreview({
          voiceId,
          text: input.text,
          modelId: input.modelId,
          stability: input.stability,
          speed: input.speed,
          similarityBoost: input.similarityBoost,
          style: input.style,
          format: input.format,
        });
        response
          .set({
            "Cache-Control": "no-store",
            "Content-Type": preview.contentType,
            "X-LipePay-Voice-Id": voiceId,
          })
          .send(Buffer.from(preview.audio));
      } catch (error) {
        if (error instanceof ZodError) {
          next(error);
          return;
        }
        next(
          new VoiceProviderUnavailableError(
            error instanceof Error
              ? error.message
              : "Não foi possível gerar a amostra da voz.",
          ),
        );
      }
    },
  );

  app.post(
    "/api/dashboard/calls",
    requireLocalRequest,
    requireDashboardMutation,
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

        response.status(202).json(await initiateCall(input));
      } catch (error) {
        next(error);
      }
    },
  );

  app.post(
    "/api/dashboard/calls/:callSid/end",
    requireLocalRequest,
    requireDashboardMutation,
    async (request, response, next) => {
      try {
        const callSid = request.params.callSid;
        if (
          typeof callSid !== "string" ||
          !/^CA[a-fA-F0-9]{32}$/.test(callSid)
        ) {
          response.status(400).json({ error: "Call SID inválido." });
          return;
        }

        const call = await telephony.endCall(callSid);
        callHistory.updateStatus(call.sid, call.status);
        response.json({ callSid: call.sid, status: call.status });
      } catch (error) {
        next(error);
      }
    },
  );

  app.post(
    "/internal/v1/calls",
    requireGatewaySignature(config.gatewaySharedSecret),
    async (request, response, next) => {
      try {
        const idempotencyKey = request.header("idempotency-key") ?? "";
        if (!/^[A-Za-z0-9_-]{8,128}$/.test(idempotencyKey)) {
          response.status(400).json({
            error: "Idempotency-Key ausente ou inválida.",
          });
          return;
        }

        const input = internalOutboundCallSchema.parse(request.body);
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

        const result = await commandStore.execute(
          idempotencyKey,
          input,
          () => initiateCall(input),
        );
        response.status(202).json(result);
      } catch (error) {
        next(error);
      }
    },
  );

  /**
   * ESSENTIAL — Voice Lab catalog for Rails (HMAC).
   * Mirrors dashboard OpenAI voice labels for Portuguese UX.
   */
  app.get(
    "/internal/v1/voice_lab/openai/voices",
    requireGatewaySignature(config.gatewaySharedSecret),
    (_request, response) => {
      response.set("Cache-Control", "no-store");
      response.json({
        ok: true,
        voices: OPENAI_REALTIME_VOICES.map((id) => ({
          id,
          label: openAiRealtimeVoiceLabel(id),
        })),
      });
    },
  );

  /**
   * ESSENTIAL — ElevenLabs options for Rails Voice Lab (HMAC).
   * Same payload as /api/dashboard/elevenlabs/options without local-only gate.
   */
  app.get(
    "/internal/v1/voice_lab/elevenlabs/options",
    requireGatewaySignature(config.gatewaySharedSecret),
    async (_request, response) => {
      response.set("Cache-Control", "no-store");
      if (elevenLabs === undefined) {
        response.status(503).json({
          error: "ElevenLabs ainda não está configurado no servidor.",
        });
        return;
      }

      try {
        response.json({
          ok: true,
          ...(await elevenLabs.getOptions()),
        });
      } catch (error) {
        console.error("Falha ao carregar opções do ElevenLabs (voice lab).", {
          message:
            error instanceof Error ? error.message : "Erro desconhecido",
        });
        response.status(502).json({
          error:
            error instanceof Error
              ? error.message
              : "Não foi possível carregar as opções do ElevenLabs.",
        });
      }
    },
  );

  /**
   * ESSENTIAL — OpenAI TTS preview for Rails Voice Lab (HMAC).
   */
  app.post(
    "/internal/v1/voice_lab/openai/preview",
    requireGatewaySignature(config.gatewaySharedSecret),
    async (request, response, next) => {
      try {
        const input = openAIPreviewSchema.parse(request.body);
        const preview = await realtime.generateVoicePreview(input);
        response
          .set({
            "Cache-Control": "no-store",
            "Content-Type": preview.contentType,
          })
          .send(Buffer.from(preview.audio));
      } catch (error) {
        if (error instanceof ZodError) {
          next(error);
          return;
        }
        next(
          new VoiceProviderUnavailableError(
            error instanceof Error
              ? error.message
              : "Não foi possível gerar a amostra da voz OpenAI.",
          ),
        );
      }
    },
  );

  /**
   * ESSENTIAL — ElevenLabs TTS preview for Rails Voice Lab (HMAC).
   */
  app.post(
    "/internal/v1/voice_lab/elevenlabs/preview",
    requireGatewaySignature(config.gatewaySharedSecret),
    async (request, response, next) => {
      try {
        if (elevenLabs === undefined) {
          throw new VoiceProviderUnavailableError(
            "ElevenLabs ainda não está configurado no servidor.",
          );
        }

        const input = elevenLabsPreviewSchema.parse(request.body);
        let voiceId = input.voiceId;
        if (
          input.voiceSource === "library" &&
          input.voiceOwnerId !== undefined
        ) {
          voiceId = await elevenLabs.importSharedVoice({
            voiceId: input.voiceId,
            publicOwnerId: input.voiceOwnerId,
            name: input.voiceName,
          });
        }

        const preview = await elevenLabs.generateVoicePreview({
          voiceId,
          text: input.text,
          modelId: input.modelId,
          stability: input.stability,
          speed: input.speed,
          similarityBoost: input.similarityBoost,
          style: input.style,
          format: input.format,
        });
        response
          .set({
            "Cache-Control": "no-store",
            "Content-Type": preview.contentType,
            "X-LipePay-Voice-Id": voiceId,
          })
          .send(Buffer.from(preview.audio));
      } catch (error) {
        if (error instanceof ZodError) {
          next(error);
          return;
        }
        next(
          new VoiceProviderUnavailableError(
            error instanceof Error
              ? error.message
              : "Não foi possível gerar a amostra da voz.",
          ),
        );
      }
    },
  );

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

        response.status(202).json(await initiateCall(input));
      } catch (error) {
        next(error);
      }
    },
  );

  app.post(
    ["/twilio/connect-agent", "/twilio/connect-openai"],
    validateTwilioWebhook(config, telephony),
    async (request, response) => {
      const leadId =
        typeof request.query.leadId === "string"
          ? request.query.leadId
          : undefined;
      let lead =
        leadId === undefined ? undefined : leadStore.get(leadId);
      const operationId = queryString(request.query.operationId);
      const attemptId = queryString(request.query.attemptId);
      if (
        lead === undefined &&
        leadId !== undefined &&
        operationId !== undefined &&
        attemptId !== undefined &&
        controlPlane !== undefined
      ) {
        const recovered = await controlPlane.fetchCallContext({
          operationId,
          attemptId,
        });
        if (recovered !== undefined) {
          leadStore.set({
            ...recovered,
            id: recovered.leadId,
            createdAt: Date.now(),
          });
          lead = leadStore.get(leadId);
        }
      }

      if (
        leadId === undefined ||
        !/^[A-Za-z0-9_-]{1,64}$/.test(leadId) ||
        lead === undefined
      ) {
        response.status(400).type("text/plain").send("Lead inválido.");
        return;
      }

      if (lead.settings?.provider === "elevenlabs") {
        if (elevenLabs === undefined) {
          response
            .status(503)
            .type("text/plain")
            .send("ElevenLabs não configurado.");
          return;
        }

        try {
          const twiml = await elevenLabs.registerTwilioCall({
            from: config.twilio.phoneNumber,
            to: lead.to,
            instructions: buildAgentInstructions(
              config.openai.instructions,
              lead,
            ),
            firstMessage:
              lead.settings.elevenlabs?.firstMessage ??
              buildOpeningMessage(lead),
            ...(lead.settings.elevenlabs === undefined
              ? {}
              : {
                  settings: {
                    ...(lead.settings.elevenlabs.voiceId === undefined
                      ? {}
                      : {
                          voiceId:
                            lead.settings.elevenlabs.voiceId,
                        }),
                    ...(lead.settings.elevenlabs.llm === undefined
                      ? {}
                      : { llm: lead.settings.elevenlabs.llm }),
                    stability:
                      lead.settings.elevenlabs.stability,
                    speed: lead.settings.elevenlabs.speed,
                    similarityBoost:
                      lead.settings.elevenlabs.similarityBoost,
                    ...(lead.settings.elevenlabs.keywords === undefined
                      ? {}
                      : {
                          keywords:
                            lead.settings.elevenlabs.keywords,
                        }),
                    ...(lead.settings.elevenlabs
                      .softTimeoutMessage === undefined
                      ? {}
                      : {
                          softTimeoutMessage:
                            lead.settings.elevenlabs
                              .softTimeoutMessage,
                        }),
                  },
                }),
          });
          response.type("text/xml").send(twiml);
        } catch (error) {
          console.error("Falha ao conectar a chamada ao ElevenLabs.", {
            message:
              error instanceof Error
                ? error.message
                : "Erro desconhecido",
          });
          const unavailableResponse = new twilio.twiml.VoiceResponse();
          unavailableResponse.say(
            { language: "pt-BR" },
            "Não foi possível conectar o assistente virtual. Tente novamente mais tarde.",
          );
          unavailableResponse.hangup();
          response
            .type("text/xml")
            .send(unavailableResponse.toString());
        }
        return;
      }

      // Intentionally skip a pre-connect <Say> so the Realtime agent can greet immediately after the media stream connects.
      const voiceResponse = new twilio.twiml.VoiceResponse();

      if (config.voiceTransport === "media-stream") {
        const connect = voiceResponse.connect();
        const stream = connect.stream({
          url: createPublicWebSocketUrl(
            config.publicBaseUrl,
            "/twilio/media-stream",
          ),
        });
        stream.parameter({ name: "leadId", value: leadId });
        if (lead.operationId !== undefined) {
          stream.parameter({ name: "operationId", value: lead.operationId });
        }
        if (lead.attemptId !== undefined) {
          stream.parameter({ name: "attemptId", value: lead.attemptId });
        }
        voiceResponse.hangup();
        response.type("text/xml").send(voiceResponse.toString());
        return;
      }

      const dial = voiceResponse.dial({
        action: `${config.publicBaseUrl}/twilio/dial-status`,
        answerOnBridge: true,
        method: "POST",
        timeout: 20,
        timeLimit: config.maxCallDurationSeconds,
      });
      const sipQuery = new URLSearchParams({
        "x-lead-id": leadId,
      });
      const sipUri =
        `sip:${config.openai.projectId}@sip.api.openai.com` +
        `;transport=tls?${sipQuery.toString()}`;

      dial.sip(sipUri);
      response.type("text/xml").send(voiceResponse.toString());
    },
  );

  app.post(
    "/twilio/dial-status",
    validateTwilioWebhook(config, telephony),
    (request, response) => {
      console.info("Resultado da ponte SIP Twilio/OpenAI.", {
        parentCallSid: request.body.CallSid,
        childCallSid: request.body.DialCallSid,
        dialCallStatus: request.body.DialCallStatus,
        sipResponseCode: request.body.DialSipResponseCode,
      });

      const voiceResponse = new twilio.twiml.VoiceResponse();
      voiceResponse.hangup();
      response.type("text/xml").send(voiceResponse.toString());
    },
  );

  app.post(
    "/twilio/call-status",
    validateTwilioWebhook(config, telephony),
    async (request, response, next) => {
      try {
        console.info("Status de chamada Twilio.", {
          callSid: request.body.CallSid,
          callStatus: request.body.CallStatus,
        });
        const duration =
          typeof request.body.CallDuration === "string" &&
          /^\d+$/.test(request.body.CallDuration)
            ? Number(request.body.CallDuration)
            : undefined;
        if (
          typeof request.body.CallSid === "string" &&
          typeof request.body.CallStatus === "string"
        ) {
          callHistory.updateStatus(
            request.body.CallSid,
            request.body.CallStatus,
            duration,
          );
          await publishCallStatus({
            request,
            ...(controlPlane === undefined ? {} : { controlPlane }),
            callSid: request.body.CallSid,
            callStatus: request.body.CallStatus,
            ...(duration === undefined ? {} : { duration }),
          });
        }
        response.sendStatus(204);
      } catch (error) {
        next(error);
      }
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

      if (error instanceof VoiceProviderUnavailableError) {
        response.status(409).json({ error: error.message });
        return;
      }

      if (error instanceof IdempotencyConflictError) {
        response.status(409).json({ error: error.message });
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

class VoiceProviderUnavailableError extends Error {}

function requireLocalRequest(
  request: Request,
  response: Response,
  next: NextFunction,
) {
  const remoteAddress = request.socket.remoteAddress ?? "";
  const forwardedFor = request.header("x-forwarded-for");
  const isLoopback =
    remoteAddress === "127.0.0.1" ||
    remoteAddress === "::1" ||
    remoteAddress === "::ffff:127.0.0.1";

  if (forwardedFor !== undefined || !isLoopback) {
    response
      .status(403)
      .json({ error: "Dashboard disponível apenas localmente." });
    return;
  }

  next();
}

function requireDashboardMutation(
  request: Request,
  response: Response,
  next: NextFunction,
) {
  if (request.header("x-lipepay-dashboard") !== "local") {
    response.status(403).json({ error: "Origem não autorizada." });
    return;
  }

  next();
}

function setDashboardSecurityHeaders(response: Response): void {
  response.set({
    "Cache-Control": "no-store",
    "Content-Security-Policy":
      "default-src 'self'; base-uri 'none'; form-action 'self'; " +
      "frame-ancestors 'none'; img-src 'self' data:; " +
      "media-src 'self' https: blob:; " +
      "script-src 'self'; style-src 'self'",
    "Referrer-Policy": "no-referrer",
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
  });
}


/**
 * Portuguese labels for OpenAI realtime voices (dashboard parity).
 * @param id - OpenAI realtime voice id
 * @returns Label shown in Voice Lab / dashboard
 */
function openAiRealtimeVoiceLabel(
  id: (typeof OPENAI_REALTIME_VOICES)[number],
): string {
  const labels: Record<(typeof OPENAI_REALTIME_VOICES)[number], string> = {
    marin: "Marin — recomendada",
    cedar: "Cedar — recomendada",
    coral: "Coral",
    sage: "Sage",
    alloy: "Alloy",
    ash: "Ash",
    ballad: "Ballad",
    echo: "Echo",
    shimmer: "Shimmer",
    verse: "Verse",
  };
  return labels[id];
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

function requireGatewaySignature(sharedSecret: string) {
  return (request: Request, response: Response, next: NextFunction) => {
    const rawBody = (request as Request & { rawBody?: string }).rawBody ?? "";
    const timestamp = request.header("x-lpvoz-timestamp") ?? "";
    const signature = request.header("x-lpvoz-signature") ?? "";

    if (
      !verifyPayloadSignature({
        rawBody,
        timestamp,
        signature,
        secret: sharedSecret,
      })
    ) {
      response.status(401).json({
        error: "Assinatura interna inválida ou expirada.",
      });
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

async function publishCallStatus(input: {
  request: Request;
  controlPlane?: ControlPlaneGateway;
  callSid: string;
  callStatus: string;
  duration?: number;
}): Promise<void> {
  if (input.controlPlane === undefined) return;

  const operationId = queryString(input.request.query.operationId);
  const attemptId = queryString(input.request.query.attemptId);
  if (
    operationId === undefined ||
    attemptId === undefined ||
    !/^vop_[a-f0-9]{24}$/.test(operationId) ||
    !/^cat_[a-f0-9]{24}$/.test(attemptId)
  ) {
    return;
  }

  const normalizedStatus = normalizeTwilioStatus(input.callStatus);
  const sequence =
    typeof input.request.body.SequenceNumber === "string" &&
    /^\d+$/.test(input.request.body.SequenceNumber)
      ? input.request.body.SequenceNumber
      : "unknown";
  const data: Record<string, unknown> = {};
  if (input.duration !== undefined) data.duration_seconds = input.duration;
  if (typeof input.request.body.ErrorCode === "string") {
    data.failure_code = input.request.body.ErrorCode;
  }
  if (typeof input.request.body.ErrorMessage === "string") {
    data.failure_reason = input.request.body.ErrorMessage;
  }

  await input.controlPlane.publishEvent({
    event_id: `twilio_${input.callSid}_${sequence}_${normalizedStatus}`,
    event_type: `call.${normalizedStatus}`,
    occurred_at: new Date().toISOString(),
    operation_id: operationId,
    attempt_id: attemptId,
    source: "twilio",
    data,
  });
}

function normalizeTwilioStatus(status: string): string {
  const normalized = status.toLowerCase().replaceAll("-", "_");
  return {
    initiated: "queued",
    queued: "queued",
    ringing: "ringing",
    answered: "in_progress",
    in_progress: "in_progress",
    completed: "completed",
    busy: "busy",
    no_answer: "no_answer",
    canceled: "canceled",
    failed: "failed",
  }[normalized] ?? "failed";
}

function queryString(value: unknown): string | undefined {
  return typeof value === "string" ? value : undefined;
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

function createPublicWebSocketUrl(
  publicBaseUrl: string,
  pathname: string,
): string {
  const url = new URL(pathname, publicBaseUrl);
  url.protocol = url.protocol === "https:" ? "wss:" : "ws:";
  return url.toString();
}

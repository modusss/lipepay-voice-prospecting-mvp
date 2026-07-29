import type {
  ElevenLabsGateway,
  ElevenLabsOptions,
  ElevenLabsVoiceOption,
  RegisterElevenLabsCallInput,
} from "../contracts.js";

const REGISTER_CALL_URL =
  "https://api.elevenlabs.io/v1/convai/twilio/register-call";
const API_BASE_URL = "https://api.elevenlabs.io";

export class ElevenLabsApiGateway implements ElevenLabsGateway {
  readonly #apiKey: string;
  readonly #agentId: string;
  readonly #fetch: typeof fetch;

  constructor(
    apiKey: string,
    agentId: string,
    fetchImplementation: typeof fetch = fetch,
  ) {
    this.#apiKey = apiKey;
    this.#agentId = agentId;
    this.#fetch = fetchImplementation;
  }

  async registerTwilioCall(
    input: RegisterElevenLabsCallInput,
  ): Promise<string> {
    const response = await this.#fetch(REGISTER_CALL_URL, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "xi-api-key": this.#apiKey,
      },
      body: JSON.stringify({
        agent_id: this.#agentId,
        from_number: input.from,
        to_number: input.to,
        direction: "outbound",
        conversation_initiation_client_data: {
          conversation_config_override: {
            ...(input.settings?.keywords === undefined
              ? {}
              : {
                  asr: {
                    keywords: input.settings.keywords,
                  },
                }),
            ...(input.settings?.softTimeoutMessage === undefined
              ? {}
              : {
                  turn: {
                    soft_timeout_config: {
                      message: input.settings.softTimeoutMessage,
                    },
                  },
                }),
            agent: {
              language: "pt",
              prompt: {
                prompt: input.instructions,
                ...(input.settings?.llm === undefined
                  ? {}
                  : { llm: input.settings.llm }),
              },
              first_message: input.firstMessage,
            },
            ...(input.settings === undefined
              ? {}
              : {
                  tts: {
                    ...(input.settings.voiceId === undefined
                      ? {}
                      : { voice_id: input.settings.voiceId }),
                    ...(input.settings.stability === undefined
                      ? {}
                      : { stability: input.settings.stability }),
                    ...(input.settings.speed === undefined
                      ? {}
                      : { speed: input.settings.speed }),
                    ...(input.settings.similarityBoost === undefined
                      ? {}
                      : {
                          similarity_boost:
                            input.settings.similarityBoost,
                        }),
                  },
                }),
          },
        },
      }),
      signal: AbortSignal.timeout(15_000),
    });
    const responseBody = await response.text();

    if (!response.ok) {
      throw new Error(
        `ElevenLabs recusou o registro da chamada (HTTP ${response.status}).`,
      );
    }

    const twiml = parseTwimlResponse(
      responseBody,
      response.headers.get("content-type"),
    );
    if (!/<Response(?:\s|>)/.test(twiml)) {
      throw new Error("ElevenLabs retornou um TwiML inválido.");
    }

    return twiml;
  }

  async getOptions(): Promise<ElevenLabsOptions> {
    const results = await Promise.allSettled([
      this.#requestJson(
          "/v2/voices?page_size=100&sort=name&sort_direction=asc&include_total_count=false",
          "vozes",
      ),
      this.#requestJson("/v1/convai/llm/list", "modelos"),
      this.#requestJson(
        `/v1/convai/agents/${encodeURIComponent(this.#agentId)}`,
        "Agent",
      ),
    ]);
    const failures = results.flatMap((result) =>
      result.status === "rejected"
        ? [
            result.reason instanceof Error
              ? result.reason.message
              : "consulta desconhecida",
          ]
        : [],
    );
    if (failures.length > 0) {
      throw new Error(failures.join(" "));
    }
    const [voicesResponse, llmsResponse, agentResponse] = results.map(
      (result) =>
        result.status === "fulfilled" ? result.value : undefined,
    );

    const voices = parseVoices(voicesResponse);
    const llms = parseLlms(llmsResponse);
    const defaults = parseAgentDefaults(agentResponse);

    return {
      voices,
      llms,
      defaults,
    };
  }

  async #requestJson(
    pathname: string,
    resourceName: string,
  ): Promise<unknown> {
    const response = await this.#fetch(`${API_BASE_URL}${pathname}`, {
      headers: {
        Accept: "application/json",
        "xi-api-key": this.#apiKey,
      },
      signal: AbortSignal.timeout(15_000),
    });
    const responseBody = await response.text();

    if (!response.ok) {
      throw new Error(
        `ElevenLabs recusou ${resourceName} (HTTP ${response.status}).`,
      );
    }

    return JSON.parse(responseBody) as unknown;
  }
}

function parseVoices(value: unknown): ElevenLabsVoiceOption[] {
  const items =
    isRecord(value) && Array.isArray(value.voices) ? value.voices : [];

  return items
    .flatMap((item): ElevenLabsVoiceOption[] => {
      if (
        !isRecord(item) ||
        typeof item.voice_id !== "string" ||
        typeof item.name !== "string"
      ) {
        return [];
      }

      const labels = isRecord(item.labels) ? item.labels : {};
      const portugueseLanguage = Array.isArray(item.verified_languages)
        ? item.verified_languages.find(
            (language) =>
              isRecord(language) &&
              (language.language === "pt" ||
                (typeof language.locale === "string" &&
                  language.locale.toLowerCase().startsWith("pt-"))),
          )
        : undefined;
      const locale =
        isRecord(portugueseLanguage) &&
        typeof portugueseLanguage.locale === "string"
          ? portugueseLanguage.locale
          : undefined;
      const previewUrl =
        isRecord(portugueseLanguage) &&
        typeof portugueseLanguage.preview_url === "string"
          ? portugueseLanguage.preview_url
          : typeof item.preview_url === "string"
            ? item.preview_url
            : undefined;

      return [
        {
          id: item.voice_id,
          name: item.name,
          ...(typeof labels.accent === "string"
            ? { accent: labels.accent }
            : {}),
          ...(typeof labels.gender === "string"
            ? { gender: labels.gender }
            : {}),
          ...(locale === undefined ? {} : { locale }),
          ...(previewUrl === undefined ? {} : { previewUrl }),
          verifiedPortuguese: portugueseLanguage !== undefined,
        },
      ];
    })
    .sort(
      (left, right) =>
        Number(right.verifiedPortuguese) -
          Number(left.verifiedPortuguese) ||
        left.name.localeCompare(right.name, "pt-BR"),
    );
}

function parseLlms(value: unknown): Array<{ id: string; label: string }> {
  const items = isRecord(value) && Array.isArray(value.llms) ? value.llms : [];

  return items.flatMap((item) => {
    if (
      !isRecord(item) ||
      typeof item.llm !== "string" ||
      (isRecord(item.deprecation_info) &&
        item.deprecation_info.is_deprecated === true)
    ) {
      return [];
    }

    return [
      {
        id: item.llm,
        label: formatModelName(item.llm),
      },
    ];
  });
}

function parseAgentDefaults(value: unknown): ElevenLabsOptions["defaults"] {
  const conversationConfig =
    isRecord(value) && isRecord(value.conversation_config)
      ? value.conversation_config
      : {};
  const tts = isRecord(conversationConfig.tts)
    ? conversationConfig.tts
    : {};
  const agent = isRecord(conversationConfig.agent)
    ? conversationConfig.agent
    : {};
  const prompt = isRecord(agent.prompt) ? agent.prompt : {};

  return {
    ...(typeof tts.voice_id === "string"
      ? { voiceId: tts.voice_id }
      : {}),
    ...(typeof prompt.llm === "string" ? { llm: prompt.llm } : {}),
    stability: numberOrDefault(tts.stability, 0.5),
    speed: numberOrDefault(tts.speed, 1),
    similarityBoost: numberOrDefault(tts.similarity_boost, 0.8),
  };
}

function numberOrDefault(value: unknown, fallback: number): number {
  return typeof value === "number" && Number.isFinite(value)
    ? value
    : fallback;
}

function formatModelName(value: string): string {
  return value
    .split("-")
    .map((part) =>
      /^(gpt|llama|qwen)$/i.test(part)
        ? part.toUpperCase()
        : part.charAt(0).toUpperCase() + part.slice(1),
    )
    .join(" ");
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function parseTwimlResponse(
  responseBody: string,
  contentType: string | null,
): string {
  const trimmed = responseBody.trim();
  if (
    contentType?.includes("application/json") === true ||
    trimmed.startsWith('"')
  ) {
    const parsed = JSON.parse(trimmed) as unknown;
    if (typeof parsed !== "string") {
      throw new Error("ElevenLabs retornou uma resposta inesperada.");
    }
    return parsed;
  }

  return trimmed;
}

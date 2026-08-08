import type {
  ElevenLabsGateway,
  ElevenLabsOptions,
  ElevenLabsVoiceOption,
  GenerateElevenLabsPreviewInput,
  GeneratedElevenLabsPreview,
  ImportElevenLabsVoiceInput,
  RegisterElevenLabsCallInput,
} from "../contracts.js";

const REGISTER_CALL_URL =
  "https://api.elevenlabs.io/v1/convai/twilio/register-call";
const API_BASE_URL = "https://api.elevenlabs.io";

export class ElevenLabsApiGateway implements ElevenLabsGateway {
  readonly #apiKey: string;
  readonly #agentId: string;
  readonly #fetch: typeof fetch;
  readonly #importedVoiceIds = new Map<string, string>();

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
                      : {
                          // Essential: Agents Platform accepts only 0.7–1.2;
                          // dashboard may select up to 2× for TTS preview.
                          speed: clampAgentSpeed(input.settings.speed),
                        }),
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
      this.#requestJson(
        "/v1/shared-voices?page_size=100&language=pt&locale=pt-BR&accent=brazilian&sort=trending",
        "biblioteca de vozes brasileiras",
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
    const [
      voicesResponse,
      sharedVoicesResponse,
      llmsResponse,
      agentResponse,
    ] = results.map((result) =>
      result.status === "fulfilled" ? result.value : undefined,
    );

    const accountVoices = parseAccountVoices(voicesResponse);
    const accountVoiceIds = new Set(
      accountVoices.flatMap((voice) => [
        voice.id,
        ...(voice.originalVoiceId === undefined
          ? []
          : [voice.originalVoiceId]),
      ]),
    );
    for (const voice of accountVoices) {
      if (voice.originalVoiceId !== undefined) {
        this.#importedVoiceIds.set(voice.originalVoiceId, voice.id);
      }
    }
    const libraryVoices = parseSharedVoices(sharedVoicesResponse).filter(
      (voice) => !accountVoiceIds.has(voice.id),
    );
    const voices = sortVoices([
      ...accountVoices.map(({ originalVoiceId: _, ...voice }) => voice),
      ...libraryVoices,
    ]);
    const llms = parseLlms(llmsResponse);
    const defaults = parseAgentDefaults(agentResponse);

    return {
      voices,
      llms,
      defaults,
    };
  }

  async importSharedVoice(
    input: ImportElevenLabsVoiceInput,
  ): Promise<string> {
    const alreadyImported = this.#importedVoiceIds.get(input.voiceId);
    if (alreadyImported !== undefined) {
      return alreadyImported;
    }

    const pathname =
      `/v1/voices/add/${encodeURIComponent(input.publicOwnerId)}/` +
      encodeURIComponent(input.voiceId);
    const response = await this.#fetch(`${API_BASE_URL}${pathname}`, {
      method: "POST",
      headers: {
        Accept: "application/json",
        "Content-Type": "application/json",
        "xi-api-key": this.#apiKey,
      },
      body: JSON.stringify({
        new_name: input.name.slice(0, 120),
        bookmarked: true,
      }),
      signal: AbortSignal.timeout(15_000),
    });
    const responseBody = await response.text();

    // Essential: ElevenLabs returns 409 when the shared library voice is
    // already on the account. Treat as success and reuse the existing id.
    if (response.status === 409) {
      const existingVoiceId = await this.#resolveExistingImportedVoiceId(
        input,
        responseBody,
      );
      this.#importedVoiceIds.set(input.voiceId, existingVoiceId);
      return existingVoiceId;
    }

    if (!response.ok) {
      const permissionHint =
        response.status === 401 || response.status === 403
          ? " Ative Voices → Write na chave da ElevenLabs."
          : "";
      throw new Error(
        `Não foi possível adicionar a voz brasileira à conta ` +
          `(HTTP ${response.status}).${permissionHint}`,
      );
    }

    const value = JSON.parse(responseBody) as unknown;
    if (
      !isRecord(value) ||
      typeof value.voice_id !== "string" ||
      value.voice_id.length === 0
    ) {
      throw new Error(
        "ElevenLabs não retornou o ID da voz adicionada.",
      );
    }

    this.#importedVoiceIds.set(input.voiceId, value.voice_id);
    return value.voice_id;
  }

  /**
   * Resolves the account voice id after a 409 "already exists" import.
   * Prefers body.voice_id, then account voices by original_voice_id / same id /
   * name, then falls back to the library voice id (often usable for TTS).
   */
  async #resolveExistingImportedVoiceId(
    input: ImportElevenLabsVoiceInput,
    conflictBody: string,
  ): Promise<string> {
    const fromBody = extractVoiceId(conflictBody);
    if (fromBody !== undefined) {
      return fromBody;
    }

    try {
      const voicesResponse = await this.#requestJson(
        "/v2/voices?page_size=100&sort=name&sort_direction=asc&include_total_count=false",
        "vozes",
      );
      const matched = findAccountVoiceIdForLibraryVoice(
        voicesResponse,
        input,
      );
      if (matched !== undefined) {
        return matched;
      }
    } catch {
      // Fall through to library id — preview/TTS may still work.
    }

    return input.voiceId;
  }

  async generateVoicePreview(
    input: GenerateElevenLabsPreviewInput,
  ): Promise<GeneratedElevenLabsPreview> {
    // Essential: bracket cues like [pause]/[softly] are Audio Tags and only
    // work on eleven_v3. Flash/Turbo read them as spoken words.
    const text = normalizeElevenLabsAudioTags(input.text);
    const modelId = resolvePreviewModelId(input.modelId, text);
    const outputFormat =
      input.format === "opus" ? "opus_48000_64" : "mp3_44100_128";
    const pathname =
      `/v1/text-to-speech/${encodeURIComponent(input.voiceId)}/stream` +
      `?output_format=${outputFormat}`;
    const response = await this.#fetch(`${API_BASE_URL}${pathname}`, {
      method: "POST",
      headers: {
        Accept: input.format === "opus" ? "audio/ogg" : "audio/mpeg",
        "Content-Type": "application/json",
        "xi-api-key": this.#apiKey,
      },
      body: JSON.stringify({
        text,
        model_id: modelId,
        language_code: "pt",
        // Essential: Portuguese dates/numbers ("14 horas", "amanhã") need
        // normalization for natural pronunciation in preview samples.
        apply_text_normalization: "on",
        voice_settings: buildPreviewVoiceSettings(modelId, input),
      }),
      signal: AbortSignal.timeout(30_000),
    });

    if (!response.ok) {
      await response.arrayBuffer();
      const permissionHint =
        response.status === 401 || response.status === 403
          ? " Ative Text to Speech → Access na chave da ElevenLabs."
          : "";
      throw new Error(
        `ElevenLabs recusou a geração da amostra ` +
          `(HTTP ${response.status}).${permissionHint}`,
      );
    }

    const audio = new Uint8Array(await response.arrayBuffer());
    if (audio.byteLength === 0) {
      throw new Error("ElevenLabs retornou uma amostra vazia.");
    }

    return {
      audio,
      contentType:
        input.format === "opus"
          ? "audio/ogg; codecs=opus"
          : "audio/mpeg",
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

type AccountVoiceOption = ElevenLabsVoiceOption & {
  originalVoiceId?: string;
};

function extractVoiceId(body: string): string | undefined {
  try {
    const value = JSON.parse(body) as unknown;
    if (
      isRecord(value) &&
      typeof value.voice_id === "string" &&
      value.voice_id.length > 0
    ) {
      return value.voice_id;
    }
  } catch {
    // Ignore non-JSON conflict bodies from ElevenLabs.
  }
  return undefined;
}

/**
 * Finds an account voice that corresponds to a previously imported library voice.
 * Matches original_voice_id, identical voice_id, then exact name.
 */
function findAccountVoiceIdForLibraryVoice(
  value: unknown,
  input: ImportElevenLabsVoiceInput,
): string | undefined {
  const items =
    isRecord(value) && Array.isArray(value.voices) ? value.voices : [];
  const targetName = input.name.trim().toLowerCase();

  let byName: string | undefined;
  for (const item of items) {
    if (!isRecord(item) || typeof item.voice_id !== "string") {
      continue;
    }
    if (item.voice_id === input.voiceId) {
      return item.voice_id;
    }
    const sharing = isRecord(item.sharing) ? item.sharing : {};
    if (
      typeof sharing.original_voice_id === "string" &&
      sharing.original_voice_id === input.voiceId
    ) {
      return item.voice_id;
    }
    if (
      byName === undefined &&
      typeof item.name === "string" &&
      item.name.trim().toLowerCase() === targetName
    ) {
      byName = item.voice_id;
    }
  }
  return byName;
}

function parseAccountVoices(value: unknown): AccountVoiceOption[] {
  const items =
    isRecord(value) && Array.isArray(value.voices) ? value.voices : [];

  return items
    .flatMap((item): AccountVoiceOption[] => {
      if (
        !isRecord(item) ||
        typeof item.voice_id !== "string" ||
        typeof item.name !== "string"
      ) {
        return [];
      }

      const labels = isRecord(item.labels) ? item.labels : {};
      const brazilianLanguage = Array.isArray(item.verified_languages)
        ? item.verified_languages.find(
            (language) =>
              isRecord(language) &&
              language.language === "pt" &&
              normalizeLabel(language.locale) === "pt-br" &&
              isBrazilianAccent(language.accent),
          )
        : undefined;
      if (!isRecord(brazilianLanguage)) {
        return [];
      }

      const previewUrl =
        typeof brazilianLanguage.preview_url === "string"
          ? brazilianLanguage.preview_url
          : typeof item.preview_url === "string"
            ? item.preview_url
            : undefined;
      const sharing = isRecord(item.sharing) ? item.sharing : {};

      return [
        {
          id: item.voice_id,
          name: item.name,
          accent: "brazilian",
          gender: normalizeGender(labels.gender),
          locale: "pt-BR",
          ...(previewUrl === undefined ? {} : { previewUrl }),
          source: "account",
          ...(typeof sharing.original_voice_id === "string"
            ? { originalVoiceId: sharing.original_voice_id }
            : {}),
        },
      ];
    });
}

function parseSharedVoices(value: unknown): ElevenLabsVoiceOption[] {
  const items =
    isRecord(value) && Array.isArray(value.voices) ? value.voices : [];

  return items.flatMap((item): ElevenLabsVoiceOption[] => {
    if (
      !isRecord(item) ||
      typeof item.voice_id !== "string" ||
      typeof item.public_owner_id !== "string" ||
      typeof item.name !== "string" ||
      item.language !== "pt" ||
      !isBrazilianAccent(item.accent)
    ) {
      return [];
    }

    const brazilianLanguage = Array.isArray(item.verified_languages)
      ? item.verified_languages.find(
          (language) =>
            isRecord(language) &&
            language.language === "pt" &&
            normalizeLabel(language.locale) === "pt-br" &&
            isBrazilianAccent(language.accent),
        )
      : undefined;
    if (!isRecord(brazilianLanguage)) {
      return [];
    }

    const previewUrl =
      typeof brazilianLanguage.preview_url === "string"
        ? brazilianLanguage.preview_url
        : typeof item.preview_url === "string"
          ? item.preview_url
          : undefined;

    return [
      {
        id: item.voice_id,
        name: item.name,
        accent: "brazilian",
        gender: normalizeGender(item.gender),
        locale: "pt-BR",
        ...(previewUrl === undefined ? {} : { previewUrl }),
        source: "library",
        publicOwnerId: item.public_owner_id,
      },
    ];
  });
}

function sortVoices(
  voices: ElevenLabsVoiceOption[],
): ElevenLabsVoiceOption[] {
  const genderOrder = { female: 0, male: 1, neutral: 2 };
  const sourceOrder = { account: 0, library: 1 };

  return voices.sort(
    (left, right) =>
      genderOrder[left.gender] - genderOrder[right.gender] ||
      sourceOrder[left.source] - sourceOrder[right.source] ||
      left.name.localeCompare(right.name, "pt-BR"),
  );
}

function normalizeGender(value: unknown): "female" | "male" | "neutral" {
  const normalized = normalizeLabel(value);
  if (normalized === "female") return "female";
  if (normalized === "male") return "male";
  return "neutral";
}

function isBrazilianAccent(value: unknown): boolean {
  const normalized = normalizeLabel(value);
  return (
    normalized === "brazilian" ||
    normalized === "pt-brazilian" ||
    normalized === "brasileiro" ||
    normalized === "brasileira"
  );
}

function normalizeLabel(value: unknown): string {
  return typeof value === "string" ? value.trim().toLowerCase() : "";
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
    ttsModelId: selectPortugueseTtsModel(tts.model_id),
    stability: numberOrDefault(tts.stability, 0.5),
    speed: numberOrDefault(tts.speed, 1),
    similarityBoost: numberOrDefault(tts.similarity_boost, 0.8),
  };
}

function selectPortugueseTtsModel(value: unknown): string {
  if (
    typeof value === "string" &&
    value.length > 0 &&
    ![
      "eleven_english_sts_v2",
      "eleven_english_v1",
      "eleven_flash_v2",
      "eleven_monolingual_v1",
      "eleven_turbo_v2",
    ].includes(value)
  ) {
    return value;
  }
  return "eleven_flash_v2_5";
}

/**
 * Maps Portuguese/common aliases to Eleven v3 Audio Tags (English cues).
 * Unknown tags are left intact so the model can still interpret them.
 * @example
 * normalizeElevenLabsAudioTags("[amigável] Olá [pause]")
 * // → "[happily] Olá [pause]"
 */
export function normalizeElevenLabsAudioTags(text: string): string {
  return text.replace(/\[([^\]]+)\]/g, (match, rawTag: string) => {
    const key = normalizeAudioTagKey(rawTag);
    const mapped = AUDIO_TAG_ALIASES[key];
    return mapped === undefined ? match : `[${mapped}]`;
  });
}

/**
 * Essential: Audio Tags require eleven_v3. Other models speak the brackets.
 */
export function resolvePreviewModelId(
  requestedModelId: string,
  text: string,
): string {
  if (/\[[^\]]+\]/.test(text)) {
    return "eleven_v3";
  }
  return requestedModelId;
}

/**
 * Builds voice_settings for TTS preview.
 * Official ElevenLabs docs: eleven_v3 does not support speed, similarity, or
 * speaker boost — those are ignored (or ineffective). Expressiveness on v3
 * comes from stability + style + Audio Tags.
 * @example
 * buildPreviewVoiceSettings("eleven_v3", { stability: 0.4, style: 0.2, ... })
 * // → { stability: 0.4, style: 0.2 }
 */
export function buildPreviewVoiceSettings(
  modelId: string,
  input: Pick<
    GenerateElevenLabsPreviewInput,
    "stability" | "similarityBoost" | "style" | "speed"
  >,
): Record<string, number | boolean> {
  if (modelId === "eleven_v3") {
    return {
      stability: input.stability,
      style: input.style,
    };
  }

  return {
    stability: input.stability,
    similarity_boost: input.similarityBoost,
    style: input.style,
    speed: input.speed,
    use_speaker_boost: true,
  };
}

const AUDIO_TAG_ALIASES: Record<string, string> = {
  amigavel: "happily",
  amigavelmente: "happily",
  friendly: "happily",
  happy: "happily",
  happily: "happily",
  suave: "softly",
  suavemente: "softly",
  softly: "softly",
  soft: "softly",
  sussurro: "whispers",
  sussurrando: "whispers",
  whispers: "whispers",
  whisper: "whispers",
  pausa: "pause",
  pause: "pause",
  "pausa curta": "short pause",
  "short pause": "short pause",
  "pausa longa": "long pause",
  "long pause": "long pause",
  animado: "excited",
  animada: "excited",
  excited: "excited",
  triste: "sad",
  sad: "sad",
  raiva: "angry",
  angry: "angry",
  curioso: "curious",
  curiosa: "curious",
  curious: "curious",
  sarcastico: "sarcastic",
  sarcastica: "sarcastic",
  sarcastic: "sarcastic",
};

function normalizeAudioTagKey(value: string): string {
  return value
    .normalize("NFD")
    .replace(/\p{M}/gu, "")
    .trim()
    .toLowerCase()
    .replace(/\s+/g, " ");
}

function numberOrDefault(value: unknown, fallback: number): number {
  return typeof value === "number" && Number.isFinite(value)
    ? value
    : fallback;
}

/** Agents Platform TTS override range (docs): 0.7–1.2. */
function clampAgentSpeed(speed: number): number {
  return Math.min(1.2, Math.max(0.7, speed));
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

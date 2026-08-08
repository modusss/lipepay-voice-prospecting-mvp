import { describe, expect, it, vi } from "vitest";
import { ElevenLabsApiGateway } from "../src/gateways/elevenlabs.js";

describe("ElevenLabsApiGateway", () => {
  it("registra a chamada Twilio com prompt e primeira mensagem", async () => {
    const twiml =
      '<?xml version="1.0"?><Response><Connect><Stream url="wss://api.elevenlabs.io/stream"/></Connect></Response>';
    const fetchMock = vi.fn().mockResolvedValue(
      new Response(JSON.stringify(twiml), {
        status: 200,
        headers: {
          "Content-Type": "application/json",
        },
      }),
    );
    const gateway = new ElevenLabsApiGateway(
      "elevenlabs-api-key-for-tests",
      "agent_test123",
      fetchMock as typeof fetch,
    );

    const result = await gateway.registerTwilioCall({
      from: "+557130000000",
      to: "+5571999999999",
      instructions:
        "Você é uma assistente virtual que fala português de forma cordial.",
      firstMessage: "Olá. Você pode falar por um minuto?",
      settings: {
        voiceId: "voice_ptbr",
        llm: "gpt-5-mini",
        stability: 0.55,
        speed: 0.95,
        similarityBoost: 0.85,
        keywords: ["LipePay", "LPOticas"],
        softTimeoutMessage: "Entendi, deixe-me verificar.",
      },
    });

    expect(result).toBe(twiml);
    expect(fetchMock).toHaveBeenCalledOnce();
    const [url, request] = fetchMock.mock.calls[0] as [
      string,
      RequestInit,
    ];
    expect(url).toBe(
      "https://api.elevenlabs.io/v1/convai/twilio/register-call",
    );
    expect(request.headers).toMatchObject({
      "Content-Type": "application/json",
      "xi-api-key": "elevenlabs-api-key-for-tests",
    });
    expect(JSON.parse(String(request.body))).toMatchObject({
      agent_id: "agent_test123",
      from_number: "+557130000000",
      to_number: "+5571999999999",
      direction: "outbound",
      conversation_initiation_client_data: {
        conversation_config_override: {
          asr: {
            keywords: ["LipePay", "LPOticas"],
          },
          turn: {
            soft_timeout_config: {
              message: "Entendi, deixe-me verificar.",
            },
          },
          agent: {
            language: "pt",
            prompt: {
              prompt:
                "Você é uma assistente virtual que fala português de forma cordial.",
              llm: "gpt-5-mini",
            },
            first_message: "Olá. Você pode falar por um minuto?",
          },
          tts: {
            voice_id: "voice_ptbr",
            stability: 0.55,
            speed: 0.95,
            similarity_boost: 0.85,
          },
        },
      },
    });
  });

  it("limita a velocidade do Agent a 1,2× mesmo com seleção até 2×", async () => {
    const twiml =
      '<?xml version="1.0"?><Response><Connect><Stream url="wss://api.elevenlabs.io/stream"/></Connect></Response>';
    const fetchMock = vi.fn().mockResolvedValue(
      new Response(JSON.stringify(twiml), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      }),
    );
    const gateway = new ElevenLabsApiGateway(
      "elevenlabs-api-key-for-tests",
      "agent_test123",
      fetchMock as typeof fetch,
    );

    await gateway.registerTwilioCall({
      from: "+557130000000",
      to: "+5571999999999",
      instructions:
        "Você é uma assistente virtual que fala português de forma cordial.",
      firstMessage: "Olá. Você pode falar por um minuto?",
      settings: {
        speed: 2,
        stability: 0.5,
        similarityBoost: 0.8,
      },
    });

    const body = JSON.parse(
      String((fetchMock.mock.calls[0] as [string, RequestInit])[1].body),
    );
    expect(
      body.conversation_initiation_client_data.conversation_config_override
        .tts.speed,
    ).toBe(1.2);
  });

  it("carrega vozes, modelos e padrões do Agent sem expor a chave", async () => {
    const fetchMock = vi
      .fn()
      .mockResolvedValueOnce(
        new Response(
          JSON.stringify({
            voices: [
              {
                voice_id: "voice_multilingual",
                name: "Voz Global",
                labels: {
                  accent: "neutral",
                  gender: "female",
                },
                preview_url: "https://audio.example.test/global.mp3",
                verified_languages: [],
              },
              {
                voice_id: "voice_brasil",
                name: "Voz Brasil",
                labels: {
                  accent: "brazilian",
                  gender: "female",
                },
                verified_languages: [
                  {
                    language: "pt",
                    locale: "pt-BR",
                    accent: "brazilian",
                    preview_url:
                      "https://audio.example.test/brasil.mp3",
                  },
                ],
              },
            ],
          }),
          { status: 200 },
        ),
      )
      .mockResolvedValueOnce(
        new Response(
          JSON.stringify({
            voices: [
              {
                public_owner_id: "owner_brazilian_voice_123456",
                voice_id: "voice_biblioteca",
                name: "Voz Feminina da Biblioteca",
                accent: "brazilian",
                gender: "female",
                language: "pt",
                preview_url:
                  "https://audio.example.test/biblioteca.mp3",
                verified_languages: [
                  {
                    language: "pt",
                    locale: "pt-BR",
                    accent: "brazilian",
                    preview_url:
                      "https://audio.example.test/biblioteca-ptbr.mp3",
                  },
                ],
              },
            ],
          }),
          { status: 200 },
        ),
      )
      .mockResolvedValueOnce(
        new Response(
          JSON.stringify({
            llms: [
              { llm: "gpt-5-mini" },
              {
                llm: "gpt-antigo",
                deprecation_info: { is_deprecated: true },
              },
            ],
          }),
          { status: 200 },
        ),
      )
      .mockResolvedValueOnce(
        new Response(
          JSON.stringify({
            conversation_config: {
              tts: {
                voice_id: "voice_brasil",
                model_id: "eleven_flash_v2",
                stability: 0.6,
                speed: 0.9,
                similarity_boost: 0.75,
              },
              agent: {
                prompt: {
                  llm: "gpt-5-mini",
                },
              },
            },
          }),
          { status: 200 },
        ),
      );
    const gateway = new ElevenLabsApiGateway(
      "elevenlabs-api-key-for-tests",
      "agent_test123",
      fetchMock as typeof fetch,
    );

    const options = await gateway.getOptions();

    expect(options.voices.map((voice) => voice.id)).toEqual([
      "voice_brasil",
      "voice_biblioteca",
    ]);
    expect(options.voices[0]).toMatchObject({
      name: "Voz Brasil",
      accent: "brazilian",
      gender: "female",
      locale: "pt-BR",
      previewUrl: "https://audio.example.test/brasil.mp3",
      source: "account",
    });
    expect(options.voices[1]).toMatchObject({
      name: "Voz Feminina da Biblioteca",
      locale: "pt-BR",
      previewUrl:
        "https://audio.example.test/biblioteca-ptbr.mp3",
      source: "library",
      publicOwnerId: "owner_brazilian_voice_123456",
    });
    expect(options.llms).toEqual([
      { id: "gpt-5-mini", label: "GPT 5 Mini" },
    ]);
    expect(options.defaults).toEqual({
      voiceId: "voice_brasil",
      llm: "gpt-5-mini",
      ttsModelId: "eleven_flash_v2_5",
      stability: 0.6,
      speed: 0.9,
      similarityBoost: 0.75,
    });
    expect(JSON.stringify(options)).not.toContain(
      "elevenlabs-api-key-for-tests",
    );
  });

  it("adiciona uma voz brasileira da biblioteca à conta", async () => {
    const fetchMock = vi.fn().mockResolvedValue(
      new Response(JSON.stringify({ voice_id: "voice_imported" }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      }),
    );
    const gateway = new ElevenLabsApiGateway(
      "elevenlabs-api-key-for-tests",
      "agent_test123",
      fetchMock as typeof fetch,
    );

    const voiceId = await gateway.importSharedVoice({
      voiceId: "voice_biblioteca",
      publicOwnerId: "owner_brazilian_voice_123456",
      name: "Voz Brasileira Feminina",
    });

    expect(voiceId).toBe("voice_imported");
    expect(fetchMock).toHaveBeenCalledOnce();
    const [url, request] = fetchMock.mock.calls[0] as [
      string,
      RequestInit,
    ];
    expect(url).toBe(
      "https://api.elevenlabs.io/v1/voices/add/owner_brazilian_voice_123456/voice_biblioteca",
    );
    expect(request.method).toBe("POST");
    expect(JSON.parse(String(request.body))).toEqual({
      new_name: "Voz Brasileira Feminina",
      bookmarked: true,
    });
  });

  it("reusa a voz já importada quando ElevenLabs responde 409", async () => {
    const fetchMock = vi
      .fn()
      .mockResolvedValueOnce(
        new Response(
          JSON.stringify({ detail: { status: "voice_already_exists" } }),
          {
            status: 409,
            headers: { "Content-Type": "application/json" },
          },
        ),
      )
      .mockResolvedValueOnce(
        new Response(
          JSON.stringify({
            voices: [
              {
                voice_id: "voice_account_copy",
                name: "Voz Brasileira Feminina",
                sharing: { original_voice_id: "voice_biblioteca" },
                labels: { gender: "female" },
                verified_languages: [
                  {
                    language: "pt",
                    locale: "pt-BR",
                    accent: "brazilian",
                    preview_url: "https://audio.example.test/preview.mp3",
                  },
                ],
              },
            ],
          }),
          {
            status: 200,
            headers: { "Content-Type": "application/json" },
          },
        ),
      );
    const gateway = new ElevenLabsApiGateway(
      "elevenlabs-api-key-for-tests",
      "agent_test123",
      fetchMock as typeof fetch,
    );

    const voiceId = await gateway.importSharedVoice({
      voiceId: "voice_biblioteca",
      publicOwnerId: "owner_brazilian_voice_123456",
      name: "Voz Brasileira Feminina",
    });

    expect(voiceId).toBe("voice_account_copy");
    expect(fetchMock).toHaveBeenCalledTimes(2);
    const [addUrl] = fetchMock.mock.calls[0] as [string, RequestInit];
    expect(addUrl).toContain("/v1/voices/add/");
    const [listUrl] = fetchMock.mock.calls[1] as [string, RequestInit];
    expect(listUrl).toContain("/v2/voices");

    // Second call must hit the in-memory cache (no extra HTTP).
    const cached = await gateway.importSharedVoice({
      voiceId: "voice_biblioteca",
      publicOwnerId: "owner_brazilian_voice_123456",
      name: "Voz Brasileira Feminina",
    });
    expect(cached).toBe("voice_account_copy");
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("reusa voice_id do corpo 409 sem listar a conta", async () => {
    const fetchMock = vi.fn().mockResolvedValue(
      new Response(JSON.stringify({ voice_id: "voice_from_conflict_body" }), {
        status: 409,
        headers: { "Content-Type": "application/json" },
      }),
    );
    const gateway = new ElevenLabsApiGateway(
      "elevenlabs-api-key-for-tests",
      "agent_test123",
      fetchMock as typeof fetch,
    );

    const voiceId = await gateway.importSharedVoice({
      voiceId: "voice_biblioteca",
      publicOwnerId: "owner_brazilian_voice_123456",
      name: "Voz Brasileira Feminina",
    });

    expect(voiceId).toBe("voice_from_conflict_body");
    expect(fetchMock).toHaveBeenCalledOnce();
  });


  it("gera amostra usando os ajustes finos selecionados", async () => {
    const audio = new Uint8Array([73, 68, 51, 4]);
    const fetchMock = vi.fn().mockResolvedValue(
      new Response(audio, {
        status: 200,
        headers: { "Content-Type": "audio/mpeg" },
      }),
    );
    const gateway = new ElevenLabsApiGateway(
      "elevenlabs-api-key-for-tests",
      "agent_test123",
      fetchMock as typeof fetch,
    );

    const result = await gateway.generateVoicePreview({
      voiceId: "voice_brasil",
      text: "Olá! Esta é uma amostra.",
      modelId: "eleven_flash_v2_5",
      stability: 0.3,
      similarityBoost: 0.8,
      speed: 1.1,
      style: 0.4,
      format: "mp3",
    });

    expect(result.contentType).toBe("audio/mpeg");
    expect(result.audio).toEqual(audio);
    const [url, request] = fetchMock.mock.calls[0] as [
      string,
      RequestInit,
    ];
    expect(url).toBe(
      "https://api.elevenlabs.io/v1/text-to-speech/voice_brasil/stream?output_format=mp3_44100_128",
    );
    expect(JSON.parse(String(request.body))).toEqual({
      text: "Olá! Esta é uma amostra.",
      model_id: "eleven_flash_v2_5",
      language_code: "pt",
      apply_text_normalization: "on",
      voice_settings: {
        stability: 0.3,
        similarity_boost: 0.8,
        style: 0.4,
        speed: 1.1,
        use_speaker_boost: true,
      },
    });
  });

  it("troca a prévia para eleven_v3 e normaliza Audio Tags em português", async () => {
    const fetchMock = vi.fn().mockResolvedValue(
      new Response(new Uint8Array([73, 68, 51]), {
        status: 200,
        headers: { "Content-Type": "audio/mpeg" },
      }),
    );
    const gateway = new ElevenLabsApiGateway(
      "elevenlabs-api-key-for-tests",
      "agent_test123",
      fetchMock as typeof fetch,
    );

    await gateway.generateVoicePreview({
      voiceId: "voice_brasil",
      text: "[amigável] Olá! [pause] Aqui é da Ótica. [suave] Combinado?",
      modelId: "eleven_flash_v2_5",
      stability: 0.5,
      similarityBoost: 0.8,
      speed: 1,
      style: 0.25,
      format: "mp3",
    });

    const body = JSON.parse(
      String((fetchMock.mock.calls[0] as [string, RequestInit])[1].body),
    );
    expect(body.model_id).toBe("eleven_v3");
    expect(body.text).toBe(
      "[happily] Olá! [pause] Aqui é da Ótica. [softly] Combinado?",
    );
    expect(body.apply_text_normalization).toBe("on");
    // Essential: v3 ignores speed/similarity/speaker boost per ElevenLabs docs.
    expect(body.voice_settings).toEqual({
      stability: 0.5,
      style: 0.25,
    });
  });

  it("gera OGG/Opus compatível com áudio do WhatsApp", async () => {
    const fetchMock = vi.fn().mockResolvedValue(
      new Response(new Uint8Array([79, 103, 103, 83]), { status: 200 }),
    );
    const gateway = new ElevenLabsApiGateway(
      "elevenlabs-api-key-for-tests",
      "agent_test123",
      fetchMock as typeof fetch,
    );

    const result = await gateway.generateVoicePreview({
      voiceId: "voice_brasil",
      text: "Áudio para WhatsApp.",
      modelId: "eleven_flash_v2_5",
      stability: 0.5,
      similarityBoost: 0.8,
      speed: 1,
      style: 0,
      format: "opus",
    });

    expect(result.contentType).toBe("audio/ogg; codecs=opus");
    const [url, request] = fetchMock.mock.calls[0] as [
      string,
      RequestInit,
    ];
    expect(url).toContain("output_format=opus_48000_64");
    expect(request.headers).toMatchObject({ Accept: "audio/ogg" });
  });

  it("não aceita resposta sem TwiML", async () => {
    const fetchMock = vi.fn().mockResolvedValue(
      new Response(JSON.stringify({ success: true }), {
        status: 200,
        headers: {
          "Content-Type": "application/json",
        },
      }),
    );
    const gateway = new ElevenLabsApiGateway(
      "elevenlabs-api-key-for-tests",
      "agent_test123",
      fetchMock as typeof fetch,
    );

    await expect(
      gateway.registerTwilioCall({
        from: "+557130000000",
        to: "+5571999999999",
        instructions:
          "Você é uma assistente virtual que fala português de forma cordial.",
        firstMessage: "Olá. Você pode falar por um minuto?",
      }),
    ).rejects.toThrow("resposta inesperada");
  });
});

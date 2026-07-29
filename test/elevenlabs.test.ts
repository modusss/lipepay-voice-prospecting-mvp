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
      "voice_multilingual",
    ]);
    expect(options.voices[0]).toMatchObject({
      name: "Voz Brasil",
      locale: "pt-BR",
      previewUrl: "https://audio.example.test/brasil.mp3",
      verifiedPortuguese: true,
    });
    expect(options.llms).toEqual([
      { id: "gpt-5-mini", label: "GPT 5 Mini" },
    ]);
    expect(options.defaults).toEqual({
      voiceId: "voice_brasil",
      llm: "gpt-5-mini",
      stability: 0.6,
      speed: 0.9,
      similarityBoost: 0.75,
    });
    expect(JSON.stringify(options)).not.toContain(
      "elevenlabs-api-key-for-tests",
    );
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

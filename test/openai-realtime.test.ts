import { describe, expect, it, vi } from "vitest";
import { OpenAIRealtimeGateway } from "../src/gateways/openai-realtime.js";

describe("OpenAIRealtimeGateway", () => {
  it("gera uma amostra MP3 com a voz e velocidade selecionadas", async () => {
    const fetchMock = vi.fn().mockResolvedValue(
      new Response(new Uint8Array([73, 68, 51]), {
        status: 200,
        headers: { "Content-Type": "audio/mpeg" },
      }),
    );
    const gateway = new OpenAIRealtimeGateway(
      "openai-api-key-for-tests",
      "whsec_test123456789",
      fetchMock as typeof fetch,
    );

    const result = await gateway.generateVoicePreview({
      voice: "marin",
      text: "Olá! Esta é uma amostra da voz selecionada.",
      speed: 1.1,
      format: "mp3",
    });

    expect(result).toEqual({
      audio: new Uint8Array([73, 68, 51]),
      contentType: "audio/mpeg",
    });
    expect(fetchMock).toHaveBeenCalledOnce();
    const [url, request] = fetchMock.mock.calls[0] as [
      string,
      RequestInit,
    ];
    expect(url).toBe("https://api.openai.com/v1/audio/speech");
    expect(JSON.parse(String(request.body))).toMatchObject({
      model: "gpt-4o-mini-tts",
      voice: "marin",
      input: "Olá! Esta é uma amostra da voz selecionada.",
      response_format: "mp3",
      speed: 1.1,
    });
  });

  it("gera OGG/Opus compatível com áudio do WhatsApp", async () => {
    const fetchMock = vi.fn().mockResolvedValue(
      new Response(new Uint8Array([79, 103, 103, 83]), { status: 200 }),
    );
    const gateway = new OpenAIRealtimeGateway(
      "openai-api-key-for-tests",
      "whsec_test123456789",
      fetchMock as typeof fetch,
    );

    const result = await gateway.generateVoicePreview({
      voice: "marin",
      text: "Áudio para WhatsApp.",
      speed: 1,
      format: "opus",
    });

    expect(result.contentType).toBe("audio/ogg; codecs=opus");
    const [, request] = fetchMock.mock.calls[0] as [string, RequestInit];
    expect(JSON.parse(String(request.body))).toMatchObject({
      response_format: "opus",
    });
  });
});

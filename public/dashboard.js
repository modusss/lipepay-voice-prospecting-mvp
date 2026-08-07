"use strict";

const elements = {
  form: document.querySelector("#call-form"),
  firstName: document.querySelector("#first-name"),
  destination: document.querySelector("#destination"),
  instructions: document.querySelector("#instructions"),
  useDefault: document.querySelector("#use-default"),
  promptPreset: document.querySelector("#prompt-preset"),
  promptCount: document.querySelector("#prompt-count"),
  restorePrompt: document.querySelector("#restore-prompt"),
  startCall: document.querySelector("#start-call"),
  endCall: document.querySelector("#end-call"),
  callsBody: document.querySelector("#calls-body"),
  refreshCalls: document.querySelector("#refresh-calls"),
  confirmationDialog: document.querySelector("#confirmation-dialog"),
  toast: document.querySelector("#toast"),
  transportStatus: document.querySelector("#transport-status"),
  testModePill: document.querySelector("#test-mode-pill"),
  providerSetting: document.querySelector("#provider-setting"),
  elevenLabsNotice: document.querySelector("#elevenlabs-notice"),
  elevenLabsSettings: document.querySelector("#elevenlabs-settings"),
  elevenLabsOptionsStatus: document.querySelector(
    "#elevenlabs-options-status",
  ),
  refreshElevenLabs: document.querySelector("#refresh-elevenlabs"),
  elevenLabsVoice: document.querySelector("#elevenlabs-voice"),
  elevenLabsLlm: document.querySelector("#elevenlabs-llm"),
  elevenLabsFirstMessage: document.querySelector(
    "#elevenlabs-first-message",
  ),
  elevenLabsKeywords: document.querySelector("#elevenlabs-keywords"),
  elevenLabsSoftTimeout: document.querySelector(
    "#elevenlabs-soft-timeout",
  ),
  elevenLabsStability: document.querySelector("#elevenlabs-stability"),
  elevenLabsStabilityOutput: document.querySelector(
    "#elevenlabs-stability-output",
  ),
  elevenLabsSimilarity: document.querySelector("#elevenlabs-similarity"),
  elevenLabsSimilarityOutput: document.querySelector(
    "#elevenlabs-similarity-output",
  ),
  elevenLabsSpeed: document.querySelector("#elevenlabs-speed"),
  elevenLabsSpeedOutput: document.querySelector(
    "#elevenlabs-speed-output",
  ),
  elevenLabsStyle: document.querySelector("#elevenlabs-style"),
  elevenLabsStyleOutput: document.querySelector(
    "#elevenlabs-style-output",
  ),
  previewVoice: document.querySelector("#preview-voice"),
  voicePreviewText: document.querySelector("#voice-preview-text"),
  voicePreviewCount: document.querySelector("#voice-preview-count"),
  voicePreviewFormat: document.querySelector("#voice-preview-format"),
  voicePreviewHelp: document.querySelector("#voice-preview-help"),
  downloadVoicePreview: document.querySelector(
    "#download-voice-preview",
  ),
  voicePreviewAudio: document.querySelector("#voice-preview-audio"),
  openAISettings: document.querySelectorAll("[data-openai-settings]"),
  voiceSetting: document.querySelector("#voice-setting"),
  modelSetting: document.querySelector("#model-setting"),
  durationSetting: document.querySelector("#duration-setting"),
  reasoningSetting: document.querySelector("#reasoning-setting"),
  speedSetting: document.querySelector("#speed-setting"),
  speedOutput: document.querySelector("#speed-output"),
  noiseSetting: document.querySelector("#noise-setting"),
  vadModeSetting: document.querySelector("#vad-mode-setting"),
  vadThresholdSetting: document.querySelector("#vad-threshold-setting"),
  vadThresholdOutput: document.querySelector("#vad-threshold-output"),
  silenceSetting: document.querySelector("#silence-setting"),
  silenceOutput: document.querySelector("#silence-output"),
  prefixSetting: document.querySelector("#prefix-setting"),
  prefixOutput: document.querySelector("#prefix-output"),
  idleSetting: document.querySelector("#idle-setting"),
  eagernessSetting: document.querySelector("#eagerness-setting"),
  interruptSetting: document.querySelector("#interrupt-setting"),
  serverVadSettings: document.querySelector("#server-vad-settings"),
  semanticVadSettings: document.querySelector("#semantic-vad-settings"),
  restoreSettings: document.querySelector("#restore-settings"),
  currentCall: document.querySelector("#current-call"),
  timeline: document.querySelector("#call-timeline"),
};

const state = {
  config: null,
  calls: [],
  selectedCallSid: null,
  pendingCallPayload: null,
  toastTimer: null,
  submitting: false,
  elevenLabsOptions: null,
  loadingElevenLabsOptions: false,
  generatingVoicePreview: false,
  voicePreviewObjectUrl: null,
  voicePreviewRevision: 0,
};

const presets = {
  prospecting:
    "Você é uma assistente comercial da LipePay. Conduza uma conversa breve, natural e cordial para entender se a pessoa tem interesse em conhecer a solução. Faça uma pergunta por vez, não pressione e respeite imediatamente qualquer recusa.",
  qualification:
    "Você é uma assistente de qualificação da LipePay. Entenda de forma objetiva o contexto da pessoa, a necessidade principal e o melhor momento para um contato humano. Não invente informações e faça no máximo três perguntas curtas.",
  scheduling:
    "Você é uma assistente de agendamento da LipePay. Confirme o interesse da pessoa em receber contato e pergunte qual período do dia é mais conveniente. Não confirme horários que não estejam disponíveis e explique que um atendente fará a confirmação final.",
};

const activeStatuses = new Set([
  "queued",
  "initiated",
  "ringing",
  "in-progress",
]);

const statusCopy = {
  queued: ["Na fila", "active"],
  initiated: ["Preparando", "active"],
  ringing: ["Chamando", "active"],
  "in-progress": ["Em andamento", "active"],
  completed: ["Finalizada", "success"],
  busy: ["Ocupado", "warning"],
  "no-answer": ["Sem resposta", "warning"],
  failed: ["Falhou", "error"],
  canceled: ["Cancelada", "error"],
};

async function loadDashboard({ quiet = false } = {}) {
  try {
    const response = await fetch("/api/dashboard", {
      cache: "no-store",
      headers: { Accept: "application/json" },
    });
    const data = await response.json();
    if (!response.ok) {
      throw new Error(data.error || "Não foi possível carregar o painel.");
    }

    const firstLoad = state.config === null;
    state.config = data;
    state.calls = data.calls;

    if (firstLoad) {
      hydrateConfiguration(data);
    }

    renderCalls();
    renderSelectedCall();
  } catch (error) {
    if (!quiet) {
      showToast(getErrorMessage(error), true);
    }
  }
}

function hydrateConfiguration(config) {
  elements.transportStatus.textContent =
    config.voiceTransport === "media-stream"
      ? "Media Stream ativo"
      : "SIP ativo";
  elements.testModePill.hidden = !config.testMode;
  elements.instructions.value = config.defaultInstructions;
  updatePromptState();
  hydrateProviders(config.providers);
  hydrateCallSettings(config.callDefaults);

  elements.destination.replaceChildren();
  if (config.allowedDestinations.length === 0) {
    elements.destination.append(
      new Option("Nenhum número autorizado", ""),
    );
    elements.startCall.disabled = true;
    return;
  }

  for (const destination of config.allowedDestinations) {
    elements.destination.append(
      new Option(maskDestination(destination), destination),
    );
  }
}

function hydrateProviders(providers) {
  const elevenLabsOption = elements.providerSetting.querySelector(
    'option[value="elevenlabs"]',
  );
  const available = providers?.elevenlabs?.available === true;
  elevenLabsOption.disabled = !available;
  elevenLabsOption.textContent = available
    ? "ElevenLabs Agent"
    : "ElevenLabs Agent — configurar .env";
}

function hydrateCallSettings(defaults) {
  elements.providerSetting.value = defaults.provider || "openai";
  elements.voiceSetting.value = defaults.voice;
  elements.modelSetting.value = defaults.model;
  elements.durationSetting.value = String(defaults.maxCallDurationSeconds);
  elements.reasoningSetting.value = defaults.reasoningEffort;
  elements.speedSetting.value = String(defaults.outputSpeed);
  elements.noiseSetting.value = defaults.noiseReduction;
  elements.elevenLabsStability.value = String(
    defaults.elevenlabs?.stability ?? 0.5,
  );
  elements.elevenLabsSimilarity.value = String(
    defaults.elevenlabs?.similarityBoost ?? 0.8,
  );
  elements.elevenLabsSpeed.value = String(
    defaults.elevenlabs?.speed ?? 1,
  );
  elements.elevenLabsStyle.value = "0";
  elements.elevenLabsFirstMessage.value = "";
  elements.elevenLabsKeywords.value = "";
  elements.elevenLabsSoftTimeout.value = "";
  elements.vadModeSetting.value = defaults.vad.type;
  elements.interruptSetting.checked = defaults.vad.interruptResponse;

  if (defaults.vad.type === "server_vad") {
    elements.vadThresholdSetting.value = String(defaults.vad.threshold);
    elements.silenceSetting.value = String(defaults.vad.silenceDurationMs);
    elements.prefixSetting.value = String(defaults.vad.prefixPaddingMs);
    elements.idleSetting.value = String(defaults.vad.idleTimeoutMs ?? 0);
  } else {
    elements.eagernessSetting.value = defaults.vad.eagerness;
  }

  updateSettingsDisplay();
}

function updateSettingsDisplay() {
  const isOpenAI = elements.providerSetting.value === "openai";
  const isServerVad = elements.vadModeSetting.value === "server_vad";
  elements.elevenLabsNotice.hidden = isOpenAI;
  elements.elevenLabsSettings.hidden = isOpenAI;
  for (const setting of elements.openAISettings) {
    setting.hidden = !isOpenAI;
  }
  if (isOpenAI) {
    elements.serverVadSettings.hidden = !isServerVad;
    elements.semanticVadSettings.hidden = isServerVad;
  }
  elements.speedOutput.textContent =
    `${Number(elements.speedSetting.value).toFixed(2).replace(".", ",")}×`;
  elements.vadThresholdOutput.textContent =
    Number(elements.vadThresholdSetting.value)
      .toFixed(2)
      .replace(".", ",");
  elements.silenceOutput.textContent =
    `${elements.silenceSetting.value} ms`;
  elements.prefixOutput.textContent =
    `${elements.prefixSetting.value} ms`;
  elements.elevenLabsStabilityOutput.textContent =
    formatDecimal(elements.elevenLabsStability.value);
  elements.elevenLabsSimilarityOutput.textContent =
    formatDecimal(elements.elevenLabsSimilarity.value);
  elements.elevenLabsSpeedOutput.textContent =
    `${formatDecimal(elements.elevenLabsSpeed.value)}×`;
  elements.elevenLabsStyleOutput.textContent =
    formatDecimal(elements.elevenLabsStyle.value);
  const formatDescription =
    elements.voicePreviewFormat.value === "opus"
      ? " O download será OGG/Opus, compatível com áudio do WhatsApp."
      : " O download será MP3.";
  const previewUsesAudioTags =
    !isOpenAI && /\[[^\]]+\]/.test(elements.voicePreviewText.value);
  elements.voicePreviewHelp.textContent =
    (isOpenAI
      ? "A amostra usa a voz e a velocidade selecionadas na OpenAI."
      : previewUsesAudioTags
        ? "Com Audio Tags, a prévia usa eleven_v3: só Estabilidade e Style entram no payload. Similaridade, velocidade e Speaker Boost não existem no v3 — use tags como [pause], [rushed] ou [drawn out] para ritmo."
        : "Sem Audio Tags, a prévia usa o modelo do Agent (em geral Flash): estabilidade, similaridade, velocidade, Style e speaker boost vão no payload.") +
    (isOpenAI
      ? ""
      : " Na ligação, o Agent aceita só voz, estabilidade, similaridade e velocidade (até 1,20×); Style não tem override por chamada. A prévia Flash aceita velocidade até 2,00×.") +
    ` A geração consome créditos de TTS.${formatDescription}`;
}

function collectCallSettings() {
  const isServerVad = elements.vadModeSetting.value === "server_vad";
  const isElevenLabs =
    elements.providerSetting.value === "elevenlabs";
  const selectedElevenLabsVoice = getSelectedElevenLabsVoice();
  const firstMessage = elements.elevenLabsFirstMessage.value.trim();
  const keywords = elements.elevenLabsKeywords.value
    .split(",")
    .map((keyword) => keyword.trim())
    .filter(Boolean)
    .slice(0, 20);
  const softTimeoutMessage =
    elements.elevenLabsSoftTimeout.value.trim();

  return {
    provider: elements.providerSetting.value,
    voice: elements.voiceSetting.value,
    model: elements.modelSetting.value,
    maxCallDurationSeconds: Number(elements.durationSetting.value),
    outputSpeed: Number(elements.speedSetting.value),
    reasoningEffort: elements.reasoningSetting.value,
    noiseReduction: elements.noiseSetting.value,
    ...(isElevenLabs
      ? {
          elevenlabs: {
            ...(elements.elevenLabsVoice.value
              ? {
                  voiceId: elements.elevenLabsVoice.value,
                  voiceSource:
                    selectedElevenLabsVoice?.source || "account",
                  ...(selectedElevenLabsVoice?.source === "library"
                    ? {
                        voiceOwnerId:
                          selectedElevenLabsVoice.publicOwnerId,
                        voiceName: selectedElevenLabsVoice.name,
                      }
                    : {}),
                }
              : {}),
            ...(elements.elevenLabsLlm.value
              ? { llm: elements.elevenLabsLlm.value }
              : {}),
            stability: Number(elements.elevenLabsStability.value),
            speed: Number(elements.elevenLabsSpeed.value),
            similarityBoost: Number(
              elements.elevenLabsSimilarity.value,
            ),
            ...(firstMessage ? { firstMessage } : {}),
            ...(keywords.length > 0 ? { keywords } : {}),
            ...(softTimeoutMessage ? { softTimeoutMessage } : {}),
          },
        }
      : {}),
    vad: isServerVad
      ? {
          type: "server_vad",
          threshold: Number(elements.vadThresholdSetting.value),
          prefixPaddingMs: Number(elements.prefixSetting.value),
          silenceDurationMs: Number(elements.silenceSetting.value),
          idleTimeoutMs:
            Number(elements.idleSetting.value) === 0
              ? null
              : Number(elements.idleSetting.value),
          interruptResponse: elements.interruptSetting.checked,
        }
      : {
          type: "semantic_vad",
          eagerness: elements.eagernessSetting.value,
          interruptResponse: elements.interruptSetting.checked,
        },
  };
}

async function loadElevenLabsOptions({ force = false } = {}) {
  if (
    state.loadingElevenLabsOptions ||
    (!force && state.elevenLabsOptions !== null)
  ) {
    return;
  }
  if (state.config?.providers?.elevenlabs?.available !== true) {
    return;
  }

  state.loadingElevenLabsOptions = true;
  elements.refreshElevenLabs.disabled = true;
  elements.elevenLabsOptionsStatus.textContent =
    "Carregando vozes e modelos da sua conta...";

  try {
    const response = await fetch(
      "/api/dashboard/elevenlabs/options",
      {
        cache: "no-store",
        headers: { Accept: "application/json" },
      },
    );
    const result = await response.json();
    if (!response.ok) {
      throw new Error(formatApiError(result));
    }

    state.elevenLabsOptions = result;
    populateElevenLabsVoices(result.voices, result.defaults.voiceId);
    populateElevenLabsLlms(result.llms, result.defaults.llm);
    applyElevenLabsDefaults(result.defaults);
    renderElevenLabsOptionsStatus(result.voices);
  } catch (error) {
    state.elevenLabsOptions = null;
    elements.elevenLabsOptionsStatus.textContent =
      "Não foi possível carregar as opções. Verifique Voices → Read na chave.";
    showToast(getErrorMessage(error), true);
  } finally {
    state.loadingElevenLabsOptions = false;
    elements.refreshElevenLabs.disabled = false;
  }
}

function populateElevenLabsVoices(voices, defaultVoiceId) {
  elements.elevenLabsVoice.replaceChildren();
  if (!Array.isArray(voices) || voices.length === 0) {
    elements.elevenLabsVoice.append(
      new Option("Nenhuma voz disponível na conta", ""),
    );
    elements.elevenLabsVoice.disabled = true;
    updateVoicePreview();
    return;
  }

  const groups = [
    ["account", "female", "Femininas brasileiras — na sua conta"],
    ["library", "female", "Femininas brasileiras — biblioteca"],
    ["account", "male", "Masculinas brasileiras — na sua conta"],
    ["library", "male", "Masculinas brasileiras — biblioteca"],
    ["account", "neutral", "Neutras brasileiras — na sua conta"],
    ["library", "neutral", "Neutras brasileiras — biblioteca"],
  ];
  const genderLabels = {
    female: "Feminina",
    male: "Masculina",
    neutral: "Neutra",
  };

  for (const [source, gender, label] of groups) {
    const matchingVoices = voices.filter(
      (voice) => voice.source === source && voice.gender === gender,
    );
    if (matchingVoices.length === 0) continue;

    const group = document.createElement("optgroup");
    group.label = `${label} (${matchingVoices.length})`;
    for (const voice of matchingVoices) {
      const origin =
        voice.source === "account"
          ? "Na conta"
          : "Será adicionada ao testar ou iniciar";
      group.append(
        new Option(
          `${voice.name} — ${genderLabels[voice.gender]} · ${origin}`,
          voice.id,
        ),
      );
    }
    elements.elevenLabsVoice.append(group);
  }
  elements.elevenLabsVoice.disabled = false;
  elements.elevenLabsVoice.value =
    voices.some((voice) => voice.id === defaultVoiceId)
      ? defaultVoiceId
      : voices[0].id;
  updateVoicePreview();
}

function populateElevenLabsLlms(llms, defaultLlm) {
  elements.elevenLabsLlm.replaceChildren();
  if (!Array.isArray(llms) || llms.length === 0) {
    elements.elevenLabsLlm.append(
      new Option("Usar modelo padrão do Agent", ""),
    );
    elements.elevenLabsLlm.disabled = true;
    return;
  }

  elements.elevenLabsLlm.append(
    new Option("Usar modelo padrão do Agent", ""),
  );
  for (const model of llms) {
    elements.elevenLabsLlm.append(
      new Option(model.label, model.id),
    );
  }
  elements.elevenLabsLlm.disabled = false;
  elements.elevenLabsLlm.value =
    llms.some((model) => model.id === defaultLlm) ? defaultLlm : "";
}

function applyElevenLabsDefaults(defaults) {
  elements.elevenLabsStability.value = String(defaults.stability ?? 0.5);
  elements.elevenLabsSimilarity.value = String(
    defaults.similarityBoost ?? 0.8,
  );
  elements.elevenLabsSpeed.value = String(defaults.speed ?? 1);
  updateSettingsDisplay();
}

async function toggleVoicePreview() {
  const audio = elements.voicePreviewAudio;
  if (!audio.paused) {
    audio.pause();
    audio.currentTime = 0;
    updateVoicePreview();
    return;
  }

  if (state.voicePreviewObjectUrl) {
    await audio.play();
    return;
  }

  const text = elements.voicePreviewText.value.trim();
  const request = buildVoicePreviewRequest(text);
  if (!request || state.generatingVoicePreview) return;
  const previewRevision = state.voicePreviewRevision;

  state.generatingVoicePreview = true;
  elements.previewVoice.disabled = true;
  elements.previewVoice.textContent = "Gerando áudio...";
  try {
    const response = await fetch(request.url, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-LipePay-Dashboard": "local",
      },
      body: JSON.stringify(request.body),
    });
    if (!response.ok) {
      const result = await response.json().catch(() => ({}));
      throw new Error(formatApiError(result));
    }

    if (previewRevision !== state.voicePreviewRevision) {
      return;
    }

    const importedVoiceId = response.headers.get("X-LipePay-Voice-Id");
    const elevenLabsVoice = request.elevenLabsVoice;
    if (
      importedVoiceId &&
      elevenLabsVoice &&
      importedVoiceId !== elevenLabsVoice.id
    ) {
      elevenLabsVoice.id = importedVoiceId;
      elevenLabsVoice.source = "account";
      delete elevenLabsVoice.publicOwnerId;
      populateElevenLabsVoices(
        state.elevenLabsOptions.voices,
        importedVoiceId,
      );
      renderElevenLabsOptionsStatus(
        state.elevenLabsOptions.voices,
      );
    }

    if (state.voicePreviewObjectUrl) {
      URL.revokeObjectURL(state.voicePreviewObjectUrl);
    }
    state.voicePreviewObjectUrl = URL.createObjectURL(
      await response.blob(),
    );
    audio.src = state.voicePreviewObjectUrl;
    audio.hidden = false;
    elements.downloadVoicePreview.href = state.voicePreviewObjectUrl;
    elements.downloadVoicePreview.hidden = false;
    await audio.play();
  } catch (error) {
    showToast(getErrorMessage(error), true);
  } finally {
    state.generatingVoicePreview = false;
    if (audio.paused) {
      updateVoicePreview();
    }
  }
}

function buildVoicePreviewRequest(text) {
  if (!text) return null;
  if (elements.providerSetting.value === "openai") {
    return {
      url: "/api/dashboard/openai/preview",
      body: {
        voice: elements.voiceSetting.value,
        text,
        speed: Number(elements.speedSetting.value),
        format: elements.voicePreviewFormat.value,
      },
    };
  }

  const voice = getSelectedElevenLabsVoice();
  if (!voice) return null;
  return {
    url: "/api/dashboard/elevenlabs/preview",
    elevenLabsVoice: voice,
    body: {
      voiceId: voice.id,
      voiceSource: voice.source,
      ...(voice.publicOwnerId
        ? { voiceOwnerId: voice.publicOwnerId }
        : {}),
      voiceName: voice.name,
      text,
      modelId:
        state.elevenLabsOptions?.defaults?.ttsModelId ||
        "eleven_flash_v2_5",
      stability: Number(elements.elevenLabsStability.value),
      similarityBoost: Number(elements.elevenLabsSimilarity.value),
      speed: Number(elements.elevenLabsSpeed.value),
      style: Number(elements.elevenLabsStyle.value),
      format: elements.voicePreviewFormat.value,
    },
  };
}

function getSelectedElevenLabsVoice() {
  return state.elevenLabsOptions?.voices?.find(
    (voice) => voice.id === elements.elevenLabsVoice.value,
  );
}

function updateVoicePreview() {
  const hasVoice = elements.providerSetting.value === "openai"
    ? Boolean(elements.voiceSetting.value)
    : Boolean(getSelectedElevenLabsVoice());
  const hasText = elements.voicePreviewText.value.trim().length > 0;
  elements.previewVoice.disabled =
    !hasVoice || !hasText || state.generatingVoicePreview;
  if (state.generatingVoicePreview) return;
  elements.previewVoice.textContent =
    !elements.voicePreviewAudio.paused
      ? "■ Parar áudio"
      : state.voicePreviewObjectUrl
        ? "▶ Reproduzir áudio"
        : "▶ Gerar e ouvir";
}

function resetVoicePreview() {
  const audio = elements.voicePreviewAudio;
  state.voicePreviewRevision += 1;
  audio.pause();
  audio.removeAttribute("src");
  audio.load();
  audio.hidden = true;
  elements.downloadVoicePreview.hidden = true;
  elements.downloadVoicePreview.removeAttribute("href");
  if (state.voicePreviewObjectUrl) {
    URL.revokeObjectURL(state.voicePreviewObjectUrl);
    state.voicePreviewObjectUrl = null;
  }
  updateVoicePreview();
}

function updateVoicePreviewText() {
  elements.voicePreviewCount.textContent =
    `${elements.voicePreviewText.value.length.toLocaleString("pt-BR")} / 1.200`;
  resetVoicePreview();
}

function updateVoicePreviewFormat() {
  elements.downloadVoicePreview.download =
    elements.voicePreviewFormat.value === "opus"
      ? "teste-de-voz-lipepay-whatsapp.ogg"
      : "teste-de-voz-lipepay.mp3";
  updateSettingsDisplay();
  resetVoicePreview();
}

function renderElevenLabsOptionsStatus(voices) {
  const femaleVoices = voices.filter(
    (voice) => voice.gender === "female",
  ).length;
  const accountVoices = voices.filter(
    (voice) => voice.source === "account",
  ).length;
  elements.elevenLabsOptionsStatus.textContent =
    `${voices.length} vozes brasileiras: ${femaleVoices} femininas e ${accountVoices} já salvas na conta.`;
}

function formatDecimal(value) {
  return Number(value).toFixed(2).replace(".", ",");
}

function updatePromptState() {
  const length = elements.instructions.value.length;
  elements.promptCount.textContent =
    `${length.toLocaleString("pt-BR")} / 12.000`;
  elements.instructions.disabled = elements.useDefault.checked;
}

function restoreDefaultPrompt() {
  if (!state.config) return;
  elements.instructions.value = state.config.defaultInstructions;
  elements.useDefault.checked = true;
  elements.promptPreset.value = "default";
  updatePromptState();
}

async function requestCallConfirmation(event) {
  event.preventDefault();
  if (state.submitting || !state.config) return;

  const firstName = elements.firstName.value.trim();
  const to = elements.destination.value;
  const instructions = elements.instructions.value.trim();

  if (!to) {
    showToast("Selecione um telefone autorizado.", true);
    return;
  }
  if (!elements.useDefault.checked && instructions.length < 40) {
    showToast("O prompt personalizado precisa ter ao menos 40 caracteres.", true);
    elements.instructions.focus();
    return;
  }

  state.pendingCallPayload = {
    to,
    ...(firstName ? { firstName } : {}),
    ...(!elements.useDefault.checked ? { instructions } : {}),
    settings: collectCallSettings(),
  };
  elements.confirmationDialog.showModal();
}

async function handleDialogClose() {
  if (
    elements.confirmationDialog.returnValue !== "confirm" ||
    state.pendingCallPayload === null
  ) {
    state.pendingCallPayload = null;
    return;
  }

  const payload = state.pendingCallPayload;
  state.pendingCallPayload = null;
  await startCall(payload);
}

async function startCall(payload) {
  setSubmitting(true);
  try {
    const response = await fetch("/api/dashboard/calls", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-LipePay-Dashboard": "local",
      },
      body: JSON.stringify(payload),
    });
    const result = await response.json();
    if (!response.ok) {
      throw new Error(formatApiError(result));
    }

    state.selectedCallSid = result.callSid;
    showToast("Ligação iniciada. Acompanhando o status em tempo real.");
    await loadDashboard({ quiet: true });
  } catch (error) {
    showToast(getErrorMessage(error), true);
  } finally {
    setSubmitting(false);
  }
}

async function endSelectedCall() {
  if (!state.selectedCallSid || state.submitting) return;
  setSubmitting(true);
  try {
    const response = await fetch(
      `/api/dashboard/calls/${encodeURIComponent(state.selectedCallSid)}/end`,
      {
        method: "POST",
        headers: { "X-LipePay-Dashboard": "local" },
      },
    );
    const result = await response.json();
    if (!response.ok) {
      throw new Error(formatApiError(result));
    }
    showToast("Ligação encerrada.");
    await loadDashboard({ quiet: true });
  } catch (error) {
    showToast(getErrorMessage(error), true);
  } finally {
    setSubmitting(false);
  }
}

function renderCalls() {
  if (state.calls.length === 0) {
    elements.callsBody.innerHTML =
      '<tr class="empty-row"><td colspan="4">Nenhuma ligação nesta sessão.</td></tr>';
    return;
  }

  if (
    state.selectedCallSid === null ||
    !state.calls.some((call) => call.callSid === state.selectedCallSid)
  ) {
    state.selectedCallSid = state.calls[0].callSid;
  }

  elements.callsBody.replaceChildren(
    ...state.calls.slice(0, 6).map((call) => {
      const row = document.createElement("tr");
      const [label, tone] = getStatusMeta(call.status);
      const name = call.firstName || "Contato";
      row.innerHTML = `
        <td>
          <div class="contact-cell">
            <span class="avatar">${escapeHtml(name.slice(0, 1).toUpperCase())}</span>
            <div class="contact-copy">
              <strong>${escapeHtml(name)}</strong>
              <span>${escapeHtml(call.destination)}</span>
            </div>
          </div>
        </td>
        <td><span class="call-status ${tone}">${label}</span></td>
        <td>${formatCallDuration(call)}</td>
        <td><button class="row-action" type="button" aria-label="Acompanhar ${escapeHtml(name)}" title="Acompanhar chamada">›</button></td>
      `;
      row.querySelector("button").addEventListener("click", () => {
        state.selectedCallSid = call.callSid;
        renderSelectedCall();
      });
      return row;
    }),
  );
}

function renderSelectedCall() {
  const call = state.calls.find(
    (item) => item.callSid === state.selectedCallSid,
  );
  const steps = [...elements.timeline.querySelectorAll(".timeline-step")];
  const lines = [...elements.timeline.querySelectorAll(".timeline-line")];

  for (const step of steps) {
    step.classList.remove("complete", "current");
    step.querySelector("small").textContent = "Aguardando início";
  }
  for (const line of lines) line.classList.remove("complete");

  if (!call) {
    elements.currentCall.innerHTML =
      "<span>Nenhuma chamada selecionada</span><strong>Pronto para o primeiro teste</strong>";
    elements.endCall.hidden = true;
    return;
  }

  const stage = getCallStage(call.status);
  const currentIndex = stage === "done" ? 2 : stage;

  steps.forEach((step, index) => {
    if (stage === "done" || index < currentIndex) {
      step.classList.add("complete");
      step.querySelector("small").textContent = "Concluído";
    } else if (index === currentIndex) {
      step.classList.add("current");
      step.querySelector("small").textContent = "Agora";
    }
  });
  lines.forEach((line, index) => {
    if (stage === "done" || index < currentIndex) {
      line.classList.add("complete");
    }
  });

  const [statusLabel] = getStatusMeta(call.status);
  elements.currentCall.innerHTML = `
    <span>${escapeHtml(call.firstName || "Contato")} · ${escapeHtml(call.destination)}</span>
    <strong>${escapeHtml(statusLabel)} · ${escapeHtml(shortSid(call.callSid))}</strong>
  `;
  elements.endCall.hidden = !activeStatuses.has(call.status);
}

function getCallStage(status) {
  if (status === "queued" || status === "initiated") return 0;
  if (status === "ringing") return 1;
  if (status === "in-progress") return 2;
  return "done";
}

function getStatusMeta(status) {
  return statusCopy[status] || [capitalize(status), "warning"];
}

function setSubmitting(value) {
  state.submitting = value;
  elements.startCall.disabled = value;
  elements.endCall.disabled = value;
  elements.startCall.querySelector("span:last-child").textContent = value
    ? "Processando..."
    : "Iniciar ligação";
}

function formatCallDuration(call) {
  if (typeof call.durationSeconds === "number") {
    return formatDuration(call.durationSeconds);
  }
  if (activeStatuses.has(call.status)) {
    return "Ao vivo";
  }
  return "—";
}

function formatDuration(totalSeconds) {
  const minutes = Math.floor(totalSeconds / 60);
  const seconds = totalSeconds % 60;
  if (minutes === 0) return `${seconds}s`;
  if (seconds === 0) return `${minutes} min`;
  return `${minutes}m ${String(seconds).padStart(2, "0")}s`;
}

function maskDestination(value) {
  return value.length > 7
    ? `${value.slice(0, 3)} •••••• ${value.slice(-4)}`
    : value;
}

function shortSid(value) {
  return `${value.slice(0, 6)}…${value.slice(-4)}`;
}

function capitalize(value) {
  if (!value) return "—";
  return value.slice(0, 1).toUpperCase() + value.slice(1);
}

function formatApiError(result) {
  if (Array.isArray(result.issues) && result.issues.length > 0) {
    return result.issues.map((issue) => issue.message).join(" ");
  }
  return result.error || "A solicitação não pôde ser concluída.";
}

function getErrorMessage(error) {
  return error instanceof Error
    ? error.message
    : "Ocorreu um erro inesperado.";
}

function escapeHtml(value) {
  return String(value)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#039;");
}

function showToast(message, isError = false) {
  window.clearTimeout(state.toastTimer);
  elements.toast.textContent = message;
  elements.toast.classList.toggle("error", isError);
  elements.toast.classList.add("visible");
  state.toastTimer = window.setTimeout(() => {
    elements.toast.classList.remove("visible");
  }, 4200);
}

elements.form.addEventListener("submit", requestCallConfirmation);
elements.confirmationDialog.addEventListener("close", handleDialogClose);
elements.endCall.addEventListener("click", endSelectedCall);
elements.refreshCalls.addEventListener("click", () => loadDashboard());
elements.restorePrompt.addEventListener("click", restoreDefaultPrompt);
elements.restoreSettings.addEventListener("click", () => {
  if (state.config) {
    hydrateCallSettings(state.config.callDefaults);
    resetVoicePreview();
    showToast("Configurações restauradas para os padrões do servidor.");
  }
});
elements.useDefault.addEventListener("change", updatePromptState);
elements.instructions.addEventListener("input", () => {
  elements.useDefault.checked = false;
  updatePromptState();
});
elements.promptPreset.addEventListener("change", () => {
  const preset = elements.promptPreset.value;
  if (preset === "default") {
    restoreDefaultPrompt();
    return;
  }
  elements.instructions.value = presets[preset];
  elements.useDefault.checked = false;
  updatePromptState();
});
elements.providerSetting.addEventListener("change", () => {
  updateSettingsDisplay();
  resetVoicePreview();
  if (elements.providerSetting.value === "elevenlabs") {
    loadElevenLabsOptions();
  }
});
elements.refreshElevenLabs.addEventListener("click", () =>
  loadElevenLabsOptions({ force: true }),
);
elements.elevenLabsVoice.addEventListener(
  "change",
  resetVoicePreview,
);
elements.voiceSetting.addEventListener("change", resetVoicePreview);
elements.voicePreviewText.addEventListener(
  "input",
  updateVoicePreviewText,
);
elements.voicePreviewFormat.addEventListener(
  "change",
  updateVoicePreviewFormat,
);
elements.previewVoice.addEventListener(
  "click",
  toggleVoicePreview,
);
elements.voicePreviewAudio.addEventListener(
  "play",
  updateVoicePreview,
);
elements.voicePreviewAudio.addEventListener(
  "pause",
  updateVoicePreview,
);
elements.voicePreviewAudio.addEventListener(
  "ended",
  updateVoicePreview,
);
elements.elevenLabsStability.addEventListener(
  "input",
  () => {
    updateSettingsDisplay();
    resetVoicePreview();
  },
);
elements.elevenLabsSimilarity.addEventListener(
  "input",
  () => {
    updateSettingsDisplay();
    resetVoicePreview();
  },
);
elements.elevenLabsSpeed.addEventListener(
  "input",
  () => {
    updateSettingsDisplay();
    resetVoicePreview();
  },
);
elements.elevenLabsStyle.addEventListener("input", () => {
  updateSettingsDisplay();
  resetVoicePreview();
});
elements.vadModeSetting.addEventListener("change", updateSettingsDisplay);
elements.speedSetting.addEventListener("input", () => {
  updateSettingsDisplay();
  resetVoicePreview();
});
elements.vadThresholdSetting.addEventListener(
  "input",
  updateSettingsDisplay,
);
elements.silenceSetting.addEventListener("input", updateSettingsDisplay);
elements.prefixSetting.addEventListener("input", updateSettingsDisplay);

loadDashboard();
window.setInterval(() => loadDashboard({ quiet: true }), 2000);

module ApplicationHelper
  TASK_STATUS_LABELS = {
    "pending" => "Pendente",
    "scheduled" => "Agendada",
    "in_progress" => "Em andamento",
    "completed" => "Concluída",
    "cancelled" => "Cancelada",
    "failed" => "Falhou"
  }.freeze

  TASK_PRIORITY_LABELS = {
    "low" => "Baixa",
    "normal" => "Normal",
    "high" => "Alta",
    "urgent" => "Urgente"
  }.freeze

  TASK_TYPE_LABELS = {
    "manual" => "Manual",
    "phone_call" => "Ligação",
    "whatsapp_message" => "Solicitar WhatsApp",
    "integration" => "Integração"
  }.freeze

  MEMBERSHIP_ROLE_LABELS = {
    "owner" => "Proprietário",
    "admin" => "Administrador",
    "operator" => "Operador",
    "analyst" => "Analista"
  }.freeze

  AGENT_STATUS_LABELS = {
    "draft" => "Rascunho",
    "published" => "Publicado",
    "archived" => "Arquivado"
  }.freeze

  AGENT_PROVIDER_LABELS = {
    "openai" => "OpenAI Realtime",
    "elevenlabs" => "ElevenLabs Agent"
  }.freeze

  AGENT_CHANNEL_LABELS = {
    "outbound" => "Ativo · saída",
    "inbound" => "Receptivo · entrada",
    "multichannel" => "Multicanal"
  }.freeze

  CADENCE_STATUS_LABELS = AGENT_STATUS_LABELS

  CADENCE_TRIGGER_LABELS = {
    "manual" => "Entrada manual",
    "contact_added" => "Contato adicionado",
    "api" => "Requisição pela API"
  }.freeze

  CADENCE_STEP_TYPE_LABELS = {
    "phone_call" => "Ligação",
    "whatsapp_message" => "WhatsApp",
    "wait" => "Espera",
    "condition" => "Condição",
    "webhook" => "Webhook",
    "manual_task" => "Handoff humano",
    "end_flow" => "Encerramento"
  }.freeze

  CONTACT_STATUS_LABELS = {
    "active" => "Ativo",
    "suppressed" => "Suprimido"
  }.freeze

  CONTACT_CONSENT_LABELS = {
    "pending" => "Pendente",
    "granted" => "Autorizado",
    "revoked" => "Revogado"
  }.freeze

  CAMPAIGN_STATUS_LABELS = {
    "draft" => "Rascunho",
    "scheduled" => "Agendada",
    "active" => "Ativa",
    "paused" => "Pausada",
    "completed" => "Concluída",
    "archived" => "Arquivada"
  }.freeze

  CAMPAIGN_CHANNEL_LABELS = {
    "voice" => "Voz",
    "whatsapp" => "WhatsApp",
    "multichannel" => "Voz + WhatsApp"
  }.freeze

  CAMPAIGN_CONTACT_STATUS_LABELS = {
    "pending" => "Pendente",
    "eligible" => "Elegível",
    "in_progress" => "Em andamento",
    "completed" => "Concluído",
    "skipped" => "Ignorado",
    "failed" => "Falhou"
  }.freeze

  VOICE_OPERATION_STATUS_LABELS = {
    "accepted" => "Aceita",
    "scheduled" => "Agendada",
    "dispatching" => "Enviando",
    "in_progress" => "Em andamento",
    "awaiting_outcome" => "Aguardando resultado",
    "completed" => "Concluída",
    "failed" => "Falhou",
    "canceled" => "Cancelada"
  }.freeze

  CALL_ATTEMPT_STATUS_LABELS = {
    "created" => "Criada",
    "dispatching" => "Enviando",
    "queued" => "Na fila",
    "ringing" => "Chamando",
    "in_progress" => "Atendida",
    "completed" => "Concluída",
    "busy" => "Ocupado",
    "no_answer" => "Não atendeu",
    "canceled" => "Cancelada",
    "failed" => "Falhou"
  }.freeze

  STATUS_BADGE_CLASSES = {
    "draft" => "bg-amber-50 text-amber-700 ring-amber-200",
    "published" => "bg-emerald-50 text-emerald-700 ring-emerald-200",
    "archived" => "bg-slate-100 text-slate-600 ring-slate-200"
  }.freeze

  def task_status_label(status)
    TASK_STATUS_LABELS.fetch(status.to_s)
  end

  def task_priority_label(priority)
    TASK_PRIORITY_LABELS.fetch(priority.to_s)
  end

  def task_type_label(task_type)
    TASK_TYPE_LABELS.fetch(task_type.to_s)
  end

  def membership_role_label(role)
    MEMBERSHIP_ROLE_LABELS.fetch(role.to_s)
  end

  def agent_status_label(status)
    AGENT_STATUS_LABELS.fetch(status.to_s)
  end

  def agent_provider_label(provider)
    AGENT_PROVIDER_LABELS.fetch(provider.to_s)
  end

  def agent_channel_label(channel_mode)
    AGENT_CHANNEL_LABELS.fetch(channel_mode.to_s)
  end

  def cadence_status_label(status)
    CADENCE_STATUS_LABELS.fetch(status.to_s)
  end

  def cadence_trigger_label(trigger_type)
    CADENCE_TRIGGER_LABELS.fetch(trigger_type.to_s)
  end

  def cadence_step_type_label(step_type)
    CADENCE_STEP_TYPE_LABELS.fetch(step_type.to_s)
  end

  def operation_status_badge(status)
    classes = STATUS_BADGE_CLASSES.fetch(status.to_s)
    label = AGENT_STATUS_LABELS.fetch(status.to_s)
    content_tag(:span, label, class: "inline-flex rounded-full px-2.5 py-1 text-xs font-bold ring-1 ring-inset #{classes}")
  end

  def cadence_step_summary(step)
    config = step.configuration

    case step.step_type
    when "phone_call"
      config["outcome"].present? ? "Resultado esperado: #{config['outcome']}" : "Usa o agente padrão do fluxo"
    when "whatsapp_message"
      config["message_template"].presence || "Template ainda não informado"
    when "wait"
      [ config["wait_amount"], config["wait_unit"] ].compact_blank.join(" ").presence || "Duração ainda não informada"
    when "condition"
      [ config["condition_field"], config["condition_operator"], config["condition_value"] ].compact_blank.join(" ").presence || "Regra ainda não informada"
    when "webhook"
      config["webhook_url"].presence || "Destino ainda não informado"
    when "manual_task"
      config["task_instructions"].presence || "Instruções ainda não informadas"
    else
      "Finaliza a cadência para este contato"
    end
  end

  def cadence_step_icon(step_type)
    {
      "phone_call" => "☎",
      "whatsapp_message" => "◍",
      "wait" => "◷",
      "condition" => "⑂",
      "webhook" => "↗",
      "manual_task" => "✓",
      "end_flow" => "■"
    }.fetch(step_type.to_s)
  end

  def contact_status_label(status)
    CONTACT_STATUS_LABELS.fetch(status.to_s)
  end

  def contact_consent_label(status)
    CONTACT_CONSENT_LABELS.fetch(status.to_s)
  end

  def campaign_status_label(status)
    CAMPAIGN_STATUS_LABELS.fetch(status.to_s)
  end

  def campaign_channel_label(channel)
    CAMPAIGN_CHANNEL_LABELS.fetch(channel.to_s)
  end

  def campaign_contact_status_label(status)
    CAMPAIGN_CONTACT_STATUS_LABELS.fetch(status.to_s)
  end

  def voice_operation_status_badge(status)
    classes = {
      "accepted" => "bg-sky-50 text-sky-700 ring-sky-200",
      "scheduled" => "bg-violet-50 text-violet-700 ring-violet-200",
      "dispatching" => "bg-amber-50 text-amber-700 ring-amber-200",
      "in_progress" => "bg-emerald-50 text-emerald-700 ring-emerald-200",
      "awaiting_outcome" => "bg-cyan-50 text-cyan-700 ring-cyan-200",
      "completed" => "bg-slate-100 text-slate-700 ring-slate-200",
      "failed" => "bg-rose-50 text-rose-700 ring-rose-200",
      "canceled" => "bg-slate-100 text-slate-500 ring-slate-200"
    }.fetch(status.to_s)
    content_tag(:span, VOICE_OPERATION_STATUS_LABELS.fetch(status.to_s), class: "inline-flex rounded-full px-2.5 py-1 text-xs font-bold ring-1 ring-inset #{classes}")
  end

  def call_attempt_status_label(status)
    CALL_ATTEMPT_STATUS_LABELS.fetch(status.to_s)
  end

  def voice_operation_purpose_label(purpose)
    { "appointment_confirmation" => "Confirmação de agendamento" }.fetch(purpose.to_s, purpose.to_s.humanize)
  end

  def mask_phone(phone)
    return "Não informado" if phone.blank?
    return "••••" if phone.length <= 6

    "#{phone.first(3)} •••••• #{phone.last(4)}"
  end

  def contact_consent_badge(status)
    classes = {
      "pending" => "bg-amber-50 text-amber-700 ring-amber-200",
      "granted" => "bg-emerald-50 text-emerald-700 ring-emerald-200",
      "revoked" => "bg-rose-50 text-rose-700 ring-rose-200"
    }.fetch(status.to_s)
    content_tag(:span, contact_consent_label(status), class: "inline-flex rounded-full px-2.5 py-1 text-xs font-bold ring-1 ring-inset #{classes}")
  end

  def campaign_status_badge(status)
    classes = {
      "draft" => "bg-amber-50 text-amber-700 ring-amber-200",
      "scheduled" => "bg-violet-50 text-violet-700 ring-violet-200",
      "active" => "bg-emerald-50 text-emerald-700 ring-emerald-200",
      "paused" => "bg-sky-50 text-sky-700 ring-sky-200",
      "completed" => "bg-slate-100 text-slate-700 ring-slate-200",
      "archived" => "bg-slate-100 text-slate-500 ring-slate-200"
    }.fetch(status.to_s)
    content_tag(:span, campaign_status_label(status), class: "inline-flex rounded-full px-2.5 py-1 text-xs font-bold ring-1 ring-inset #{classes}")
  end

  def format_local_datetime(value)
    return "Não informado" if value.blank?

    value.in_time_zone.strftime("%d/%m/%Y às %H:%M")
  end
end

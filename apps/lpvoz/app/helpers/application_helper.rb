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
    "whatsapp_message" => "WhatsApp",
    "integration" => "Integração"
  }.freeze

  MEMBERSHIP_ROLE_LABELS = {
    "owner" => "Proprietário",
    "admin" => "Administrador",
    "operator" => "Operador",
    "analyst" => "Analista"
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

  def format_local_datetime(value)
    return "Não informado" if value.blank?

    value.in_time_zone.strftime("%d/%m/%Y às %H:%M")
  end
end

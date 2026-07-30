class OperationTask < ApplicationRecord
  belongs_to :workspace
  belongs_to :created_by, class_name: "User", inverse_of: :created_operation_tasks
  belongs_to :assignee, class_name: "User", inverse_of: :assigned_operation_tasks, optional: true

  enum :task_type,
    {
      manual: "manual",
      phone_call: "phone_call",
      whatsapp_message: "whatsapp_message",
      integration: "integration"
    },
    default: :manual,
    validate: true

  enum :status,
    {
      pending: "pending",
      scheduled: "scheduled",
      in_progress: "in_progress",
      completed: "completed",
      cancelled: "cancelled",
      failed: "failed"
    },
    default: :pending,
    validate: true

  enum :priority,
    {
      low: "low",
      normal: "normal",
      high: "high",
      urgent: "urgent"
    },
    default: :normal,
    validate: true

  validates :title, presence: true, length: { maximum: 180 }
  validates :description, length: { maximum: 5_000 }
  validate :assignee_belongs_to_workspace
  validate :scheduled_at_is_present_when_scheduled

  scope :recent_first, -> { order(created_at: :desc) }
  scope :actionable, -> { where.not(status: %w[completed cancelled]) }
  scope :search, lambda { |term|
    escaped = sanitize_sql_like(term.to_s.strip)
    where("operation_tasks.title ILIKE :term OR operation_tasks.description ILIKE :term", term: "%#{escaped}%")
  }

  TRANSITIONS = {
    "pending" => %w[scheduled in_progress cancelled],
    "scheduled" => %w[pending in_progress cancelled],
    "in_progress" => %w[completed failed cancelled],
    "completed" => %w[pending],
    "cancelled" => %w[pending],
    "failed" => %w[pending in_progress cancelled]
  }.freeze

  def start!
    transition_to!("in_progress", started_at: Time.current, completed_at: nil)
  end

  def complete!
    transition_to!("completed", completed_at: Time.current)
  end

  def cancel!
    transition_to!("cancelled", completed_at: Time.current)
  end

  def reopen!
    transition_to!("pending", started_at: nil, completed_at: nil)
  end

  def transition_to!(new_status, attributes = {})
    destination = new_status.to_s
    allowed = TRANSITIONS.fetch(status, [])
    raise ArgumentError, "Transição de #{status} para #{destination} não permitida" unless destination.in?(allowed)

    update!(attributes.merge(status: destination))
  end

  private
    def assignee_belongs_to_workspace
      return if assignee.blank? || workspace.blank?
      return if workspace.users.exists?(id: assignee_id)

      errors.add(:assignee, "precisa pertencer ao workspace")
    end

    def scheduled_at_is_present_when_scheduled
      return unless scheduled? && scheduled_at.blank?

      errors.add(:scheduled_at, "precisa ser informada para tarefas agendadas")
    end
end

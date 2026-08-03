class CallAttempt < ApplicationRecord
  include PublicIdentifiable

  public_id_prefix "cat"

  STATUS_RANK = {
    "created" => 0,
    "dispatching" => 1,
    "queued" => 2,
    "ringing" => 3,
    "in_progress" => 4,
    "completed" => 5,
    "busy" => 5,
    "no_answer" => 5,
    "canceled" => 5,
    "failed" => 5
  }.freeze

  TERMINAL_STATUSES = %w[completed busy no_answer canceled failed].freeze
  PROVIDERS = %w[fake openai elevenlabs].freeze

  belongs_to :workspace
  belongs_to :voice_operation
  has_many :call_events, dependent: :restrict_with_error
  has_one :call_outcome, dependent: :restrict_with_error
  has_many :cost_entries, dependent: :restrict_with_error

  enum :status,
    {
      created: "created",
      dispatching: "dispatching",
      queued: "queued",
      ringing: "ringing",
      in_progress: "in_progress",
      completed: "completed",
      busy: "busy",
      no_answer: "no_answer",
      canceled: "canceled",
      failed: "failed"
    },
    default: :created,
    validate: true

  validates :attempt_number, numericality: { only_integer: true, greater_than: 0 }, uniqueness: { scope: :voice_operation_id }
  validates :provider, inclusion: { in: PROVIDERS }
  validates :contract_version, presence: true, length: { maximum: 40 }
  validates :gateway_request_id, presence: true, uniqueness: { scope: :workspace_id }
  validates :external_call_id, uniqueness: { scope: %i[workspace_id provider] }, allow_nil: true
  validates :duration_seconds, :answered_duration_seconds, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validate :workspace_matches_operation

  def self.create_for_operation!(operation, provider:, metadata: {})
    operation.with_lock do
      operation.call_attempts.create!(
        workspace: operation.workspace,
        attempt_number: operation.call_attempts.maximum(:attempt_number).to_i + 1,
        provider:,
        gateway_request_id: SecureRandom.uuid,
        metadata:
      )
    end
  end

  def terminal?
    status.in?(TERMINAL_STATUSES)
  end

  def apply_gateway_status!(gateway_status, occurred_at:, duration_seconds: nil, failure_code: nil, failure_reason: nil)
    normalized_status = gateway_status.to_s == "answered" ? "in_progress" : gateway_status.to_s
    raise ArgumentError, "Unknown call status: #{gateway_status}" unless normalized_status.in?(STATUS_RANK)

    changed = false
    with_lock do
      attributes = timestamp_attributes(normalized_status, occurred_at)
      attributes[:duration_seconds] = duration_seconds if duration_seconds.present?
      attributes[:failure_code] = failure_code if failure_code.present?
      attributes[:failure_reason] = failure_reason if failure_reason.present?

      if STATUS_RANK.fetch(normalized_status) >= STATUS_RANK.fetch(status) && !terminal?
        attributes[:status] = normalized_status
        changed = normalized_status != status
      end

      update!(attributes) if attributes.any?
    end
    changed
  end

  private
    def timestamp_attributes(normalized_status, occurred_at)
      case normalized_status
      when "dispatching" then { dispatched_at: dispatched_at || occurred_at }
      when "queued" then { queued_at: queued_at || occurred_at }
      when "ringing" then { ringing_at: ringing_at || occurred_at }
      when "in_progress" then { answered_at: answered_at || occurred_at }
      when *TERMINAL_STATUSES then { ended_at: ended_at || occurred_at }
      else {}
      end
    end

    def workspace_matches_operation
      return if voice_operation.blank? || workspace.blank? || voice_operation.workspace_id == workspace_id

      errors.add(:workspace, "precisa ser o mesmo da operação")
    end
end

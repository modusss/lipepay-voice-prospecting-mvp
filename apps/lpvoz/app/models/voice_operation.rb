class VoiceOperation < ApplicationRecord
  include PublicIdentifiable

  public_id_prefix "vop"

  class InvalidTransition < StandardError; end

  TRANSITIONS = {
    "accepted" => %w[scheduled dispatching in_progress awaiting_outcome completed canceled failed],
    "scheduled" => %w[dispatching in_progress awaiting_outcome completed canceled failed],
    "dispatching" => %w[in_progress awaiting_outcome completed canceled failed],
    "in_progress" => %w[awaiting_outcome completed canceled failed],
    "awaiting_outcome" => %w[dispatching completed canceled failed],
    "completed" => [],
    "failed" => [],
    "canceled" => []
  }.freeze

  belongs_to :workspace
  belongs_to :contact, optional: true
  belongs_to :agent_version
  belongs_to :cadence_version, optional: true
  belongs_to :integration_installation, optional: true
  has_many :call_attempts, dependent: :restrict_with_error
  has_many :call_events, dependent: :restrict_with_error
  has_one :call_outcome, dependent: :restrict_with_error
  has_many :cost_entries, dependent: :restrict_with_error
  has_many :integration_deliveries, dependent: :restrict_with_error
  has_many :cadence_actions, dependent: :restrict_with_error

  enum :status,
    {
      accepted: "accepted",
      scheduled: "scheduled",
      dispatching: "dispatching",
      in_progress: "in_progress",
      awaiting_outcome: "awaiting_outcome",
      completed: "completed",
      failed: "failed",
      canceled: "canceled"
    },
    default: :accepted,
    validate: true

  normalizes :phone_e164, with: ->(phone) { phone.gsub(/[\s()-]/, "") }

  validates :external_reference, :idempotency_key, :request_fingerprint, :purpose, presence: true
  validates :external_reference, :idempotency_key, length: { maximum: 255 }
  validates :purpose, length: { maximum: 120 }
  validates :request_fingerprint, format: { with: /\A[a-f0-9]{64}\z/ }
  validates :idempotency_key, uniqueness: { scope: :workspace_id }
  validates :phone_e164, format: { with: /\A\+[1-9]\d{7,14}\z/ }
  validate :tenant_associations_match
  validate :json_attributes_are_objects

  scope :recent_first, -> { order(requested_at: :desc, created_at: :desc) }
  scope :actionable, -> { where.not(status: %w[completed failed canceled]) }

  def terminal?
    completed? || failed? || canceled?
  end

  def transition_to!(destination)
    destination = destination.to_s

    with_lock do
      return false if status == destination
      raise InvalidTransition, "Transition from #{status} to #{destination} is not allowed" unless destination.in?(TRANSITIONS.fetch(status))

      now = Time.current
      changes = { status: destination }
      changes[:started_at] = started_at || now if destination == "in_progress"
      changes[:completed_at] = now if destination.in?(%w[completed failed canceled])
      changes[:canceled_at] = now if destination == "canceled"
      update!(changes)
    end

    true
  end

  def cancel!
    transition_to!(:canceled)
  end

  private
    def tenant_associations_match
      if contact.present? && contact.workspace_id != workspace_id
        errors.add(:contact, "precisa pertencer ao workspace")
      end
      if agent_version.present? && agent_version.workspace_id != workspace_id
        errors.add(:agent_version, "precisa pertencer ao workspace")
      end
      if cadence_version.present? && cadence_version.workspace_id != workspace_id
        errors.add(:cadence_version, "precisa pertencer ao workspace")
      end
      if cadence_version.present? && agent_version.present? && cadence_version.snapshot["agent_id"] != agent_version.agent_id
        errors.add(:cadence_version, "precisa usar o mesmo agente da operação")
      end
      if integration_installation.present? && integration_installation.workspace_id != workspace_id
        errors.add(:integration_installation, "precisa pertencer ao workspace")
      end
    end

    def json_attributes_are_objects
      %i[contact_snapshot context_snapshot metadata].each do |attribute|
        errors.add(attribute, "precisa ser um objeto JSON") unless public_send(attribute).is_a?(Hash)
      end
    end
end

class CadenceAction < ApplicationRecord
  include PublicIdentifiable

  public_id_prefix "cda"

  belongs_to :workspace
  belongs_to :voice_operation

  enum :action_type,
    {
      call: "call",
      wait: "wait",
      request_whatsapp: "request_whatsapp",
      human_handoff: "human_handoff",
      end_flow: "end_flow"
    },
    validate: true

  enum :status,
    {
      pending: "pending",
      scheduled: "scheduled",
      completed: "completed",
      cancelled: "cancelled",
      failed: "failed"
    },
    default: :pending,
    validate: true

  validates :step_position, numericality: { only_integer: true, greater_than: 0 }, uniqueness: { scope: :voice_operation_id }
  validate :workspace_matches_operation
  validate :payload_is_an_object

  scope :wait_action, -> { where(action_type: :wait) }
  scope :human_handoff, -> { where(action_type: :human_handoff) }
  scope :pending_execution, -> { where(status: %i[pending scheduled]) }

  private
    def workspace_matches_operation
      return if workspace.blank? || voice_operation.blank? || workspace_id == voice_operation.workspace_id

      errors.add(:workspace, "precisa ser o mesmo da operação")
    end

    def payload_is_an_object
      errors.add(:payload, "precisa ser um objeto JSON") unless payload.is_a?(Hash)
    end
end

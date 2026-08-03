class CallEvent < ApplicationRecord
  belongs_to :workspace
  belongs_to :voice_operation
  belongs_to :call_attempt, optional: true
  has_one :cost_entry, dependent: :restrict_with_error

  enum :processing_status,
    { pending: "pending", processed: "processed", ignored: "ignored", failed: "failed" },
    default: :pending,
    validate: true

  validates :event_id, :event_type, :source, :occurred_at, :received_at, presence: true
  validates :event_id, uniqueness: { scope: :workspace_id }
  validate :tenant_associations_match
  validate :payload_is_an_object

  private
    def tenant_associations_match
      if voice_operation.present? && voice_operation.workspace_id != workspace_id
        errors.add(:voice_operation, "precisa pertencer ao workspace")
      end
      if call_attempt.present? && call_attempt.workspace_id != workspace_id
        errors.add(:call_attempt, "precisa pertencer ao workspace")
      end
    end

    def payload_is_an_object
      errors.add(:payload, "precisa ser um objeto JSON") unless payload.is_a?(Hash)
    end
end

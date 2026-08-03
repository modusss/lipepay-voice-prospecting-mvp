class CallOutcome < ApplicationRecord
  IDENTITY_STATUSES = %w[confirmed wrong_person not_determined].freeze
  NEXT_ACTIONS = %w[end human_handoff request_whatsapp].freeze

  belongs_to :workspace
  belongs_to :voice_operation
  belongs_to :call_attempt, optional: true

  validates :classification, :identity_status, :recorded_at, presence: true
  validates :voice_operation_id, uniqueness: true
  validates :classification, :next_action, length: { maximum: 120 }
  validates :summary, length: { maximum: 2_000 }
  validates :identity_status, inclusion: { in: IDENTITY_STATUSES }
  validates :next_action, inclusion: { in: NEXT_ACTIONS }, allow_nil: true
  validates :confidence, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 1 }, allow_nil: true
  validate :tenant_associations_match
  validate :collected_data_is_an_object

  private
    def tenant_associations_match
      if voice_operation.present? && voice_operation.workspace_id != workspace_id
        errors.add(:voice_operation, "precisa pertencer ao workspace")
      end
      if call_attempt.present? && call_attempt.workspace_id != workspace_id
        errors.add(:call_attempt, "precisa pertencer ao workspace")
      end
    end

    def collected_data_is_an_object
      errors.add(:collected_data, "precisa ser um objeto JSON") unless collected_data.is_a?(Hash)
    end
end

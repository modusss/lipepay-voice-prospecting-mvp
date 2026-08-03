class CostEntry < ApplicationRecord
  belongs_to :workspace
  belongs_to :voice_operation
  belongs_to :call_attempt, optional: true
  belongs_to :call_event, optional: true

  validates :provider, :kind, :currency, :unit, :occurred_at, presence: true
  validates :currency, format: { with: /\A[A-Z]{3}\z/ }
  validates :amount, :quantity, numericality: { greater_than_or_equal_to: 0 }
  validate :tenant_associations_match
  validate :metadata_is_an_object

  private
    def tenant_associations_match
      if voice_operation.present? && voice_operation.workspace_id != workspace_id
        errors.add(:voice_operation, "precisa pertencer ao workspace")
      end
      if call_attempt.present? && call_attempt.workspace_id != workspace_id
        errors.add(:call_attempt, "precisa pertencer ao workspace")
      end
    end

    def metadata_is_an_object
      errors.add(:metadata, "precisa ser um objeto JSON") unless metadata.is_a?(Hash)
    end
end

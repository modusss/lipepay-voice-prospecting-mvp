class IntegrationDelivery < ApplicationRecord
  include PublicIdentifiable

  public_id_prefix "idl"

  belongs_to :workspace
  belongs_to :integration_installation
  belongs_to :voice_operation, optional: true

  enum :status,
    {
      pending: "pending",
      delivering: "delivering",
      delivered: "delivered",
      failed: "failed",
      dead: "dead"
    },
    default: :pending,
    validate: true

  validates :event_id, :event_type, :destination_url, presence: true
  validates :event_id, uniqueness: { scope: :integration_installation_id }
  validate :tenant_associations_match
  validate :payload_is_an_object

  after_create_commit -> { IntegrationDeliveryJob.perform_later(id) }

  private
    def tenant_associations_match
      if integration_installation.present? && integration_installation.workspace_id != workspace_id
        errors.add(:integration_installation, "precisa pertencer ao workspace")
      end
      if voice_operation.present? && voice_operation.workspace_id != workspace_id
        errors.add(:voice_operation, "precisa pertencer ao workspace")
      end
    end

    def payload_is_an_object
      errors.add(:payload, "precisa ser um objeto JSON") unless payload.is_a?(Hash)
    end
end

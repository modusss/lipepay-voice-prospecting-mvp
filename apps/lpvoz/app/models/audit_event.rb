class AuditEvent < ApplicationRecord
  belongs_to :workspace
  belongs_to :actor, polymorphic: true, optional: true
  belongs_to :target, polymorphic: true, optional: true

  validates :action, presence: true, length: { maximum: 255 }
  validate :data_is_an_object

  private
    def data_is_an_object
      errors.add(:data, "precisa ser um objeto JSON") unless data.is_a?(Hash)
    end
end

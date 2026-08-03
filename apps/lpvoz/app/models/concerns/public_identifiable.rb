module PublicIdentifiable
  extend ActiveSupport::Concern

  included do
    before_validation :assign_public_id, on: :create
    validates :public_id, presence: true, uniqueness: true
  end

  class_methods do
    def public_id_prefix(value = nil)
      value.nil? ? @public_id_prefix : @public_id_prefix = value
    end
  end

  private
    def assign_public_id
      return if public_id.present?

      prefix = self.class.public_id_prefix
      raise "Public ID prefix is not configured for #{self.class.name}" if prefix.blank?

      self.public_id = "#{prefix}_#{SecureRandom.hex(12)}"
    end
end

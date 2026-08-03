class SuppressionEntry < ApplicationRecord
  CHANNELS = %w[voice whatsapp all].freeze

  belongs_to :workspace
  belongs_to :contact, optional: true
  belongs_to :created_by, class_name: "User", optional: true

  normalizes :phone_e164, with: ->(phone) { phone.gsub(/[\s()-]/, "") }

  validates :phone_e164, format: { with: /\A\+[1-9]\d{7,14}\z/ }
  validates :channel, inclusion: { in: CHANNELS }
  validates :source, :starts_at, presence: true
  validate :tenant_associations_match
  validate :ends_after_start

  scope :active_at, lambda { |time = Time.current|
    where("starts_at <= ? AND (ends_at IS NULL OR ends_at > ?)", time, time)
  }
  scope :applicable_to, lambda { |phone_e164:, channel:, purpose:, at: Time.current|
    active_at(at)
      .where(phone_e164:)
      .where(channel: [ channel, "all" ])
      .where("purpose IS NULL OR purpose = ?", purpose)
  }

  private
    def tenant_associations_match
      if contact.present? && contact.workspace_id != workspace_id
        errors.add(:contact, "precisa pertencer ao workspace")
      end
      if created_by.present? && !workspace.users.exists?(id: created_by_id)
        errors.add(:created_by, "precisa pertencer ao workspace")
      end
    end

    def ends_after_start
      return if ends_at.blank? || starts_at.blank? || ends_at > starts_at

      errors.add(:ends_at, "precisa ser posterior ao início")
    end
end

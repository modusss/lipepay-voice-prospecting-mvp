class Contact < ApplicationRecord
  belongs_to :workspace
  belongs_to :created_by, class_name: "User", inverse_of: :created_contacts
  has_many :campaign_contacts, dependent: :restrict_with_error
  has_many :campaigns, through: :campaign_contacts
  has_many :voice_operations, dependent: :restrict_with_error
  has_many :suppression_entries, dependent: :restrict_with_error

  enum :status, { active: "active", suppressed: "suppressed" }, default: :active, validate: true
  enum :consent_status,
    { pending: "pending", granted: "granted", revoked: "revoked" },
    default: :pending,
    prefix: :consent,
    validate: true

  normalizes :phone_e164, with: ->(phone) { phone.gsub(/[\s()-]/, "") }
  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :name, presence: true, length: { maximum: 160 }
  validates :phone_e164,
    presence: true,
    uniqueness: { scope: :workspace_id },
    format: { with: /\A\+[1-9]\d{7,14}\z/, message: "deve estar no formato E.164" }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :source, length: { maximum: 120 }
  validate :creator_belongs_to_workspace

  scope :recent_first, -> { order(updated_at: :desc) }
  scope :search, lambda { |query|
    escaped = sanitize_sql_like(query.to_s.strip)
    where("contacts.name ILIKE :query OR contacts.phone_e164 ILIKE :query OR contacts.email ILIKE :query", query: "%#{escaped}%")
  }

  private
    def creator_belongs_to_workspace
      return if created_by.blank? || workspace.blank?
      return if workspace.users.exists?(id: created_by_id)

      errors.add(:created_by, "precisa pertencer ao workspace")
    end
end

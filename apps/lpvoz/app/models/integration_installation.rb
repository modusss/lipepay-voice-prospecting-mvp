require "uri"

class IntegrationInstallation < ApplicationRecord
  include PublicIdentifiable

  public_id_prefix "lpi"

  DEFAULT_ALLOWED_PURPOSES = %w[
    appointment_confirmation
    appointment_rescheduling
    missed_appointment_recovery
    patient_reengagement
  ].freeze

  belongs_to :workspace
  belongs_to :created_by, class_name: "User", optional: true
  has_many :voice_operations, dependent: :restrict_with_error
  has_many :integration_deliveries, dependent: :restrict_with_error

  enum :status, { active: "active", revoked: "revoked" }, default: :active, validate: true

  normalizes :external_tenant_id, with: ->(value) { value.strip }

  validates :name, :external_tenant_id, :callback_url, :signing_secret_ciphertext, presence: true
  validates :name, :external_tenant_id, length: { maximum: 255 }
  validates :external_tenant_id, uniqueness: { scope: :workspace_id }
  validate :callback_uses_https
  validate :allowed_purposes_are_supported
  validate :creator_belongs_to_workspace

  def signing_secret=(value)
    self.signing_secret_ciphertext = IntegrationSecrets::Cipher.encrypt(value)
  end

  def signing_secret
    IntegrationSecrets::Cipher.decrypt(signing_secret_ciphertext)
  end

  def rotate_signing_secret!
    secret = SecureRandom.urlsafe_base64(48)
    update!(signing_secret: secret, last_secret_rotated_at: Time.current)
    secret
  end

  def allows_purpose?(purpose)
    allowed_purposes.include?(purpose.to_s)
  end

  private
    def callback_uses_https
      uri = URI.parse(callback_url.to_s)
      errors.add(:callback_url, "precisa usar HTTPS") unless uri.is_a?(URI::HTTPS) && uri.host.present?
    rescue URI::InvalidURIError
      errors.add(:callback_url, "não é válida")
    end

    def allowed_purposes_are_supported
      return if allowed_purposes.is_a?(Array) && allowed_purposes.all? { |purpose| purpose.in?(DEFAULT_ALLOWED_PURPOSES) }

      errors.add(:allowed_purposes, "contém uma finalidade não suportada")
    end

    def creator_belongs_to_workspace
      return if created_by.blank? || workspace.blank? || workspace.users.exists?(id: created_by_id)

      errors.add(:created_by, "precisa pertencer ao workspace")
    end
end

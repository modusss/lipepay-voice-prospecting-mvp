module IntegrationInstallations
  class Issuer
    Result = Data.define(:installation, :signing_secret)

    def self.call(...)
      new(...).call
    end

    def initialize(workspace:, created_by:, name:, external_tenant_id:, callback_url:, allowed_purposes: IntegrationInstallation::DEFAULT_ALLOWED_PURPOSES)
      @attributes = {
        workspace:,
        created_by:,
        name:,
        external_tenant_id:,
        callback_url:,
        allowed_purposes:
      }
    end

    def call
      signing_secret = SecureRandom.urlsafe_base64(48)
      installation = IntegrationInstallation.create!(
        attributes.merge(
          signing_secret:,
          last_secret_rotated_at: Time.current
        )
      )
      Result.new(installation:, signing_secret:)
    end

    private
      attr_reader :attributes
  end
end

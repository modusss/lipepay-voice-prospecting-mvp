module VoiceGateway
  TEST_SHARED_SECRET = "gateway-shared-secret-with-32-characters"

  def self.client
    adapter = ENV.fetch("VOICE_GATEWAY_ADAPTER", Rails.env.production? ? "http" : "fake")

    case adapter
    when "fake"
      FakeClient.new
    when "http"
      Client.new(
        base_url: ENV.fetch("VOICE_GATEWAY_URL", "http://127.0.0.1:3100"),
        shared_secret: shared_secret || raise(ConfigurationError, "VOICE_GATEWAY_SHARED_SECRET is required")
      )
    else
      raise ConfigurationError, "Unknown VOICE_GATEWAY_ADAPTER: #{adapter}"
    end
  end

  def self.shared_secret
    ENV["VOICE_GATEWAY_SHARED_SECRET"].presence || (TEST_SHARED_SECRET if Rails.env.test?)
  end

  class ConfigurationError < StandardError; end
  class RequestFailed < StandardError; end

  StartCallResult = Data.define(:external_call_id, :status)
end

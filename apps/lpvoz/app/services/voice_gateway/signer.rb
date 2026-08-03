require "openssl"

module VoiceGateway
  class Signer
    def self.sign(raw_body:, timestamp:, secret:)
      digest = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{raw_body}")
      "sha256=#{digest}"
    end
  end
end

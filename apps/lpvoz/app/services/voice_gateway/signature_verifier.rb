module VoiceGateway
  class SignatureVerifier
    MAX_AGE = 5.minutes

    def self.valid?(raw_body:, timestamp:, signature:, secret:, now: Time.current)
      return false if raw_body.blank? || timestamp.blank? || signature.blank? || secret.blank?

      signed_at = Time.iso8601(timestamp)
      return false if (now - signed_at).abs > MAX_AGE

      expected = Signer.sign(raw_body:, timestamp:, secret:)
      return false unless expected.bytesize == signature.bytesize

      ActiveSupport::SecurityUtils.secure_compare(expected, signature)
    rescue ArgumentError
      false
    end
  end
end

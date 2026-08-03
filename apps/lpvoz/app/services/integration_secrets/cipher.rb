module IntegrationSecrets
  class Cipher
    PURPOSE = "lpvoz-integration-signing-secret"

    def self.encrypt(value)
      encryptor.encrypt_and_sign(value)
    end

    def self.decrypt(ciphertext)
      encryptor.decrypt_and_verify(ciphertext)
    end

    def self.encryptor
      key = Rails.application.key_generator.generate_key(PURPOSE, 32)
      ActiveSupport::MessageEncryptor.new(key, cipher: "aes-256-gcm")
    end
    private_class_method :encryptor
  end
end

require "digest"

module VoiceOperations
  class Creator
    class IdempotencyConflict < StandardError; end
    class IneligibleContact < StandardError; end

    Result = Data.define(:operation, :created) do
      def created?
        created
      end
    end

    def self.call(...)
      new(...).call
    end

    def initialize(workspace:, agent_version:, idempotency_key:, attributes:)
      @workspace = workspace
      @agent_version = agent_version
      @idempotency_key = idempotency_key.to_s
      @attributes = attributes.to_h.deep_symbolize_keys
    end

    def call
      fingerprint = request_fingerprint
      existing = workspace.voice_operations.find_by(idempotency_key:)
      return existing_result(existing, fingerprint) if existing

      ensure_eligible!
      operation = workspace.voice_operations.create!(operation_attributes(fingerprint))
      Result.new(operation:, created: true)
    rescue ActiveRecord::RecordNotUnique
      existing_result(workspace.voice_operations.find_by!(idempotency_key:), fingerprint)
    end

    private
      attr_reader :workspace, :agent_version, :idempotency_key, :attributes

      def existing_result(operation, fingerprint)
        raise IdempotencyConflict, "Idempotency key was already used with another payload" if operation.request_fingerprint != fingerprint

        Result.new(operation:, created: false)
      end

      def ensure_eligible!
        contact = attributes[:contact]
        if contact.present? && (!contact.active? || !contact.consent_granted?)
          raise IneligibleContact, "Contact is not active and authorized for voice"
        end

        blocked = workspace.suppression_entries.applicable_to(
          phone_e164: normalized_phone,
          channel: "voice",
          purpose: attributes.fetch(:purpose)
        ).exists?
        raise IneligibleContact, "Contact is suppressed for this purpose" if blocked
      end

      def operation_attributes(fingerprint)
        attributes.slice(
          :contact,
          :cadence_version,
          :integration_installation,
          :external_reference,
          :purpose,
          :contact_snapshot,
          :context_snapshot,
          :metadata,
          :scheduled_for
        ).merge(
          agent_version:,
          idempotency_key:,
          request_fingerprint: fingerprint,
          phone_e164: normalized_phone,
          requested_at: Time.current,
          status: attributes[:scheduled_for].present? ? "scheduled" : "accepted"
        )
      end

      def request_fingerprint
        payload = attributes.except(:contact, :cadence_version, :integration_installation).merge(
          agent_version_id: agent_version.id,
          cadence_version_id: attributes[:cadence_version]&.id,
          integration_installation_id: attributes[:integration_installation]&.id,
          phone_e164: normalized_phone
        )
        Digest::SHA256.hexdigest(ActiveSupport::JSON.encode(canonicalize(payload)))
      end

      def normalized_phone
        @normalized_phone ||= attributes.fetch(:phone_e164).to_s.gsub(/[\s()-]/, "")
      end

      def canonicalize(value)
        case value
        when Hash
          value.deep_stringify_keys.sort.to_h.transform_values { |item| canonicalize(item) }
        when Array
          value.map { |item| canonicalize(item) }
        when Time, DateTime, ActiveSupport::TimeWithZone
          value.iso8601(6)
        when Date
          value.iso8601
        else
          value
        end
      end
  end
end

module VoiceOperations
  class Dispatcher
    def self.call(...)
      new(...).call
    end

    def initialize(operation:, client: VoiceGateway.client)
      @operation = operation
      @client = client
    end

    def call
      attempt = prepare_attempt
      return attempt if attempt.external_call_id.present? || attempt.terminal?

      result = client.start_call(operation:, attempt:)
      attempt.update!(external_call_id: result.external_call_id)
      ingest_status!(attempt, result.status.presence || "queued", event_suffix: "accepted")
      attempt.reload
    rescue VoiceGateway::RequestFailed => error
      ingest_status!(attempt, "failed", event_suffix: "failed", data: {
        failure_code: "gateway_request_failed",
        failure_reason: error.message
      }) if attempt
      attempt&.reload
    end

    private
      attr_reader :operation, :client

      def prepare_attempt
        operation.with_lock do
          existing = operation.call_attempts.order(:attempt_number).last
          return existing if existing && !existing.terminal?

          attempt = CallAttempt.create_for_operation!(operation, provider: provider)
          attempt.apply_gateway_status!("dispatching", occurred_at: Time.current)
          operation.transition_to!(:dispatching) unless operation.dispatching?
          attempt
        end
      end

      def provider
        operation.agent_version.snapshot.fetch("provider", "fake")
      end

      def ingest_status!(attempt, status, event_suffix:, data: {})
        normalized_status = status.to_s.tr("-", "_")
        normalized_status = "queued" unless normalized_status.in?(CallAttempt::STATUS_RANK)
        CallEvents::Ingestor.call(
          workspace: operation.workspace,
          signature_validated: true,
          payload: {
            event_id: "gateway_#{attempt.gateway_request_id}_#{event_suffix}",
            event_type: "call.#{normalized_status}",
            occurred_at: Time.current.iso8601(6),
            operation_id: operation.public_id,
            attempt_id: attempt.public_id,
            source: "voice_gateway",
            data:
          }
        )
      end
  end
end

require "digest"

module IntegrationDeliveries
  class Publisher
    def self.operation_accepted(operation)
      publish(
        operation:,
        event_type: "voice_operation.accepted",
        source_key: operation.public_id,
        data: { status: operation.status }
      )
    end

    def self.call_event(event)
      return unless event.event_type.in?(CallEvents::Ingestor::EVENT_STATUS.keys)

      publish(
        operation: event.voice_operation,
        event_type: event.event_type,
        source_key: event.event_id,
        attempt: event.call_attempt,
        occurred_at: event.occurred_at,
        data: event.payload.fetch("data", {}).slice("duration_seconds", "failure_code", "failure_reason")
      )
    end

    def self.outcome_ready(outcome)
      publish(
        operation: outcome.voice_operation,
        event_type: "call.outcome_ready",
        source_key: outcome.id,
        attempt: outcome.call_attempt,
        occurred_at: outcome.recorded_at,
        data: outcome.attributes.slice(
          "classification",
          "identity_status",
          "summary",
          "collected_data",
          "confidence",
          "needs_review",
          "next_action"
        )
      )
    end

    def self.follow_up_requested(action)
      operation = action.voice_operation
      publish(
        operation:,
        event_type: "follow_up.requested",
        source_key: action.public_id,
        occurred_at: action.completed_at,
        data: {
          channel: "whatsapp",
          template_key: action.payload["template_key"],
          reason: action.payload["reason"]
        }
      )
    end

    def self.publish(operation:, event_type:, source_key:, data:, attempt: nil, occurred_at: Time.current)
      installation = operation.integration_installation
      return unless installation&.active?

      event_id = "evt_#{Digest::SHA256.hexdigest("#{event_type}:#{source_key}").first(24)}"
      payload = {
        event_id:,
        event_type:,
        occurred_at: occurred_at.iso8601(6),
        contract_version: installation.contract_version,
        voice_operation_id: operation.public_id,
        external_reference: operation.external_reference,
        attempt_number: attempt&.attempt_number,
        data:
      }.deep_stringify_keys

      installation.integration_deliveries.find_or_create_by!(event_id:) do |delivery|
        delivery.workspace = operation.workspace
        delivery.voice_operation = operation
        delivery.event_type = event_type
        delivery.destination_url = installation.callback_url
        delivery.payload = payload
      end
    rescue ActiveRecord::RecordNotUnique
      installation.integration_deliveries.find_by!(event_id:)
    end

    private_class_method :publish
  end
end

module CallEvents
  class Ingestor
    Result = Data.define(:event, :created) do
      def created?
        created
      end
    end

    EVENT_STATUS = {
      "call.created" => "created",
      "call.dispatching" => "dispatching",
      "call.queued" => "queued",
      "call.ringing" => "ringing",
      "call.answered" => "in_progress",
      "call.in_progress" => "in_progress",
      "call.completed" => "completed",
      "call.busy" => "busy",
      "call.no_answer" => "no_answer",
      "call.canceled" => "canceled",
      "call.failed" => "failed"
    }.freeze

    def self.call(...)
      new(...).call
    end

    def initialize(workspace:, payload:, signature_validated:)
      @workspace = workspace
      @payload = payload.deep_symbolize_keys
      @signature_validated = signature_validated
    end

    def call
      existing = workspace.call_events.find_by(event_id: payload.fetch(:event_id))
      return Result.new(event: existing, created: false) if existing

      event = nil
      CallEvent.transaction do
        operation = workspace.voice_operations.find_by!(public_id: payload.fetch(:operation_id))
        attempt = resolve_attempt(operation)
        event = operation.call_events.create!(
          workspace:,
          call_attempt: attempt,
          event_id: payload.fetch(:event_id),
          event_type: payload.fetch(:event_type),
          source: payload.fetch(:source),
          occurred_at: Time.iso8601(payload.fetch(:occurred_at).to_s),
          received_at: Time.current,
          payload: sanitized_payload,
          signature_validated:
        )
        process_event!(event, operation, attempt)
      end
      CostEntries::Recorder.from_call_event(event)
      IntegrationDeliveries::Publisher.call_event(event)
      CadenceRuntime::Advancer.after_call_event(event)
      Result.new(event:, created: true)
    rescue ActiveRecord::RecordNotUnique
      Result.new(event: workspace.call_events.find_by!(event_id: payload.fetch(:event_id)), created: false)
    end

    private
      attr_reader :workspace, :payload, :signature_validated

      def resolve_attempt(operation)
        attempt_id = payload[:attempt_id]
        return if attempt_id.blank?

        operation.call_attempts.find_by!(public_id: attempt_id)
      end

      def process_event!(event, operation, attempt)
        if event.event_type == "call.outcome_submitted" && attempt
          VoiceOperations::OutcomeRecorder.call(operation:, attempt:, attributes: payload.fetch(:data, {}))
          event.update!(processing_status: :processed, processed_at: Time.current)
          return
        end

        status = EVENT_STATUS[event.event_type]
        unless status && attempt
          event.update!(processing_status: :ignored, processed_at: Time.current)
          return
        end

        data = payload.fetch(:data, {})
        attempt.apply_gateway_status!(
          status,
          occurred_at: event.occurred_at,
          duration_seconds: data[:duration_seconds],
          failure_code: data[:failure_code],
          failure_reason: data[:failure_reason]
        )
        advance_operation!(operation, status)
        event.update!(processing_status: :processed, processed_at: Time.current)
      rescue StandardError => error
        event.update_columns(processing_status: "failed", processing_error: error.message, processed_at: Time.current, updated_at: Time.current)
        raise
      end

      def advance_operation!(operation, call_status)
        return if operation.terminal?

        if call_status.in?(CallAttempt::TERMINAL_STATUSES)
          operation.transition_to!(:awaiting_outcome) unless operation.awaiting_outcome?
        elsif call_status.in?(%w[queued ringing in_progress]) && !operation.in_progress? && !operation.awaiting_outcome?
          operation.transition_to!(:in_progress)
        end
      end

      def sanitized_payload
        payload.slice(:event_id, :event_type, :occurred_at, :operation_id, :attempt_id, :source, :data).deep_stringify_keys
      end
  end
end

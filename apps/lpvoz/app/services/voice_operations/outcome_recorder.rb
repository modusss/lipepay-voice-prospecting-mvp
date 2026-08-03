require "digest"

module VoiceOperations
  class OutcomeRecorder
    class OutcomeConflict < StandardError; end

    Result = Data.define(:outcome, :created) do
      def created?
        created
      end
    end

    def self.call(...)
      new(...).call
    end

    def initialize(operation:, attempt:, attributes:)
      @operation = operation
      @attempt = attempt
      @attributes = attributes.to_h.deep_symbolize_keys
    end

    def call
      existing = operation.call_outcome
      return existing_result(existing) if existing

      outcome = nil
      CallOutcome.transaction do
        outcome = operation.create_call_outcome!(
          attributes.slice(:classification, :identity_status, :summary, :collected_data, :confidence, :needs_review, :next_action).merge(
            workspace: operation.workspace,
            call_attempt: attempt,
            recorded_at: Time.current
          )
        )
        operation.transition_to!(:completed) unless operation.completed?
      end
      IntegrationDeliveries::Publisher.outcome_ready(outcome)
      CadenceRuntime::Advancer.after_outcome(outcome)
      Result.new(outcome:, created: true)
    rescue ActiveRecord::RecordNotUnique
      existing_result(operation.reload.call_outcome)
    end

    private
      attr_reader :operation, :attempt, :attributes

      def existing_result(outcome)
        raise OutcomeConflict, "A different outcome is already recorded" unless equivalent?(outcome)

        Result.new(outcome:, created: false)
      end

      def equivalent?(outcome)
        expected = attributes.slice(:classification, :identity_status, :summary, :collected_data, :confidence, :needs_review, :next_action).deep_stringify_keys
        actual = outcome.attributes.slice(*expected.keys)
        expected.all? { |key, value| actual[key].to_s == value.to_s || actual[key] == value }
      end
  end
end

module CadenceRuntime
  class Advancer
    RETRYABLE_CALL_STATUSES = %w[no_answer busy failed].freeze
    MAX_CALL_ATTEMPTS = 2

    def self.after_call_event(event)
      return unless event.call_attempt&.terminal?

      new(event.voice_operation).after_call_event(event)
    end

    def self.after_outcome(outcome)
      new(outcome.voice_operation).after_outcome(outcome)
    end

    def self.resume(action)
      new(action.voice_operation).resume(action)
    end

    def initialize(operation)
      @operation = operation
    end

    def after_call_event(event)
      return unless enabled?

      call_step = current_call_step
      complete_action(call_step, :call, payload: { call_attempt_id: event.call_attempt.public_id }) if call_step

      if event.payload.dig("data", "failure_code") == "gateway_request_failed"
        request_human_handoff(after_position: call_step&.fetch("position", 0))
        finish_flow
        return
      end

      if RETRYABLE_CALL_STATUSES.include?(event.call_attempt.status)
        event.call_attempt.attempt_number < MAX_CALL_ATTEMPTS ? schedule_retry_after(call_step) : request_fallback_after(call_step)
      elsif event.call_attempt.canceled?
        Canceler.call(operation:, reason: "Ligação cancelada pelo gateway.")
      end
    end

    def after_outcome(outcome)
      return unless enabled?

      call_step = current_call_step
      complete_action(call_step, :call, payload: { call_attempt_id: outcome.call_attempt&.public_id }) if call_step
      create_opt_out_suppression(outcome) if outcome.classification == "opt_out"

      case outcome.next_action
      when "human_handoff"
        request_human_handoff(after_position: call_step&.fetch("position", 0))
      when "request_whatsapp"
        request_whatsapp(after_position: call_step&.fetch("position", 0), reason: outcome.classification)
      end
      finish_flow
    end

    def resume(action)
      return unless action.scheduled? || action.pending?

      if suppressed?
        action.update!(status: :cancelled, last_error: "Contato suprimido antes da retomada.")
        Canceler.call(operation:, reason: "Contato suprimido antes da retomada.")
        return
      end

      if operation.terminal?
        action.update!(status: :cancelled, last_error: "Operação encerrada antes da retomada.")
        return
      end

      action.update!(status: :completed, completed_at: Time.current)
      operation.update!(current_step_position: action.step_position)
      next_call = steps.find { |step| step["position"] > action.step_position && step["step_type"] == "phone_call" }
      next_call ? schedule_call(next_call) : request_fallback_after(step_at(action.step_position))
    end

    private
      attr_reader :operation

      def enabled?
        operation.cadence_version.present?
      end

      def steps
        @steps ||= operation.cadence_version.snapshot.fetch("steps", []).sort_by { |step| step.fetch("position") }
      end

      def current_call_step
        current = step_at(operation.current_step_position)
        return current if current&.fetch("step_type") == "phone_call"

        steps.select { |step| step["step_type"] == "phone_call" && step["position"] <= [ operation.current_step_position, 1 ].max }.last ||
          steps.find { |step| step["step_type"] == "phone_call" }
      end

      def step_at(position)
        steps.find { |step| step["position"] == position }
      end

      def schedule_retry_after(call_step)
        return request_fallback_after(call_step) unless call_step

        next_call = steps.find { |step| step["position"] > call_step["position"] && step["step_type"] == "phone_call" }
        return request_fallback_after(call_step) unless next_call

        wait_step = steps.find do |step|
          step["position"].between?(call_step["position"] + 1, next_call["position"] - 1) && step["step_type"] == "wait"
        end
        wait_step ? schedule_wait(wait_step) : schedule_call(next_call)
      end

      def schedule_wait(step)
        return operation.cadence_actions.find_by(step_position: step.fetch("position")) if operation.cadence_actions.exists?(step_position: step.fetch("position"))

        desired_time = Time.current + wait_duration(step.fetch("configuration", {}))
        scheduled_for = ContactWindow.next_allowed_at(desired_time, configuration: contact_window)
        action = operation.cadence_actions.create!(
          workspace: operation.workspace,
          action_type: :wait,
          status: :scheduled,
          step_position: step.fetch("position"),
          scheduled_for:,
          payload: { wait_until: scheduled_for.iso8601(6) }
        )
        operation.update!(current_step_position: step.fetch("position"))
        ResumeCadenceJob.set(wait_until: scheduled_for).perform_later(action.id)
        action
      end

      def schedule_call(step)
        return operation.cadence_actions.find_by(step_position: step.fetch("position")) if operation.cadence_actions.exists?(step_position: step.fetch("position"))

        action = operation.cadence_actions.create!(
          workspace: operation.workspace,
          action_type: :call,
          status: :scheduled,
          step_position: step.fetch("position")
        )
        operation.update!(current_step_position: step.fetch("position"))
        StartVoiceOperationJob.perform_later(operation.id)
        action
      end

      def request_fallback_after(step)
        position = step&.fetch("position", 0).to_i
        request_whatsapp(after_position: position, reason: "not_answered")
        finish_flow
      end

      def request_whatsapp(after_position:, reason:)
        step = steps.find { |item| item["position"] > after_position && item["step_type"] == "whatsapp_message" }
        return unless step

        action = complete_action(
          step,
          :request_whatsapp,
          payload: { template_key: step.fetch("configuration", {})["message_template"], reason: }
        )
        IntegrationDeliveries::Publisher.follow_up_requested(action)
      end

      def request_human_handoff(after_position:)
        step = steps.find { |item| item["position"] > after_position && item["step_type"] == "manual_task" }
        return unless step

        action = operation.cadence_actions.find_or_initialize_by(step_position: step.fetch("position"))
        return action if action.completed?

        creator = operation.integration_installation&.created_by || operation.cadence_version.published_by
        task = operation.workspace.operation_tasks.create!(
          created_by: creator,
          title: "Reagendar atendimento solicitado por voz",
          description: step.fetch("configuration", {})["task_instructions"],
          task_type: :manual,
          priority: :high,
          metadata: { voice_operation_id: operation.public_id, external_reference: operation.external_reference }
        )
        action.update!(
          workspace: operation.workspace,
          action_type: :human_handoff,
          status: :completed,
          completed_at: Time.current,
          payload: { operation_task_id: task.id }
        )
        operation.update!(current_step_position: step.fetch("position"))
        action
      end

      def finish_flow
        step = steps.find { |item| item["step_type"] == "end_flow" }
        complete_action(step, :end_flow) if step
        operation.transition_to!(:completed) unless operation.terminal?
      end

      def complete_action(step, action_type, payload: {})
        action = operation.cadence_actions.find_or_initialize_by(step_position: step.fetch("position"))
        action.update!(
          workspace: operation.workspace,
          action_type:,
          status: :completed,
          completed_at: action.completed_at || Time.current,
          payload: action.payload.merge(payload.compact)
        )
        operation.update!(current_step_position: [ operation.current_step_position, step.fetch("position") ].max)
        action
      end

      def wait_duration(configuration)
        amount = configuration.fetch("wait_amount", 1).to_i
        case configuration.fetch("wait_unit", "minutos")
        when "dias" then amount.days
        when "horas" then amount.hours
        else amount.minutes
        end
      end

      def contact_window
        operation.cadence_version.snapshot.fetch("contact_window", {})
      end

      def suppressed?
        operation.workspace.suppression_entries.applicable_to(
          phone_e164: operation.phone_e164,
          channel: "voice",
          purpose: operation.purpose
        ).exists?
      end

      def create_opt_out_suppression(outcome)
        return if suppressed?

        operation.workspace.suppression_entries.create!(
          contact: operation.contact,
          created_by: operation.integration_installation&.created_by,
          phone_e164: operation.phone_e164,
          channel: "all",
          purpose: operation.purpose,
          source: "voice_outcome",
          reason: outcome.summary.presence || "Opt-out registrado durante a ligação.",
          starts_at: outcome.recorded_at
        )
      end
  end
end

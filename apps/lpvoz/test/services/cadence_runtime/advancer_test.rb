require "test_helper"

class CadenceRuntime::AdvancerTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @workspace = workspaces(:lipepay)
    issued = IntegrationInstallations::Issuer.call(
      workspace: @workspace,
      created_by: users(:one),
      name: "LPÓticas Cadência",
      external_tenant_id: "cadence_runtime_tenant",
      callback_url: "https://clinic.example.test/api/lpvoz/events"
    )
    @installation = issued.installation
    @cadence_version = CadenceVersion.create!(
      cadence: cadences(:qualification),
      workspace: @workspace,
      published_by: users(:one),
      version_number: 91,
      published_at: Time.current,
      snapshot: cadence_snapshot
    )
    @operation = create_operation("cadence-runtime-operation")
    @first_attempt = CallAttempt.create_for_operation!(@operation, provider: "fake")
    clear_enqueued_jobs
  end

  test "schedules one retry and requests the existing WhatsApp fallback after the second no answer" do
    travel_to Time.zone.local(2026, 8, 3, 10, 0, 0) do
      ingest_no_answer(@first_attempt, "evt-first-no-answer")

      wait_action = @operation.cadence_actions.wait_action.sole
      assert wait_action.scheduled?
      assert_equal 15.minutes.from_now, wait_action.scheduled_for
      assert_enqueued_with(job: ResumeCadenceJob, args: [ wait_action.id ])

      ResumeCadenceJob.perform_now(wait_action.id)
      assert wait_action.reload.completed?
      assert_equal 3, @operation.reload.current_step_position
      assert_enqueued_with(job: StartVoiceOperationJob, args: [ @operation.id ])

      StartVoiceOperationJob.perform_now(@operation.id)
      second_attempt = @operation.call_attempts.order(:attempt_number).last
      assert_equal 2, second_attempt.attempt_number

      ingest_no_answer(second_attempt, "evt-second-no-answer")

      follow_up = @operation.integration_deliveries.find_by!(event_type: "follow_up.requested")
      assert_equal "whatsapp", follow_up.payload.dig("data", "channel")
      assert_equal "clinic_appointment_reminder_v1", follow_up.payload.dig("data", "template_key")
      assert_equal 2, @operation.call_attempts.count
      assert @operation.reload.completed?
    end
  end

  test "creates one human task when the outcome requests handoff" do
    @operation.transition_to!(:dispatching)
    @operation.transition_to!(:awaiting_outcome)

    assert_difference "OperationTask.count", 1 do
      VoiceOperations::OutcomeRecorder.call(
        operation: @operation,
        attempt: @first_attempt,
        attributes: {
          classification: "reschedule_requested",
          identity_status: "confirmed",
          summary: "Paciente solicitou reagendamento.",
          collected_data: { preferred_period: "morning" },
          next_action: "human_handoff"
        }
      )
    end

    task = OperationTask.order(:created_at).last
    assert_equal @operation.public_id, task.metadata.fetch("voice_operation_id")
    assert_equal "Reagendar atendimento solicitado por voz", task.title
    assert_equal 1, @operation.cadence_actions.human_handoff.count
  end

  test "a pending retry becomes inert after suppression" do
    ingest_no_answer(@first_attempt, "evt-suppressed-no-answer")
    wait_action = @operation.cadence_actions.wait_action.sole
    @workspace.suppression_entries.create!(
      phone_e164: @operation.phone_e164,
      channel: "voice",
      purpose: @operation.purpose,
      source: "clinic_opt_out",
      reason: "Paciente solicitou não receber ligações.",
      starts_at: Time.current
    )

    assert_no_enqueued_jobs only: StartVoiceOperationJob do
      ResumeCadenceJob.perform_now(wait_action.id)
    end

    assert wait_action.reload.cancelled?
    assert @operation.reload.canceled?
  end

  test "does not redial automatically after an uncertain gateway failure" do
    assert_no_enqueued_jobs only: ResumeCadenceJob do
      CallEvents::Ingestor.call(
        workspace: @workspace,
        signature_validated: true,
        payload: {
          event_id: "evt-uncertain-gateway-failure",
          event_type: "call.failed",
          occurred_at: Time.current.iso8601(6),
          operation_id: @operation.public_id,
          attempt_id: @first_attempt.public_id,
          source: "voice_gateway",
          data: { failure_code: "gateway_request_failed" }
        }
      )
    end

    assert_equal 1, @operation.call_attempts.count
    assert_equal 1, @operation.cadence_actions.human_handoff.count
    assert @operation.reload.completed?
  end

  private
    def create_operation(idempotency_key)
      VoiceOperations::Creator.call(
        workspace: @workspace,
        agent_version: agent_versions(:sales_v1),
        idempotency_key:,
        attributes: {
          integration_installation: @installation,
          cadence_version: @cadence_version,
          external_reference: "appointment_cadence_runtime",
          purpose: "appointment_confirmation",
          phone_e164: "+5571900000996",
          contact_snapshot: { display_name: "Ana" }
        }
      ).operation
    end

    def ingest_no_answer(attempt, event_id)
      CallEvents::Ingestor.call(
        workspace: @workspace,
        signature_validated: true,
        payload: {
          event_id:,
          event_type: "call.no_answer",
          occurred_at: Time.current.iso8601(6),
          operation_id: @operation.public_id,
          attempt_id: attempt.public_id,
          source: "fake_gateway",
          data: {}
        }
      )
    end

    def cadence_snapshot
      {
        "agent_id" => agents(:sales).id,
        "agent_version_number" => agent_versions(:sales_v1).version_number,
        "contact_window" => { "start_hour" => 8, "end_hour" => 18, "weekdays" => [ 1, 2, 3, 4, 5 ] },
        "steps" => [
          { "position" => 1, "step_type" => "phone_call", "name" => "Primeira ligação", "configuration" => {} },
          { "position" => 2, "step_type" => "wait", "name" => "Aguardar", "configuration" => { "wait_amount" => "15", "wait_unit" => "minutos" } },
          { "position" => 3, "step_type" => "phone_call", "name" => "Última ligação", "configuration" => {} },
          { "position" => 4, "step_type" => "whatsapp_message", "name" => "Solicitar WhatsApp", "configuration" => { "message_template" => "clinic_appointment_reminder_v1" } },
          { "position" => 5, "step_type" => "manual_task", "name" => "Handoff", "configuration" => { "task_instructions" => "Reagendar com o paciente." } },
          { "position" => 6, "step_type" => "end_flow", "name" => "Encerrar", "configuration" => {} }
        ]
      }
    end
end

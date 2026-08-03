require "test_helper"

class VoiceOperations::OutcomeRecorderTest < ActiveSupport::TestCase
  setup do
    @operation = VoiceOperations::Creator.call(
      workspace: workspaces(:lipepay),
      agent_version: agent_versions(:sales_v1),
      idempotency_key: "outcome-recorder-test",
      attributes: {
        external_reference: "appointment_outcome_recorder",
        purpose: "appointment_confirmation",
        phone_e164: contacts(:authorized).phone_e164,
        contact: contacts(:authorized)
      }
    ).operation
    @attempt = CallAttempt.create_for_operation!(@operation, provider: "fake")
    @operation.transition_to!(:dispatching)
    @operation.transition_to!(:awaiting_outcome)
  end

  test "records a business outcome separately from technical status" do
    result = record_outcome

    assert result.created?
    assert_equal "confirmed", result.outcome.classification
    assert_equal "confirmed", result.outcome.identity_status
    assert @operation.reload.completed?
  end

  test "is idempotent for an identical outcome" do
    first = record_outcome
    second = record_outcome

    assert_not second.created?
    assert_equal first.outcome, second.outcome
  end

  test "rejects a conflicting second outcome" do
    record_outcome

    assert_raises VoiceOperations::OutcomeRecorder::OutcomeConflict do
      record_outcome(classification: "reschedule_requested")
    end
  end

  private
    def record_outcome(classification: "confirmed")
      VoiceOperations::OutcomeRecorder.call(
        operation: @operation,
        attempt: @attempt,
        attributes: {
          classification:,
          identity_status: "confirmed",
          summary: "Comparecimento confirmado.",
          collected_data: { appointment_confirmed: true },
          confidence: 0.98,
          needs_review: false,
          next_action: "end"
        }
      )
    end
end

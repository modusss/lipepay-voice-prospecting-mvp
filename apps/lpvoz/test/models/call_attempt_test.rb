require "test_helper"

class CallAttemptTest < ActiveSupport::TestCase
  setup do
    @operation = VoiceOperations::Creator.call(
      workspace: workspaces(:lipepay),
      agent_version: agent_versions(:sales_v1),
      idempotency_key: "attempt-model-test",
      attributes: {
        external_reference: "appointment_attempt_model",
        purpose: "appointment_confirmation",
        phone_e164: contacts(:authorized).phone_e164,
        contact: contacts(:authorized)
      }
    ).operation
  end

  test "numbers attempts atomically inside the operation" do
    first = CallAttempt.create_for_operation!(@operation, provider: "fake")
    second = CallAttempt.create_for_operation!(@operation, provider: "fake")

    assert_equal 1, first.attempt_number
    assert_equal 2, second.attempt_number
    assert_equal "2026-08-01", first.contract_version
    assert_match(/\Acat_[a-f0-9]{24}\z/, first.public_id)
  end

  test "does not regress when a delayed event arrives" do
    attempt = CallAttempt.create_for_operation!(@operation, provider: "fake")
    completed_at = Time.current

    assert attempt.apply_gateway_status!("completed", occurred_at: completed_at, duration_seconds: 42)
    assert_not attempt.apply_gateway_status!("ringing", occurred_at: completed_at - 10.seconds)

    attempt.reload
    assert attempt.completed?
    assert_equal 42, attempt.duration_seconds
    assert_equal completed_at.to_i, attempt.ended_at.to_i
  end

  test "records answer time without replacing a terminal status" do
    attempt = CallAttempt.create_for_operation!(@operation, provider: "fake")
    ended_at = Time.current
    answered_at = ended_at - 30.seconds

    attempt.apply_gateway_status!("completed", occurred_at: ended_at)
    attempt.apply_gateway_status!("in_progress", occurred_at: answered_at)

    assert attempt.reload.completed?
    assert_equal answered_at.to_i, attempt.answered_at.to_i
  end
end

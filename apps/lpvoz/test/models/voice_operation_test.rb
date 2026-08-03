require "test_helper"

class VoiceOperationTest < ActiveSupport::TestCase
  test "assigns a public identifier and keeps tenant associations aligned" do
    operation = build_operation

    assert operation.valid?
    assert_match(/\Avop_[a-f0-9]{24}\z/, operation.public_id)

    operation.agent_version = agent_versions(:sales_v1).dup.tap do |version|
      version.workspace = workspaces(:other)
    end

    assert_not operation.valid?
    assert operation.errors[:agent_version].any?
  end

  test "rejects invalid state transitions" do
    operation = create_operation
    operation.transition_to!(:dispatching)
    operation.transition_to!(:in_progress)
    operation.transition_to!(:awaiting_outcome)
    operation.transition_to!(:completed)

    assert_raises VoiceOperation::InvalidTransition do
      operation.transition_to!(:in_progress)
    end
  end

  test "accepts a cancellation before completion" do
    operation = create_operation

    operation.cancel!

    assert operation.reload.canceled?
    assert_not_nil operation.canceled_at
    assert_not_nil operation.completed_at
  end

  private
    def build_operation
      VoiceOperation.new(
        workspace: workspaces(:lipepay),
        contact: contacts(:authorized),
        agent_version: agent_versions(:sales_v1),
        external_reference: "appointment_123",
        idempotency_key: "appointment-123-confirmation-v1",
        request_fingerprint: "a" * 64,
        purpose: "appointment_confirmation",
        phone_e164: contacts(:authorized).phone_e164,
        contact_snapshot: { "display_name" => "Ana" },
        context_snapshot: { "appointment_date" => "2026-08-04" },
        requested_at: Time.current
      )
    end

    def create_operation
      build_operation.tap(&:save!)
    end
end

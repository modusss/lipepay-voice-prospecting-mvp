require "test_helper"

class VoiceOperations::CreatorTest < ActiveSupport::TestCase
  setup do
    @workspace = workspaces(:lipepay)
    @agent_version = agent_versions(:sales_v1)
    @contact = contacts(:authorized)
    @attributes = {
      external_reference: "appointment_456",
      purpose: "appointment_confirmation",
      phone_e164: @contact.phone_e164,
      contact: @contact,
      contact_snapshot: { display_name: "Ana" },
      context_snapshot: { appointment_date: "2026-08-04", appointment_time: "14:30" },
      metadata: { source: "clinic_management" }
    }
  end

  test "returns the same operation for the same idempotent request" do
    first = create_operation
    second = create_operation

    assert first.created?
    assert_not second.created?
    assert_equal first.operation, second.operation
    assert_equal 1, VoiceOperation.where(workspace: @workspace, idempotency_key: "clinic-request-456").count
  end

  test "rejects reuse of an idempotency key with another payload" do
    create_operation

    assert_raises VoiceOperations::Creator::IdempotencyConflict do
      create_operation(@attributes.merge(external_reference: "appointment_789"))
    end
  end

  test "rejects an active suppression for the same channel and purpose" do
    SuppressionEntry.create!(
      workspace: @workspace,
      contact: @contact,
      phone_e164: @contact.phone_e164,
      channel: "voice",
      purpose: "appointment_confirmation",
      source: "operator",
      reason: "Pedido da pessoa",
      starts_at: 1.minute.ago
    )

    assert_raises VoiceOperations::Creator::IneligibleContact do
      create_operation
    end
  end

  test "allows an operation after a suppression expires" do
    SuppressionEntry.create!(
      workspace: @workspace,
      contact: @contact,
      phone_e164: @contact.phone_e164,
      channel: "voice",
      purpose: "appointment_confirmation",
      source: "operator",
      starts_at: 2.days.ago,
      ends_at: 1.day.ago
    )

    assert create_operation.created?
  end

  private
    def create_operation(attributes = @attributes)
      VoiceOperations::Creator.call(
        workspace: @workspace,
        agent_version: @agent_version,
        idempotency_key: "clinic-request-456",
        attributes:
      )
    end
end

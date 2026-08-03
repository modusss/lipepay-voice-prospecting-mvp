require "test_helper"

class IntegrationDeliveries::PublisherTest < ActiveSupport::TestCase
  setup do
    issued = IntegrationInstallations::Issuer.call(
      workspace: workspaces(:lipepay),
      created_by: users(:one),
      name: "LPÓticas Clínica",
      external_tenant_id: "publisher_tenant",
      callback_url: "https://clinic.example.test/api/lpvoz/events"
    )
    @installation = issued.installation
    @operation = VoiceOperations::Creator.call(
      workspace: workspaces(:lipepay),
      agent_version: agent_versions(:sales_v1),
      idempotency_key: "publisher-operation",
      attributes: {
        integration_installation: @installation,
        external_reference: "appointment_publisher",
        purpose: "appointment_confirmation",
        phone_e164: "+5571900000997",
        contact_snapshot: { display_name: "Ana" }
      }
    ).operation
  end

  test "publishes a normalized outcome once without exposing the phone" do
    attempt = CallAttempt.create_for_operation!(@operation, provider: "fake")
    @operation.transition_to!(:dispatching)
    @operation.transition_to!(:awaiting_outcome)

    VoiceOperations::OutcomeRecorder.call(
      operation: @operation,
      attempt:,
      attributes: {
        classification: "confirmed",
        identity_status: "confirmed",
        summary: "Comparecimento confirmado.",
        collected_data: { appointment_confirmed: true },
        next_action: "end"
      }
    )

    delivery = @operation.integration_deliveries.find_by!(event_type: "call.outcome_ready")
    assert_equal "appointment_publisher", delivery.payload.fetch("external_reference")
    assert_equal "confirmed", delivery.payload.dig("data", "classification")
    assert_not_includes delivery.payload.to_json, @operation.phone_e164

    assert_no_difference "IntegrationDelivery.count" do
      IntegrationDeliveries::Publisher.outcome_ready(@operation.reload.call_outcome)
    end
  end
end

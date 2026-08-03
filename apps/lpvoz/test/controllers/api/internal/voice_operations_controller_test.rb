require "test_helper"

class Api::Internal::VoiceOperationsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    issued = IntegrationInstallations::Issuer.call(
      workspace: workspaces(:lipepay),
      created_by: users(:one),
      name: "LPÓticas Clínica",
      external_tenant_id: "clinic_api_tenant",
      callback_url: "https://clinic.example.test/api/lpvoz/events"
    )
    @installation = issued.installation
    @secret = issued.signing_secret
    cadence = cadences(:qualification)
    @cadence_version = cadence.publish!(user: users(:one))
    @payload = {
      external_reference: "appointment_opaque_789",
      purpose: "appointment_confirmation",
      agent_key: agents(:sales).slug,
      cadence_key: cadence.slug,
      scheduled_for: nil,
      contact: {
        phone: "+5571900000998",
        display_name: "Ana"
      },
      context: {
        appointment_date: "2026-08-04",
        appointment_time: "14:30",
        service_location_name: "Unidade Centro"
      }
    }
  end

  test "creates one signed clinical operation and publishes acceptance" do
    assert_enqueued_with(job: StartVoiceOperationJob) do
      assert_difference [ "VoiceOperation.count", "IntegrationDelivery.count" ], 1 do
        post_signed_operation
      end
    end

    assert_response :accepted
    operation = VoiceOperation.order(:created_at).last
    assert_equal @installation, operation.integration_installation
    assert_equal @cadence_version, operation.cadence_version
    assert_equal "appointment_opaque_789", operation.external_reference
    assert_equal({ "display_name" => "Ana" }, operation.contact_snapshot)
    assert_equal "voice_operation.accepted", operation.integration_deliveries.last.event_type
    assert_equal operation.public_id, response.parsed_body.fetch("id")
  end

  test "returns the same operation without another dispatch" do
    post_signed_operation

    assert_no_enqueued_jobs only: StartVoiceOperationJob do
      assert_no_difference "VoiceOperation.count" do
        post_signed_operation
      end
    end

    assert_response :ok
  end

  test "rejects an idempotency conflict" do
    post_signed_operation
    @payload[:external_reference] = "appointment_changed"

    post_signed_operation

    assert_response :conflict
    assert_equal 1, VoiceOperation.where(idempotency_key: idempotency_key).count
  end

  test "rejects a stale signature" do
    post_signed_operation(timestamp: 10.minutes.ago.iso8601)

    assert_response :unauthorized
    assert_equal 0, VoiceOperation.where(external_reference: "appointment_opaque_789").count
  end

  test "cancels an operation and its pending cadence actions through the signed contract" do
    post_signed_operation
    operation = VoiceOperation.find_by!(external_reference: "appointment_opaque_789")
    action = operation.cadence_actions.create!(
      workspace: operation.workspace,
      action_type: :wait,
      status: :scheduled,
      step_position: 2,
      scheduled_for: 30.minutes.from_now
    )

    raw_body = ActiveSupport::JSON.encode(reason: "appointment_rescheduled")
    timestamp = Time.current.iso8601
    post cancel_api_internal_voice_operation_url(operation.public_id),
      params: raw_body,
      headers: signed_headers(raw_body:, timestamp:)

    assert_response :ok
    assert operation.reload.canceled?
    assert action.reload.cancelled?
  end

  private
    def post_signed_operation(timestamp: Time.current.iso8601)
      raw_body = ActiveSupport::JSON.encode(@payload)
      post api_internal_voice_operations_url,
        params: raw_body,
        headers: signed_headers(raw_body:, timestamp:).merge("Idempotency-Key" => idempotency_key)
    end

    def signed_headers(raw_body:, timestamp:)
      {
        "Content-Type" => "application/json",
        "X-LPvoz-Installation" => @installation.public_id,
        "X-LPvoz-Timestamp" => timestamp,
        "X-LPvoz-Signature" => VoiceGateway::Signer.sign(raw_body:, timestamp:, secret: @secret)
      }
    end

    def idempotency_key
      "clinic-operation-idempotency-789"
    end
end

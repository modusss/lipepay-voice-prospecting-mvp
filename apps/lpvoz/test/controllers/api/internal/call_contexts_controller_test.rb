require "test_helper"

class Api::Internal::CallContextsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @operation = VoiceOperations::Creator.call(
      workspace: workspaces(:lipepay),
      agent_version: agent_versions(:sales_v1),
      idempotency_key: "recoverable-call-context",
      attributes: {
        external_reference: "appointment_recoverable_context",
        purpose: "appointment_confirmation",
        phone_e164: "+5571900000995",
        contact_snapshot: { display_name: "Ana" }
      }
    ).operation
    @attempt = CallAttempt.create_for_operation!(@operation, provider: "openai")
  end

  test "recovers minimized immutable context through a gateway-signed request" do
    payload = { operation_id: @operation.public_id, attempt_id: @attempt.public_id }
    raw_body = ActiveSupport::JSON.encode(payload)
    timestamp = Time.current.iso8601

    post api_internal_call_contexts_url,
      params: raw_body,
      headers: {
        "Content-Type" => "application/json",
        "X-LPvoz-Timestamp" => timestamp,
        "X-LPvoz-Signature" => VoiceGateway::Signer.sign(
          raw_body:,
          timestamp:,
          secret: VoiceGateway.shared_secret
        )
      }

    assert_response :success
    assert_equal @operation.public_id, response.parsed_body.fetch("operationId")
    assert_equal @attempt.public_id, response.parsed_body.fetch("attemptId")
    assert_equal "Ana", response.parsed_body.fetch("firstName")
    assert_equal @operation.phone_e164, response.parsed_body.fetch("to")
    assert_not response.parsed_body.key?("context")
  end
end

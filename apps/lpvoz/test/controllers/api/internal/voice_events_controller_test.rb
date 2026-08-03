require "test_helper"

class Api::Internal::VoiceEventsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @operation = VoiceOperations::Creator.call(
      workspace: workspaces(:lipepay),
      agent_version: agent_versions(:sales_v1),
      idempotency_key: "voice-events-controller",
      attributes: {
        external_reference: "appointment_voice_event_api",
        purpose: "appointment_confirmation",
        phone_e164: contacts(:authorized).phone_e164,
        contact: contacts(:authorized)
      }
    ).operation
    @attempt = CallAttempt.create_for_operation!(@operation, provider: "fake")
    @secret = "gateway-shared-secret-with-32-characters"
  end

  test "accepts a signed gateway event" do
    payload = event_payload
    headers = signed_headers(payload)

    post api_internal_voice_events_url, params: payload, headers:, as: :json

    assert_response :accepted
    assert_equal "evt-api-ringing", response.parsed_body.fetch("event_id")
    assert @attempt.reload.ringing?
  end

  test "returns the existing event for a repeated callback" do
    payload = event_payload
    headers = signed_headers(payload)

    post api_internal_voice_events_url, params: payload, headers:, as: :json
    post api_internal_voice_events_url, params: payload, headers:, as: :json

    assert_response :ok
    assert_equal 1, CallEvent.where(event_id: "evt-api-ringing").count
  end

  test "rejects an invalid or stale signature" do
    payload = event_payload

    post api_internal_voice_events_url,
      params: payload,
      headers: {
        "X-LPvoz-Timestamp" => 10.minutes.ago.iso8601,
        "X-LPvoz-Signature" => "sha256=invalid"
      },
      as: :json

    assert_response :unauthorized
    assert_equal 0, CallEvent.where(event_id: "evt-api-ringing").count
  end

  private
    def event_payload
      {
        event_id: "evt-api-ringing",
        event_type: "call.ringing",
        occurred_at: Time.current.iso8601(6),
        operation_id: @operation.public_id,
        attempt_id: @attempt.public_id,
        source: "voice_gateway",
        data: {}
      }
    end

    def signed_headers(payload)
      timestamp = Time.current.iso8601
      raw_body = ActiveSupport::JSON.encode(payload)
      {
        "X-LPvoz-Timestamp" => timestamp,
        "X-LPvoz-Signature" => VoiceGateway::Signer.sign(raw_body:, timestamp:, secret: @secret)
      }
    end
end

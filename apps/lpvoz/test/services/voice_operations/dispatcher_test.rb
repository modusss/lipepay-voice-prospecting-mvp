require "test_helper"

class VoiceOperations::DispatcherTest < ActiveSupport::TestCase
  class RecordingClient
    attr_reader :calls

    def initialize(error: nil)
      @error = error
      @calls = []
    end

    def start_call(operation:, attempt:)
      raise @error if @error

      calls << { operation:, attempt: }
      VoiceGateway::StartCallResult.new(external_call_id: "fake_#{attempt.public_id}", status: "queued")
    end
  end

  setup do
    @operation = VoiceOperations::Creator.call(
      workspace: workspaces(:lipepay),
      agent_version: agent_versions(:sales_v1),
      idempotency_key: "dispatcher-test",
      attributes: {
        external_reference: "appointment_dispatcher",
        purpose: "appointment_confirmation",
        phone_e164: contacts(:authorized).phone_e164,
        contact: contacts(:authorized)
      }
    ).operation
  end

  test "dispatches one attempt and records the accepted command" do
    client = RecordingClient.new

    first = VoiceOperations::Dispatcher.call(operation: @operation, client:)
    second = VoiceOperations::Dispatcher.call(operation: @operation.reload, client:)

    assert_equal first, second
    assert_equal 1, client.calls.size
    assert_equal "fake_#{first.public_id}", first.external_call_id
    assert first.queued?
    assert @operation.reload.in_progress?
    assert_equal 1, @operation.call_events.where(event_type: "call.queued").count
  end

  test "records an explicit failure without retrying an ambiguous command" do
    client = RecordingClient.new(error: VoiceGateway::RequestFailed.new("Gateway unavailable"))

    attempt = VoiceOperations::Dispatcher.call(operation: @operation, client:)

    assert attempt.failed?
    assert_equal "gateway_request_failed", attempt.failure_code
    assert_equal "Gateway unavailable", attempt.failure_reason
    assert @operation.reload.awaiting_outcome?
  end
end

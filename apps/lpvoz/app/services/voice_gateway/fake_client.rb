module VoiceGateway
  class FakeClient
    def start_call(operation:, attempt:)
      StartCallResult.new(
        external_call_id: "fake_#{attempt.public_id}",
        status: "queued"
      )
    end
  end
end

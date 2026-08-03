require "test_helper"

class IntegrationDeliveries::DelivererTest < ActiveSupport::TestCase
  class RecordingTransport
    Response = Data.define(:status, :body)
    attr_reader :requests

    def initialize(status: 202)
      @status = status
      @requests = []
    end

    def post(url:, raw_body:, headers:)
      requests << { url:, raw_body:, headers: }
      Response.new(status: @status, body: "accepted")
    end
  end

  setup do
    issued = IntegrationInstallations::Issuer.call(
      workspace: workspaces(:lipepay),
      created_by: users(:one),
      name: "LPÓticas Clínica",
      external_tenant_id: "deliverer_tenant",
      callback_url: "https://clinic.example.test/api/lpvoz/events"
    )
    @installation = issued.installation
    @delivery = @installation.integration_deliveries.create!(
      workspace: workspaces(:lipepay),
      event_id: "evt_delivery_test",
      event_type: "voice_operation.accepted",
      destination_url: @installation.callback_url,
      payload: { event_id: "evt_delivery_test", event_type: "voice_operation.accepted" }
    )
  end

  test "signs and marks a successful delivery" do
    transport = RecordingTransport.new

    IntegrationDeliveries::Deliverer.call(delivery: @delivery, transport:)

    assert @delivery.reload.delivered?
    assert_equal 1, @delivery.attempts
    request = transport.requests.sole
    assert_equal @installation.callback_url, request.fetch(:url)
    assert_match(/\Asha256=[a-f0-9]{64}\z/, request.dig(:headers, "X-LPvoz-Signature"))
  end

  test "records a retryable failure" do
    transport = RecordingTransport.new(status: 503)

    assert_raises IntegrationDeliveries::DeliveryFailed do
      IntegrationDeliveries::Deliverer.call(delivery: @delivery, transport:)
    end

    assert @delivery.reload.failed?
    assert_equal 1, @delivery.attempts
    assert_equal 503, @delivery.response_status
  end
end

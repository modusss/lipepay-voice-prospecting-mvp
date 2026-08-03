module IntegrationDeliveries
  class Deliverer
    def self.call(...)
      new(...).call
    end

    def initialize(delivery:, transport: Transport.build)
      @delivery = delivery
      @transport = transport
    end

    def call
      return delivery if delivery.delivered?

      delivery.with_lock do
        delivery.update!(
          status: :delivering,
          attempts: delivery.attempts + 1,
          last_error: nil
        )
      end

      raw_body = ActiveSupport::JSON.encode(delivery.payload)
      timestamp = Time.current.iso8601
      response = transport.post(
        url: delivery.destination_url,
        raw_body:,
        headers: signed_headers(raw_body:, timestamp:)
      )
      raise DeliveryFailed, "Callback returned HTTP #{response.status}" unless response.status.to_i.between?(200, 299)

      delivery.update!(
        status: :delivered,
        delivered_at: Time.current,
        response_status: response.status,
        response_body_excerpt: response.body.to_s.first(1_000),
        next_attempt_at: nil
      )
      delivery
    rescue DeliveryFailed => error
      record_failure(error, response)
      raise
    rescue StandardError => error
      record_failure(error, defined?(response) ? response : nil)
      raise DeliveryFailed, error.message
    end

    private
      attr_reader :delivery, :transport

      def signed_headers(raw_body:, timestamp:)
        {
          "Content-Type" => "application/json",
          "X-LPvoz-Event" => delivery.event_id,
          "X-LPvoz-Timestamp" => timestamp,
          "X-LPvoz-Signature" => VoiceGateway::Signer.sign(
            raw_body:,
            timestamp:,
            secret: delivery.integration_installation.signing_secret
          )
        }
      end

      def record_failure(error, response)
        return unless delivery.persisted?

        delivery.update!(
          status: :failed,
          response_status: response&.status,
          response_body_excerpt: response&.body.to_s.first(1_000),
          last_error: error.message,
          next_attempt_at: 5.minutes.from_now
        )
      end
  end
end

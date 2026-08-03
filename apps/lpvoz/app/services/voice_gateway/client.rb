require "net/http"

module VoiceGateway
  class Client
    OPEN_TIMEOUT = 5
    READ_TIMEOUT = 15

    def initialize(base_url:, shared_secret:)
      @base_url = base_url
      @shared_secret = shared_secret
    end

    def start_call(operation:, attempt:)
      raw_body = ActiveSupport::JSON.encode(payload_for(operation, attempt))
      timestamp = Time.current.iso8601
      request = Net::HTTP::Post.new(endpoint_uri)
      request["Content-Type"] = "application/json"
      request["Idempotency-Key"] = attempt.gateway_request_id
      request["X-LPvoz-Timestamp"] = timestamp
      request["X-LPvoz-Signature"] = Signer.sign(raw_body:, timestamp:, secret: shared_secret)
      request.body = raw_body

      response = perform(request)
      unless response.is_a?(Net::HTTPSuccess)
        raise RequestFailed, "Voice Gateway returned HTTP #{response.code}"
      end

      parsed = ActiveSupport::JSON.decode(response.body)
      StartCallResult.new(
        external_call_id: parsed.fetch("callSid"),
        status: parsed.fetch("status")
      )
    rescue JSON::ParserError, KeyError => error
      raise RequestFailed, "Voice Gateway returned an invalid response: #{error.message}"
    rescue SocketError, SystemCallError, Timeout::Error => error
      raise RequestFailed, "Voice Gateway request failed: #{error.message}"
    end

    private
      attr_reader :base_url, :shared_secret

      def endpoint_uri
        URI.join("#{base_url.delete_suffix('/')}/", "internal/v1/calls")
      end

      def perform(request)
        Net::HTTP.start(
          endpoint_uri.host,
          endpoint_uri.port,
          use_ssl: endpoint_uri.scheme == "https",
          open_timeout: OPEN_TIMEOUT,
          read_timeout: READ_TIMEOUT
        ) { |http| http.request(request) }
      end

      def payload_for(operation, attempt)
        snapshot = operation.agent_version.snapshot
        {
          operationId: operation.public_id,
          attemptId: attempt.public_id,
          to: operation.phone_e164,
          leadId: attempt.public_id,
          firstName: operation.contact_snapshot["display_name"],
          instructions: snapshot["instructions"]
        }.compact
      end
  end
end

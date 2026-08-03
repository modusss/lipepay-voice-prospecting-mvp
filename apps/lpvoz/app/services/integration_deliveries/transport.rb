require "net/http"

module IntegrationDeliveries
  module Transport
    Response = Data.define(:status, :body)

    def self.build
      adapter = ENV.fetch("INTEGRATION_DELIVERY_ADAPTER", Rails.env.production? ? "http" : "fake")
      return Http.new if adapter == "http"

      Fake.new
    end

    class Http
      def post(url:, raw_body:, headers:)
        uri = URI.parse(url)
        request = Net::HTTP::Post.new(uri)
        headers.each { |name, value| request[name] = value }
        request.body = raw_body

        response = Net::HTTP.start(
          uri.host,
          uri.port,
          use_ssl: true,
          open_timeout: 5,
          read_timeout: 10
        ) { |http| http.request(request) }
        Response.new(status: response.code.to_i, body: response.body)
      end
    end

    class Fake
      def post(url:, raw_body:, headers:)
        Rails.logger.info("Fake integration callback accepted url=#{url} bytes=#{raw_body.bytesize} headers=#{headers.keys.join(',')}")
        Response.new(status: 202, body: "accepted")
      end
    end
  end
end

class IntegrationDeliveryJob < ApplicationJob
  queue_as :default

  retry_on IntegrationDeliveries::DeliveryFailed, wait: :polynomially_longer, attempts: 5 do |job, error|
    delivery = IntegrationDelivery.find_by(id: job.arguments.first)
    delivery&.update!(status: :dead, next_attempt_at: nil, last_error: error.message)
  end

  def perform(integration_delivery_id)
    delivery = IntegrationDelivery.find(integration_delivery_id)
    return if delivery.delivered? || delivery.dead?

    IntegrationDeliveries::Deliverer.call(delivery:)
  end
end

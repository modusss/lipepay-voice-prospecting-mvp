module Api
  module Internal
    class VoiceEventsController < ApplicationController
      allow_unauthenticated_access
      skip_forgery_protection
      before_action :verify_gateway_signature

      def create
        operation = VoiceOperation.find_by!(public_id: event_payload.fetch(:operation_id))
        result = CallEvents::Ingestor.call(
          workspace: operation.workspace,
          payload: event_payload,
          signature_validated: true
        )

        render json: {
          event_id: result.event.event_id,
          status: result.event.processing_status
        }, status: result.created? ? :accepted : :ok
      rescue ActiveRecord::RecordNotFound, KeyError
        render json: { error: "Operação ou tentativa não encontrada." }, status: :not_found
      rescue ArgumentError, ActiveRecord::RecordInvalid => error
        render json: { error: "Evento inválido.", detail: error.message }, status: :unprocessable_entity
      end

      private
        def verify_gateway_signature
          valid = VoiceGateway::SignatureVerifier.valid?(
            raw_body: request.raw_post,
            timestamp: request.headers["X-LPvoz-Timestamp"],
            signature: request.headers["X-LPvoz-Signature"],
            secret: VoiceGateway.shared_secret
          )
          render json: { error: "Assinatura inválida ou expirada." }, status: :unauthorized unless valid
        end

        def event_payload
          @event_payload ||= request.request_parameters.deep_symbolize_keys
        end
    end
  end
end

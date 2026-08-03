module Api
  module Internal
    class CallContextsController < ApplicationController
      allow_unauthenticated_access
      skip_forgery_protection
      before_action :verify_gateway_signature

      def create
        operation = VoiceOperation.find_by!(public_id: context_payload.fetch(:operation_id))
        attempt = operation.call_attempts.find_by!(public_id: context_payload.fetch(:attempt_id))
        snapshot = operation.agent_version.snapshot

        render json: {
          operationId: operation.public_id,
          attemptId: attempt.public_id,
          leadId: attempt.public_id,
          to: operation.phone_e164,
          firstName: operation.contact_snapshot["display_name"],
          instructions: snapshot["instructions"]
        }.compact
      rescue ActiveRecord::RecordNotFound, KeyError
        render json: { error: "Contexto da tentativa não encontrado." }, status: :not_found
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

        def context_payload
          @context_payload ||= request.request_parameters.deep_symbolize_keys
        end
    end
  end
end

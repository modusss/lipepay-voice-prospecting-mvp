module Api
  module Internal
    class VoiceOperationsController < ApplicationController
      class UnsupportedPurpose < StandardError; end

      allow_unauthenticated_access
      skip_forgery_protection
      before_action :authenticate_installation
      before_action :verify_installation_signature

      def create
        ensure_purpose_allowed!
        result = VoiceOperations::Creator.call(
          workspace: installation.workspace,
          agent_version: published_agent_version,
          idempotency_key: request.headers["Idempotency-Key"],
          attributes: operation_attributes
        )

        if result.created?
          IntegrationDeliveries::Publisher.operation_accepted(result.operation)
          enqueue_operation(result.operation)
          record_audit_event(result.operation)
        end

        render json: operation_response(result.operation), status: result.created? ? :accepted : :ok
      rescue VoiceOperations::Creator::IdempotencyConflict => error
        render json: { error: "Chave de idempotência já utilizada.", detail: error.message }, status: :conflict
      rescue VoiceOperations::Creator::IneligibleContact => error
        render json: { error: "Contato não elegível.", detail: error.message }, status: :unprocessable_entity
      rescue UnsupportedPurpose => error
        render json: { error: error.message }, status: :unprocessable_entity
      rescue ActiveRecord::RecordNotFound
        render json: { error: "Agente publicado não encontrado." }, status: :not_found
      rescue ActiveRecord::RecordInvalid, KeyError, ArgumentError => error
        render json: { error: "Operação inválida.", detail: error.message }, status: :unprocessable_entity
      end

      def cancel
        operation = installation.voice_operations.find_by!(public_id: params[:id])
        reason = cancel_payload.fetch(:reason, "external_cancellation")
        CadenceRuntime::Canceler.call(operation:, reason:)
        installation.workspace.audit_events.create!(
          actor: installation,
          target: operation,
          action: "voice_operation.cancelled_via_integration",
          correlation_id: request.headers["Idempotency-Key"],
          data: { reason: }
        )
        render json: operation_response(operation.reload), status: :ok
      rescue ActiveRecord::RecordNotFound
        render json: { error: "Operação não encontrada." }, status: :not_found
      end

      private
        attr_reader :installation

        def authenticate_installation
          @installation = IntegrationInstallation.active.find_by(
            public_id: request.headers["X-LPvoz-Installation"]
          )
          render json: { error: "Instalação inválida ou revogada." }, status: :unauthorized unless installation
        end

        def verify_installation_signature
          return unless installation

          valid = VoiceGateway::SignatureVerifier.valid?(
            raw_body: request.raw_post,
            timestamp: request.headers["X-LPvoz-Timestamp"],
            signature: request.headers["X-LPvoz-Signature"],
            secret: installation.signing_secret
          )
          render json: { error: "Assinatura inválida ou expirada." }, status: :unauthorized unless valid
        end

        def ensure_purpose_allowed!
          purpose = operation_payload.fetch(:purpose)
          return if installation.allows_purpose?(purpose)

          raise UnsupportedPurpose, "Finalidade não autorizada para esta instalação."
        end

        def published_agent_version
          version_number = published_cadence_version&.snapshot&.fetch("agent_version_number") || selected_agent.published_version_number
          selected_agent.agent_versions.find_by!(version_number:)
        end

        def selected_agent
          @selected_agent ||= installation.workspace.agents.published.find_by!(slug: operation_payload.fetch(:agent_key))
        end

        def operation_attributes
          contact = operation_payload.fetch(:contact)
          {
            integration_installation: installation,
            cadence_version: published_cadence_version,
            external_reference: operation_payload.fetch(:external_reference),
            purpose: operation_payload.fetch(:purpose),
            phone_e164: contact.fetch(:phone),
            contact_snapshot: { display_name: contact[:display_name] }.compact,
            context_snapshot: operation_payload.fetch(:context, {}),
            metadata: { source: "integration_api", external_tenant_id: installation.external_tenant_id },
            scheduled_for: parsed_scheduled_for
          }
        end

        def parsed_scheduled_for
          value = operation_payload[:scheduled_for]
          value.present? ? Time.zone.parse(value.to_s) : nil
        end

        def published_cadence_version
          return @published_cadence_version if defined?(@published_cadence_version)

          cadence_key = operation_payload[:cadence_key]
          return @published_cadence_version = nil if cadence_key.blank?

          cadence = installation.workspace.cadences.published.find_by!(slug: cadence_key)
          raise ActiveRecord::RecordNotFound if cadence.agent_id != selected_agent.id

          @published_cadence_version = cadence.cadence_versions.find_by!(version_number: cadence.published_version_number)
        end

        def enqueue_operation(operation)
          if operation.scheduled_for&.future?
            StartVoiceOperationJob.set(wait_until: operation.scheduled_for).perform_later(operation.id)
          else
            StartVoiceOperationJob.perform_later(operation.id)
          end
        end

        def record_audit_event(operation)
          installation.workspace.audit_events.create!(
            actor: installation,
            target: operation,
            action: "voice_operation.created_via_integration",
            correlation_id: request.headers["Idempotency-Key"],
            data: { external_reference: operation.external_reference, purpose: operation.purpose }
          )
        end

        def operation_response(operation)
          {
            id: operation.public_id,
            external_reference: operation.external_reference,
            status: operation.status,
            requested_at: operation.requested_at.iso8601(6)
          }
        end

        def operation_payload
          @operation_payload ||= request.request_parameters.deep_symbolize_keys
        end


        def cancel_payload
          @cancel_payload ||= request.request_parameters.deep_symbolize_keys
        end
    end
  end
end

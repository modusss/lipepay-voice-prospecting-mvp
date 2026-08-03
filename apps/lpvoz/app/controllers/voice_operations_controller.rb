class VoiceOperationsController < ApplicationController
  before_action :set_voice_operation, only: %i[show cancel outcome]
  before_action :require_operation_management, except: %i[index show]

  def index
    @voice_operations = current_workspace.voice_operations
      .includes(:contact, :agent_version, :call_outcome, :call_attempts)
      .recent_first
      .limit(200)
    @status_counts = current_workspace.voice_operations.group(:status).count
  end

  def show
    @call_attempts = @voice_operation.call_attempts.order(:attempt_number)
    @call_events = @voice_operation.call_events.order(:occurred_at, :id)
    @call_outcome = @voice_operation.call_outcome
    @cadence_actions = @voice_operation.cadence_actions.order(:step_position)
    @integration_deliveries = @voice_operation.integration_deliveries.order(:created_at)
    @total_cost = @voice_operation.cost_entries.sum(:amount)
  end

  def new
    @voice_operation = current_workspace.voice_operations.new(
      contact_id: params[:contact_id],
      purpose: "appointment_confirmation",
      idempotency_key: SecureRandom.uuid
    )
    load_form_options
  end

  def create
    contact = current_workspace.contacts.find(voice_operation_params[:contact_id])
    agent_version = current_workspace.agent_versions.find(voice_operation_params[:agent_version_id])
    cadence_version = current_workspace.cadence_versions.find_by(id: voice_operation_params[:cadence_version_id])
    result = VoiceOperations::Creator.call(
      workspace: current_workspace,
      agent_version:,
      idempotency_key: voice_operation_params[:idempotency_key],
      attributes: {
        contact:,
        cadence_version:,
        external_reference: voice_operation_params[:external_reference],
        purpose: voice_operation_params[:purpose],
        phone_e164: contact.phone_e164,
        contact_snapshot: { display_name: contact.name },
        scheduled_for: parsed_scheduled_for,
        metadata: { source: "manual" }
      }
    )

    enqueue_operation(result.operation) if result.created?
    redirect_to voice_operation_path(result.operation), notice: result.created? ? "Ligação criada e enviada para execução." : "Esta solicitação já havia sido recebida."
  rescue ActiveRecord::RecordNotFound
    redirect_to new_voice_operation_path, alert: "Contato ou versão do agente não pertence ao workspace."
  rescue ActiveRecord::RecordInvalid, VoiceOperations::Creator::IdempotencyConflict, VoiceOperations::Creator::IneligibleContact => error
    @voice_operation = current_workspace.voice_operations.new(voice_operation_params)
    @voice_operation.errors.add(:base, error.message)
    load_form_options
    render :new, status: :unprocessable_entity
  end

  def cancel
    CadenceRuntime::Canceler.call(operation: @voice_operation, reason: "Cancelada manualmente por #{current_user.name}.")
    redirect_to voice_operation_path(@voice_operation), notice: "Operação cancelada.", status: :see_other
  rescue VoiceOperation::InvalidTransition => error
    redirect_to voice_operation_path(@voice_operation), alert: error.message, status: :see_other
  end

  def outcome
    attempt = @voice_operation.call_attempts.find(call_outcome_params[:call_attempt_id])
    VoiceOperations::OutcomeRecorder.call(
      operation: @voice_operation,
      attempt:,
      attributes: call_outcome_params.except(:call_attempt_id).merge(collected_data: {})
    )
    redirect_to voice_operation_path(@voice_operation), notice: "Resultado registrado."
  rescue ActiveRecord::RecordNotFound
    redirect_to voice_operation_path(@voice_operation), alert: "Tentativa inválida."
  rescue ActiveRecord::RecordInvalid, VoiceOperations::OutcomeRecorder::OutcomeConflict, VoiceOperation::InvalidTransition => error
    redirect_to voice_operation_path(@voice_operation), alert: error.message
  end

  private
    def set_voice_operation
      @voice_operation = current_workspace.voice_operations.find(params[:id])
    end

    def voice_operation_params
      params.require(:voice_operation).permit(
        :contact_id,
        :agent_version_id,
        :cadence_version_id,
        :external_reference,
        :idempotency_key,
        :purpose,
        :scheduled_for
      )
    end

    def call_outcome_params
      params.require(:call_outcome).permit(
        :call_attempt_id,
        :classification,
        :identity_status,
        :summary,
        :confidence,
        :needs_review,
        :next_action
      )
    end

    def parsed_scheduled_for
      return if voice_operation_params[:scheduled_for].blank?

      Time.zone.parse(voice_operation_params[:scheduled_for])
    end

    def enqueue_operation(operation)
      if operation.scheduled_for.present? && operation.scheduled_for.future?
        StartVoiceOperationJob.set(wait_until: operation.scheduled_for).perform_later(operation.id)
      else
        StartVoiceOperationJob.perform_later(operation.id)
      end
    end

    def load_form_options
      @contacts = current_workspace.contacts.active.consent_granted.order(:name)
      @agent_versions = current_workspace.agent_versions
        .joins(:agent)
        .merge(current_workspace.agents.published)
        .includes(:agent)
        .order("agents.name", version_number: :desc)
      @cadence_versions = current_workspace.cadence_versions
        .joins(:cadence)
        .merge(current_workspace.cadences.published)
        .includes(:cadence)
        .order("cadences.name", version_number: :desc)
    end

    def require_operation_management
      return if can_manage_operation?

      redirect_to voice_operations_path, alert: "Seu perfil possui acesso somente para consulta."
    end
end

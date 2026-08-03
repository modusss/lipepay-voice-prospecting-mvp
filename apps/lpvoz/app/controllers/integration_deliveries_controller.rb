class IntegrationDeliveriesController < ApplicationController
  before_action :require_operation_management

  def redeliver
    integration = current_workspace.integration_installations.find(params[:integration_id])
    delivery = integration.integration_deliveries.find(params[:id])
    delivery.update!(status: :pending, next_attempt_at: nil, last_error: nil)
    IntegrationDeliveryJob.perform_later(delivery.id)
    redirect_to integration_path(integration), notice: "Callback colocado novamente na fila.", status: :see_other
  end

  private
    def require_operation_management
      return if can_manage_operation?

      redirect_to dashboard_path, alert: "Seu perfil possui acesso somente para consulta."
    end
end

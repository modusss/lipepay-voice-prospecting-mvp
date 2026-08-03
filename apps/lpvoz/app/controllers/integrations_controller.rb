class IntegrationsController < ApplicationController
  before_action :require_operation_management
  before_action :set_integration, only: %i[show rotate_secret revoke]

  def index
    @integrations = current_workspace.integration_installations.order(created_at: :desc)
  end

  def show
    load_deliveries
  end

  def new
    @integration = current_workspace.integration_installations.new
  end

  def create
    issued = IntegrationInstallations::Issuer.call(
      workspace: current_workspace,
      created_by: current_user,
      **integration_params.to_h.symbolize_keys
    )
    @integration = issued.installation
    @revealed_secret = issued.signing_secret
    load_deliveries
    render :show, status: :created
  rescue ActiveRecord::RecordInvalid => error
    @integration = error.record
    render :new, status: :unprocessable_entity
  end

  def rotate_secret
    @revealed_secret = @integration.rotate_signing_secret!
    load_deliveries
    render :show, status: :ok
  end

  def revoke
    @integration.update!(status: :revoked)
    redirect_to integration_path(@integration), notice: "Integração revogada. Novas solicitações serão recusadas.", status: :see_other
  end

  private
    def set_integration
      @integration = current_workspace.integration_installations.find(params[:id])
    end

    def integration_params
      params.require(:integration_installation).permit(:name, :external_tenant_id, :callback_url)
    end

    def load_deliveries
      @deliveries = @integration.integration_deliveries.order(created_at: :desc).limit(100)
    end

    def require_operation_management
      return if can_manage_operation?

      redirect_to dashboard_path, alert: "Seu perfil possui acesso somente para consulta."
    end
end

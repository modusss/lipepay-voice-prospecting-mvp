class CadencesController < ApplicationController
  before_action :set_cadence, only: %i[show edit update destroy publish archive restore]
  before_action :require_operation_management, except: %i[index show]

  def index
    scope = current_workspace.cadences.includes(:agent).recent_first
    scope = scope.where(status: params[:status]) if Cadence.statuses.key?(params[:status])
    if params[:query].present?
      escaped_query = Cadence.sanitize_sql_like(params[:query].strip)
      scope = scope.where("cadences.name ILIKE :query OR cadences.description ILIKE :query", query: "%#{escaped_query}%")
    end

    @cadences = scope.limit(100)
    @status_counts = current_workspace.cadences.group(:status).count
  end

  def show
    @steps = @cadence.cadence_steps.ordered
    @cadence_step = @cadence.cadence_steps.new if can_manage_operation?
    @versions = @cadence.cadence_versions.includes(:published_by).order(version_number: :desc)
  end

  def new
    @cadence = current_workspace.cadences.new(trigger_type: :manual)
    load_agents
  end

  def create
    @cadence = current_workspace.cadences.new(cadence_params)
    @cadence.created_by = current_user

    if @cadence.save
      redirect_to flow_path(@cadence), notice: "Fluxo criado. Adicione as etapas da cadência."
    else
      load_agents
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    load_agents
  end

  def update
    if @cadence.update(cadence_params)
      redirect_to flow_path(@cadence), notice: "Configurações do fluxo atualizadas."
    else
      load_agents
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    if @cadence.destroy
      redirect_to flows_path, notice: "Fluxo removido.", status: :see_other
    else
      redirect_to flow_path(@cadence), alert: @cadence.errors.full_messages.to_sentence, status: :see_other
    end
  end

  def publish
    version = @cadence.publish!(user: current_user)
    redirect_to flow_path(@cadence), notice: "Fluxo publicado na versão #{version.version_number}."
  rescue ActiveRecord::RecordInvalid => error
    redirect_to flow_path(@cadence), alert: error.record.errors.full_messages.to_sentence, status: :see_other
  end

  def archive
    @cadence.update!(status: :archived)
    redirect_to flow_path(@cadence), notice: "Fluxo arquivado.", status: :see_other
  end

  def restore
    @cadence.update!(status: :draft)
    redirect_to flow_path(@cadence), notice: "Fluxo restaurado como rascunho.", status: :see_other
  end

  private
    def set_cadence
      @cadence = current_workspace.cadences.find(params[:id])
    end

    def cadence_params
      params.require(:cadence).permit(:name, :slug, :description, :trigger_type, :agent_id)
    end

    def load_agents
      @agents = current_workspace.agents.where.not(status: :archived).order(:name)
    end

    def require_operation_management
      return if can_manage_operation?

      redirect_to flows_path, alert: "Seu perfil possui acesso somente para consulta."
    end
end

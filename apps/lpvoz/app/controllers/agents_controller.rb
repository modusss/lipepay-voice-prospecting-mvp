class AgentsController < ApplicationController
  before_action :set_agent, only: %i[show edit update destroy publish archive restore]
  before_action :require_operation_management, except: %i[index show]

  def index
    scope = current_workspace.agents.includes(:created_by).recent_first
    scope = scope.where(status: params[:status]) if Agent.statuses.key?(params[:status])
    scope = scope.where(provider: params[:provider]) if Agent.providers.key?(params[:provider])
    if params[:query].present?
      escaped_query = Agent.sanitize_sql_like(params[:query].strip)
      scope = scope.where("agents.name ILIKE :query OR agents.description ILIKE :query", query: "%#{escaped_query}%")
    end

    @agents = scope.limit(100)
    @status_counts = current_workspace.agents.group(:status).count
  end

  def show
    @versions = @agent.agent_versions.includes(:published_by).order(version_number: :desc)
  end

  def new
    @agent = current_workspace.agents.new(
      channel_mode: :outbound,
      provider: :openai,
      language: "pt-BR",
      llm_model: "gpt-realtime",
      voice_name: "marin"
    )
  end

  def create
    @agent = current_workspace.agents.new(agent_params)
    @agent.created_by = current_user

    if @agent.save
      redirect_to agent_path(@agent), notice: "Agente criado. Complete o rascunho antes de publicar."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @agent.update(agent_params)
      redirect_to agent_path(@agent), notice: "Rascunho do agente atualizado."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    if @agent.destroy
      redirect_to agents_path, notice: "Agente removido.", status: :see_other
    else
      redirect_to agent_path(@agent), alert: @agent.errors.full_messages.to_sentence, status: :see_other
    end
  end

  def publish
    version = @agent.publish!(user: current_user)
    redirect_to agent_path(@agent), notice: "Agente publicado na versão #{version.version_number}."
  rescue ActiveRecord::RecordInvalid => error
    redirect_to agent_path(@agent), alert: error.record.errors.full_messages.to_sentence, status: :see_other
  end

  def archive
    @agent.update!(status: :archived)
    redirect_to agent_path(@agent), notice: "Agente arquivado.", status: :see_other
  end

  def restore
    @agent.update!(status: :draft)
    redirect_to agent_path(@agent), notice: "Agente restaurado como rascunho.", status: :see_other
  end

  private
    def set_agent
      @agent = current_workspace.agents.find(params[:id])
    end

    def agent_params
      permitted = params.require(:agent).permit(
        :name,
        :slug,
        :description,
        :channel_mode,
        :language,
        :provider,
        :llm_model,
        :voice_name,
        :instructions,
        :initial_message,
        :script,
        :knowledge_base,
        :tools_text,
        :collection_fields_text,
        :outcome_definitions_text,
        :temperature,
        :max_response_tokens,
        :speaking_speed,
        :stability,
        :similarity
      )

      permitted.except(
        :tools_text,
        :collection_fields_text,
        :outcome_definitions_text,
        :temperature,
        :max_response_tokens,
        :speaking_speed,
        :stability,
        :similarity
      ).merge(
        tools: lines_to_array(permitted[:tools_text]),
        collection_fields: lines_to_array(permitted[:collection_fields_text]),
        outcome_definitions: lines_to_array(permitted[:outcome_definitions_text]),
        settings: settings_from(permitted)
      )
    end

    def lines_to_array(value)
      value.to_s.lines.map(&:strip).compact_blank.uniq
    end

    def settings_from(permitted)
      current_settings = @agent&.settings || {}
      current_settings.merge(
        "temperature" => permitted[:temperature].presence,
        "max_response_tokens" => permitted[:max_response_tokens].presence,
        "speaking_speed" => permitted[:speaking_speed].presence,
        "stability" => permitted[:stability].presence,
        "similarity" => permitted[:similarity].presence
      ).compact
    end

    def require_operation_management
      return if can_manage_operation?

      redirect_to agents_path, alert: "Seu perfil possui acesso somente para consulta."
    end
end

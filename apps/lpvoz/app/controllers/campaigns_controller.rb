class CampaignsController < ApplicationController
  before_action :set_campaign, only: %i[show edit update destroy activate pause complete archive]
  before_action :require_operation_management, except: %i[index show]

  def index
    scope = current_workspace.campaigns.includes(:agent, :cadence, :campaign_contacts).recent_first
    scope = scope.where(status: params[:status]) if Campaign.statuses.key?(params[:status])
    if params[:query].present?
      escaped = Campaign.sanitize_sql_like(params[:query].strip)
      scope = scope.where("campaigns.name ILIKE :query OR campaigns.description ILIKE :query", query: "%#{escaped}%")
    end

    @campaigns = scope.limit(100)
    @status_counts = current_workspace.campaigns.group(:status).count
  end

  def show
    @campaign_contacts = @campaign.campaign_contacts.includes(:contact).order(:status, :created_at)
    @contact_status_counts = @campaign.campaign_contacts.group(:status).count
  end

  def new
    @campaign = current_workspace.campaigns.new(
      status: :draft,
      channel_mode: :voice,
      timezone: "America/Bahia"
    )
    load_form_options
  end

  def create
    @campaign = current_workspace.campaigns.new(campaign_params)
    @campaign.created_by = current_user

    save_with_contacts("Campanha criada com sucesso.", :new)
  end

  def edit
    load_form_options
  end

  def update
    @campaign.assign_attributes(campaign_params)
    save_with_contacts("Campanha atualizada.", :edit)
  end

  def destroy
    @campaign.destroy!
    redirect_to campaigns_path, notice: "Campanha removida.", status: :see_other
  end

  def activate
    transition_campaign(:activate!, "Campanha ativada.")
  end

  def pause
    transition_campaign(:pause!, "Campanha pausada.")
  end

  def complete
    transition_campaign(:complete!, "Campanha concluída.")
  end

  def archive
    @campaign.update!(status: :archived)
    redirect_to campaign_path(@campaign), notice: "Campanha arquivada.", status: :see_other
  end

  private
    def set_campaign
      @campaign = current_workspace.campaigns.find(params[:id])
    end

    def campaign_params
      params.require(:campaign).permit(
        :name,
        :slug,
        :description,
        :status,
        :channel_mode,
        :timezone,
        :starts_at,
        :ends_at,
        :agent_id,
        :cadence_id
      )
    end

    def selected_contact_ids
      Array(params.dig(:campaign, :contact_ids)).compact_blank
    end

    def save_with_contacts(success_message, failure_template)
      Campaign.transaction do
        @campaign.save!
        sync_contacts!
        @campaign.validate!
      end

      redirect_to campaign_path(@campaign), notice: success_message
    rescue ActiveRecord::RecordInvalid
      load_form_options
      render failure_template, status: :unprocessable_entity
    end

    def sync_contacts!
      contacts = current_workspace.contacts.where(id: selected_contact_ids)
      @campaign.campaign_contacts.where.not(contact_id: contacts.select(:id)).destroy_all
      contacts.find_each do |contact|
        @campaign.campaign_contacts.find_or_create_by!(workspace: current_workspace, contact:)
      end
    end

    def load_form_options
      @agents = current_workspace.agents.order(:name)
      @cadences = current_workspace.cadences.order(:name)
      @contacts = current_workspace.contacts.active.order(:name)
    end

    def transition_campaign(method, message)
      @campaign.public_send(method)
      redirect_to campaign_path(@campaign), notice: message, status: :see_other
    rescue ArgumentError, ActiveRecord::RecordInvalid => error
      message = error.respond_to?(:record) ? error.record.errors.full_messages.to_sentence : error.message
      redirect_to campaign_path(@campaign), alert: message, status: :see_other
    end

    def require_operation_management
      return if can_manage_operation?

      redirect_to campaigns_path, alert: "Seu perfil possui acesso somente para consulta."
    end
end

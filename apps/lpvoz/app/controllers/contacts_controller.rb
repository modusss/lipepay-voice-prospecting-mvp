class ContactsController < ApplicationController
  before_action :set_contact, only: %i[show edit update destroy suppress restore]
  before_action :require_operation_management, except: %i[index show]

  def index
    scope = current_workspace.contacts.includes(:campaign_contacts).recent_first
    scope = scope.where(status: params[:status]) if Contact.statuses.key?(params[:status])
    scope = scope.where(consent_status: params[:consent_status]) if Contact.consent_statuses.key?(params[:consent_status])
    scope = scope.search(params[:query]) if params[:query].present?

    @contacts = scope.limit(200)
    @status_counts = current_workspace.contacts.group(:status).count
    @consent_counts = current_workspace.contacts.group(:consent_status).count
  end

  def show
    @campaign_contacts = @contact.campaign_contacts.includes(:campaign).order(updated_at: :desc)
  end

  def new
    @contact = current_workspace.contacts.new(status: :active, consent_status: :pending)
  end

  def create
    @contact = current_workspace.contacts.new(contact_params)
    @contact.created_by = current_user

    if @contact.save
      redirect_to contact_path(@contact), notice: "Contato criado com sucesso."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @contact.update(contact_params)
      redirect_to contact_path(@contact), notice: "Contato atualizado."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    if @contact.destroy
      redirect_to contacts_path, notice: "Contato removido.", status: :see_other
    else
      redirect_to contact_path(@contact), alert: @contact.errors.full_messages.to_sentence, status: :see_other
    end
  end

  def suppress
    @contact.update!(status: :suppressed, consent_status: :revoked)
    redirect_to contact_path(@contact), notice: "Contato incluído na lista de supressão.", status: :see_other
  end

  def restore
    @contact.update!(status: :active)
    redirect_to contact_path(@contact), notice: "Contato restaurado. Revise o consentimento antes de uma campanha.", status: :see_other
  end

  private
    def set_contact
      @contact = current_workspace.contacts.find(params[:id])
    end

    def contact_params
      permitted = params.require(:contact).permit(
        :name,
        :phone_e164,
        :email,
        :status,
        :consent_status,
        :source,
        :notes,
        :consented_at,
        :tags_text
      )

      permitted.except(:tags_text).merge(tags: permitted[:tags_text].to_s.split(",").map(&:strip).compact_blank.uniq)
    end

    def require_operation_management
      return if can_manage_operation?

      redirect_to contacts_path, alert: "Seu perfil possui acesso somente para consulta."
    end
end

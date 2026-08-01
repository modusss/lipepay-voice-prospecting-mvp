class ApplicationController < ActionController::Base
  include Authentication
  before_action :set_current_workspace

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  helper_method :current_user, :current_workspace, :current_membership, :can_manage_operation?, :can_manage_tasks?

  private
    def current_user
      Current.user
    end

    def current_workspace
      Current.workspace
    end

    def current_membership
      Current.membership
    end

    def can_manage_tasks?
      can_manage_operation?
    end

    def can_manage_operation?
      current_membership&.owner? || current_membership&.admin? || current_membership&.operator?
    end

    def set_current_workspace
      return unless Current.user

      Current.membership ||= Current.user.memberships
        .joins(:workspace)
        .merge(Workspace.active)
        .includes(:workspace)
        .order(:created_at)
        .first
      Current.workspace = Current.membership&.workspace

      return if Current.workspace

      terminate_session
      redirect_to new_session_path, alert: "Seu usuário não possui acesso a um workspace ativo."
    end
end

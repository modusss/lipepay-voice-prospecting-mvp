class PasswordsController < ApplicationController
  layout "authentication"
  allow_unauthenticated_access
  before_action :set_user_by_token, only: %i[ edit update ]

  def new
  end

  def create
    if user = User.active.find_by(email_address: params[:email_address])
      PasswordsMailer.reset(user).deliver_later
    end

    redirect_to new_session_path,
      notice: "Se o e-mail estiver cadastrado, as instruções serão enviadas."
  end

  def edit
  end

  def update
    if @user.update(params.permit(:password, :password_confirmation))
      @user.sessions.destroy_all
      redirect_to new_session_path, notice: "Senha alterada. Entre novamente."
    else
      redirect_to edit_password_path(params[:token]), alert: "As senhas não coincidem."
    end
  end

  private
    def set_user_by_token
      @user = User.find_by_password_reset_token!(params[:token])
    rescue ActiveSupport::MessageVerifier::InvalidSignature
      redirect_to new_password_path, alert: "O link é inválido ou expirou."
    end
end

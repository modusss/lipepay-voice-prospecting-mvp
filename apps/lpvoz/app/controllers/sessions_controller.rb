class SessionsController < ApplicationController
  layout "authentication"
  allow_unauthenticated_access only: %i[ new create ]
  rate_limit to: 10,
    within: 3.minutes,
    only: :create,
    with: -> { redirect_to new_session_url, alert: "Muitas tentativas. Aguarde alguns minutos." }

  def new
    redirect_to dashboard_path if authenticated? && Current.user&.internal_access?
  end

  def create
    if (user = User.authenticate_by(login_credentials)) && user.internal_access?
      start_new_session_for user
      redirect_to after_authentication_url
    else
      redirect_to new_session_path,
        alert: "E-mail ou senha inválidos.",
        status: :see_other
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path, notice: "Sessão encerrada.", status: :see_other
  end

  private

  def login_credentials
    {
      email_address: params[:email_address],
      password: params[:password]
    }
  end
end

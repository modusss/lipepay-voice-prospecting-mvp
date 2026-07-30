class PasswordsMailer < ApplicationMailer
  def reset(user)
    @user = user
    mail subject: "Redefinição de senha do LPvoz", to: user.email_address
  end
end

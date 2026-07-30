namespace :lpvoz do
  namespace :admin do
    desc "Cria ou atualiza um administrador interno e seu workspace"
    task create: :environment do
      email = ENV["LPVOZ_ADMIN_EMAIL"].to_s.strip.downcase
      password = ENV["LPVOZ_ADMIN_PASSWORD"].to_s
      name = ENV.fetch("LPVOZ_ADMIN_NAME", "Administrador LPvoz").strip
      workspace_name = ENV.fetch("LPVOZ_WORKSPACE_NAME", "LipePay").strip
      workspace_slug = ENV.fetch("LPVOZ_WORKSPACE_SLUG", workspace_name.parameterize).strip

      abort "Defina LPVOZ_ADMIN_EMAIL." if email.blank?
      abort "Defina LPVOZ_ADMIN_PASSWORD com pelo menos 12 caracteres." if password.length < 12

      ActiveRecord::Base.transaction do
        workspace = Workspace.find_or_initialize_by(slug: workspace_slug)
        workspace.update!(name: workspace_name, active: true)

        user = User.find_or_initialize_by(email_address: email)
        user.update!(name: name, password: password, active: true)

        membership = Membership.find_or_initialize_by(user: user, workspace: workspace)
        membership.update!(role: :owner)
      end

      puts "Administrador interno configurado para #{email} no workspace #{workspace_name}."
    end
  end
end

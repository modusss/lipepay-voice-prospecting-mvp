demo_seed_enabled = !Rails.env.production? || ENV["LPVOZ_ENABLE_DEMO_SEED"] == "1"

if demo_seed_enabled
  seed_password = ENV["LPVOZ_SEED_PASSWORD"].presence
  using_default_password = seed_password.blank? && !Rails.env.production?

  if seed_password.blank? && Rails.env.production?
    raise "Defina LPVOZ_SEED_PASSWORD para executar o seed de demonstração em produção."
  end

  seed_password ||= "LPvoz-demo-2026!"
  result = Lpvoz::DemoSeed.run!(password: seed_password)

  puts <<~MESSAGE

    Seed LPvoz concluído:
      workspace: #{result.fetch(:workspace).name}
      usuários: #{result.fetch(:users).size}
      agentes: #{result.fetch(:agents).size}
      fluxos: #{result.fetch(:cadences).size}
      contatos: #{result.fetch(:contacts).size}
      campanhas: #{result.fetch(:campaigns).size}
      tarefas de demonstração: #{result.fetch(:tasks).size}
      login principal: dono@demo.lpvoz.test
  MESSAGE

  if using_default_password
    puts "  senha de desenvolvimento: #{seed_password}"
  else
    puts "  senha: definida por LPVOZ_SEED_PASSWORD"
  end

  target_workspace_slug = ENV.fetch("LPVOZ_SEED_WORKSPACE_SLUG", "lipepay")
  target_workspace = Workspace.find_by(slug: target_workspace_slug)

  if target_workspace && target_workspace != result.fetch(:workspace)
    target_user = target_workspace.memberships.order(Arel.sql("CASE role WHEN 'owner' THEN 0 WHEN 'admin' THEN 1 ELSE 2 END"))
      .includes(:user)
      .first&.user

    if target_user
      workspace_result = Lpvoz::DemoSeed.run_for_workspace!(workspace: target_workspace, user: target_user)
      puts <<~MESSAGE

        Dados de exemplo adicionados ao workspace #{target_workspace.name}:
          agentes: #{workspace_result.fetch(:agents).size}
          fluxos: #{workspace_result.fetch(:cadences).size}
          contatos: #{workspace_result.fetch(:contacts).size}
          campanhas: #{workspace_result.fetch(:campaigns).size}
      MESSAGE
    else
      puts "Workspace #{target_workspace.name} não recebeu exemplos porque não possui usuário associado."
    end
  end
else
  puts "Seed de demonstração ignorado em produção. Defina LPVOZ_ENABLE_DEMO_SEED=1 para habilitá-lo."
end

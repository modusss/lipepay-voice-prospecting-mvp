namespace :env do
  desc "Edit shared .env on production (TARGET=rails|gateway, default: rails)"
  task :edit do
    on roles(:app), primary: true do
      target = ENV.fetch("TARGET", "rails")
      env_path = if target == "gateway"
        "/var/www/lpvoz-gateway/shared/.env"
      else
        File.join(shared_path, ".env")
      end
      editor = ENV.fetch("EDITOR", "nano")

      execute :mkdir, "-p", File.dirname(env_path)
      execute %(test -f "#{env_path}" || touch "#{env_path}")

      info "Editando #{env_path}."
      info "Após salvar, reinicie: ./dep deploy:restart (Rails) ou touch /var/www/lpvoz-gateway/restart.trigger (gateway)."
      execute editor, env_path, interaction: true
    end
  end
end

namespace :rails do
  desc "Open Rails console on production"
  task :c do
    on roles(:app), primary: true do
      within current_path do
        with rails_env: fetch(:rails_env) do
          execute :bundle, :exec, :rails, :console, interaction: true
        end
      end
    end
  end
end

namespace :db do
  desc "Run database migrations on production"
  task :migrate do
    on roles(:db) do
      within current_path do
        with rails_env: fetch(:rails_env) do
          execute :bundle, :exec, :rails, "db:migrate"
        end
      end
    end

    invoke "deploy:restart"
  end

  desc "Run database seeds on production"
  task :seed do
    on roles(:db) do
      within current_path do
        with rails_env: fetch(:rails_env) do
          execute :bundle, :exec, :rails, "db:seed"
        end
      end
    end
  end
end

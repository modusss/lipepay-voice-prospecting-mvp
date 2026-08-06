require "shellwords"

def lpvoz_primary_host(role)
  roles(role).first || raise("Nenhum servidor encontrado para o papel #{role}.")
end

def lpvoz_interactive_ssh(host, remote_script)
  command = [ "ssh", "-tt" ]
  command.concat([ "-p", host.port.to_s ]) if host.port

  Array(host.ssh_options&.fetch(:keys, nil)).each do |key|
    expanded_key = File.expand_path(key)
    command.concat([ "-i", expanded_key ]) if File.file?(expanded_key)
  end

  if host.ssh_options&.fetch(:forward_agent, false)
    command.concat([ "-o", "ForwardAgent=yes" ])
  end

  command << "#{host.user}@#{host.hostname}"
  command << "bash -lc #{Shellwords.escape(remote_script)}"

  success = system(*command)
  raise "Comando SSH interativo falhou." unless success
end

def lpvoz_rails_remote_script(*arguments)
  env_path = Shellwords.escape(fetch(:rails_env_file))
  app_path = Shellwords.escape(current_path.to_s)
  rails_env = Shellwords.escape(fetch(:rails_env))
  command = arguments.map { |argument| Shellwords.escape(argument) }.join(" ")

  <<~BASH
    set -euo pipefail
    set -a
    source #{env_path}
    set +a
    export RAILS_ENV=#{rails_env}
    cd #{app_path}
    exec /home/deploy/.rbenv/bin/rbenv exec bundle exec rails #{command}
  BASH
end

namespace :env do
  desc "Edit production env (TARGET=rails|gateway, default: rails)"
  task :edit do
    target = ENV.fetch("TARGET", "rails")
    env_path = case target
    when "rails"
      fetch(:rails_env_file)
    when "gateway"
      fetch(:gateway_env_file)
    else
      raise "TARGET precisa ser rails ou gateway."
    end

    editor = Shellwords.split(ENV.fetch("EDITOR", "nano"))
    raise "EDITOR não pode estar vazio." if editor.empty?

    escaped_path = Shellwords.escape(env_path)
    escaped_backup_path = Shellwords.escape("#{env_path}.backup")
    escaped_editor = editor.map { |argument| Shellwords.escape(argument) }.join(" ")
    post_save_command = if target == "gateway"
      "touch #{Shellwords.escape(fetch(:gateway_restart_trigger))}"
    else
      "true"
    end
    remote_script = <<~BASH
      set -euo pipefail
      test -f #{escaped_path}
      install -m 600 #{escaped_path} #{escaped_backup_path}
      #{escaped_editor} #{escaped_path}
      chmod 600 #{escaped_path}
      if ! bash -n #{escaped_path}; then
        install -m 600 #{escaped_backup_path} #{escaped_path}
        echo "Arquivo inválido; a versão anterior foi restaurada." >&2
        exit 1
      fi
      #{post_save_command}
      echo "Arquivo salvo e validado: #{escaped_path}"
    BASH

    lpvoz_interactive_ssh(lpvoz_primary_host(:app), remote_script)

    if target == "gateway"
      puts "Voice Gateway reiniciado automaticamente."
    else
      puts "Reinicie o Rails com: bundle exec cap production deploy:restart"
    end
  end
end

namespace :rails do
  desc "Open Rails console on production"
  task :c do
    lpvoz_interactive_ssh(
      lpvoz_primary_host(:app),
      lpvoz_rails_remote_script("console")
    )
  end
end

namespace :db do
  desc "Run database migrations on production"
  task :migrate do
    on roles(:db) do
      execute :bash, "-lc", Shellwords.escape(lpvoz_rails_remote_script("db:migrate"))
    end

    invoke "deploy:restart"
  end

  desc "Run database seeds on production"
  task :seed do
    on roles(:db) do
      execute :bash, "-lc", Shellwords.escape(lpvoz_rails_remote_script("db:seed"))
    end
  end
end

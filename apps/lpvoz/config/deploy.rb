lock "~> 3.19"

set :application, "lpvoz"
set :repo_url, "git@github.com:modusss/LPvoz.git"
set :repo_tree, "apps/lpvoz"
set :branch, ENV.fetch("BRANCH", "main")

set :deploy_to, "/var/www/lpvoz"
set :rails_env, "production"
set :keep_releases, 5

set :rbenv_type, :user
set :rbenv_ruby, "3.3.0"

set :bundle_without, %w[development test].join(" ")
set :bundle_jobs, 4
set :conditionally_migrate, true
set :passenger_restart_with_touch, true

append :linked_files, ".env", "config/master.key"

append :linked_dirs,
  "log",
  "storage",
  "tmp/pids",
  "tmp/cache",
  "tmp/sockets"

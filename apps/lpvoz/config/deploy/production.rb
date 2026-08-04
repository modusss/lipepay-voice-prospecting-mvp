server ENV.fetch("CAP_SSH_HOST", "169.58.81.102"),
  user: ENV.fetch("CAP_SSH_USER", "deploy"),
  roles: %w[app db web],
  primary: true

default_ssh_key = File.expand_path(ENV.fetch("CAP_SSH_KEY", "~/.ssh/id_ed25519"))

ssh_options = {
  config: false,
  auth_methods: %w[publickey],
  keys: [ default_ssh_key ],
  forward_agent: ENV.fetch("CAP_SSH_FORWARD_AGENT", "false") == "true"
}

set :ssh_options, ssh_options

local_override = File.expand_path("local.rb", __dir__)
load local_override if File.exist?(local_override)

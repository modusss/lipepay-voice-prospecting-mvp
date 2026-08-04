server "169.58.81.102",
  user: "deploy",
  roles: %w[app db web],
  primary: true

set :ssh_options,
  auth_methods: %w[publickey],
  forward_agent: false

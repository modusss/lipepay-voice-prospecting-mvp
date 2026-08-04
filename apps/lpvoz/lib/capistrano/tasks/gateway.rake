namespace :gateway do
  desc "Deploy the Node voice gateway from the same Git revision as Rails"
  task :deploy do
    on roles(:app) do
      release_timestamp = fetch(:release_timestamp) || Time.now.utc.strftime("%Y%m%d%H%M%S")
      gateway_root = "/var/www/lpvoz-gateway"
      gateway_releases = File.join(gateway_root, "releases")
      gateway_release = File.join(gateway_releases, release_timestamp)
      gateway_archive = "/tmp/lpvoz-gateway-#{release_timestamp}.tar"
      gateway_current_next = File.join(gateway_root, "current.next")
      revision = fetch(:current_revision) || fetch(:branch)

      execute :mkdir, "-p", gateway_release
      execute :git,
        "--git-dir=#{repo_path}",
        "archive",
        "--format=tar",
        "--output=#{gateway_archive}",
        revision,
        "package.json",
        "package-lock.json",
        "tsconfig.json",
        "tsconfig.build.json",
        "src",
        "public"
      execute :tar, "-xf", gateway_archive, "-C", gateway_release
      execute :rm, "-f", gateway_archive

      within gateway_release do
        execute :ln, "-s", File.join(gateway_root, "shared", ".env"), ".env"
        execute "/usr/local/bin/npm", "ci", "--no-audit", "--no-fund"
        execute "/usr/local/bin/npm", "run", "build"
        execute "/usr/local/bin/npm", "prune", "--omit=dev", "--no-audit", "--no-fund"
      end

      execute :ln, "-sfn", gateway_release, gateway_current_next
      execute :mv, "-Tf", gateway_current_next, File.join(gateway_root, "current")
      execute :touch, File.join(gateway_root, "restart.trigger")

      release_names = capture(
        :find,
        gateway_releases,
        "-mindepth", "1",
        "-maxdepth", "1",
        "-type", "d",
        "-printf", "%f\\n"
      ).lines.map(&:strip).grep(/\A\d{14}\z/).sort.reverse

      release_names.drop(fetch(:keep_releases)).each do |release_name|
        execute :rm, "-rf", File.join(gateway_releases, release_name)
      end
    end
  end
end

after "deploy:published", "gateway:deploy"

require "test_helper"

class Lpvoz::DemoSeedTest < ActiveSupport::TestCase
  PASSWORD = "LPvoz-test-demo-2026!"

  test "cria um workspace completo para demonstração" do
    result = Lpvoz::DemoSeed.run!(password: PASSWORD, now: Time.zone.local(2026, 7, 31, 9))

    workspace = result.fetch(:workspace)
    users = result.fetch(:users)
    agents = result.fetch(:agents)
    cadences = result.fetch(:cadences)
    contacts = result.fetch(:contacts)
    campaigns = result.fetch(:campaigns)
    tasks = result.fetch(:tasks)

    assert_equal "lpvoz-demo", workspace.slug
    assert_equal 4, users.size
    assert_equal 2, agents.size
    assert_equal 2, cadences.size
    assert_equal 12, contacts.size
    assert_equal 3, campaigns.size
    assert_equal 14, tasks.size
    assert_equal %w[admin analyst operator owner], workspace.memberships.pluck(:role).sort
    assert_equal OperationTask.statuses.keys.sort, tasks.map(&:status).uniq.sort
    assert_equal OperationTask.task_types.keys.sort, tasks.map(&:task_type).uniq.sort
    assert tasks.all? { |task| task.metadata["demo_seed"] == true }
    assert agents.fetch(:qualification).published?
    assert_equal 1, agents.fetch(:qualification).agent_versions.count
    assert cadences.fetch(:qualification).published?
    assert_equal 5, cadences.fetch(:qualification).cadence_steps.count
    assert_equal 9, workspace.contacts.consent_granted.count
    assert_equal 1, workspace.campaigns.active.count
    assert_equal 11, workspace.campaign_contacts.count
    assert User.authenticate_by(email_address: "dono@demo.lpvoz.test", password: PASSWORD)
  end

  test "pode ser executado novamente sem duplicar registros" do
    first_result = Lpvoz::DemoSeed.run!(password: PASSWORD)
    counts_after_first_run = record_counts

    second_result = Lpvoz::DemoSeed.run!(password: PASSWORD)

    assert_equal counts_after_first_run, record_counts
    assert_equal first_result.fetch(:workspace).id, second_result.fetch(:workspace).id
    assert_equal first_result.fetch(:tasks).map(&:id).sort, second_result.fetch(:tasks).map(&:id).sort
  end

  test "preenche um workspace existente sem criar usuários ou duplicar dados" do
    workspace = workspaces(:lipepay)
    user = users(:one)

    first_result = Lpvoz::DemoSeed.run_for_workspace!(workspace:, user:)
    first_counts = workspace_counts(workspace)
    second_result = Lpvoz::DemoSeed.run_for_workspace!(workspace:, user:)

    assert_equal first_counts, workspace_counts(workspace)
    assert_equal first_result.fetch(:agents).values.map(&:id).sort, second_result.fetch(:agents).values.map(&:id).sort
    assert_equal 12, second_result.fetch(:contacts).size
    assert_equal 3, second_result.fetch(:campaigns).size
  end

  test "recusa senha curta" do
    error = assert_raises ArgumentError do
      Lpvoz::DemoSeed.run!(password: "curta")
    end

    assert_equal "A senha do seed precisa ter pelo menos 12 caracteres.", error.message
  end

  private
    def record_counts
      {
        workspaces: Workspace.count,
        users: User.count,
        memberships: Membership.count,
        agents: Agent.count,
        agent_versions: AgentVersion.count,
        cadences: Cadence.count,
        cadence_steps: CadenceStep.count,
        cadence_versions: CadenceVersion.count,
        contacts: Contact.count,
        campaigns: Campaign.count,
        campaign_contacts: CampaignContact.count,
        tasks: OperationTask.count
      }
    end

    def workspace_counts(workspace)
      {
        agents: workspace.agents.count,
        agent_versions: workspace.agent_versions.count,
        cadences: workspace.cadences.count,
        cadence_steps: workspace.cadence_steps.count,
        cadence_versions: workspace.cadence_versions.count,
        contacts: workspace.contacts.count,
        campaigns: workspace.campaigns.count,
        campaign_contacts: workspace.campaign_contacts.count
      }
    end
end

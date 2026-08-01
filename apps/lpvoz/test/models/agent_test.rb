require "test_helper"

class AgentTest < ActiveSupport::TestCase
  test "publica um snapshot imutável e incrementa a versão" do
    agent = agents(:draft)

    version = agent.publish!(user: users(:one))

    assert agent.reload.published?
    assert_equal 1, agent.published_version_number
    assert_equal agent.instructions, version.snapshot["instructions"]
    assert_raises ActiveRecord::ReadOnlyRecord do
      version.update!(snapshot: {})
    end
  end

  test "gera slug a partir do nome" do
    agent = workspaces(:lipepay).agents.new(
      created_by: users(:one),
      name: "Agente Óticas Salvador",
      language: "pt-BR",
      llm_model: "gpt-realtime",
      voice_name: "marin"
    )

    assert agent.valid?
    assert_equal "agente-oticas-salvador", agent.slug
  end

  test "criador precisa pertencer ao workspace" do
    agent = agents(:draft)
    agent.created_by = users(:two)

    assert_not agent.valid?
    assert agent.errors[:created_by].any?
  end
end

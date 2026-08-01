require "test_helper"

class AgentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @agent = agents(:draft)
    sign_in_as @user
  end

  test "lista somente agentes do workspace atual" do
    get agents_url

    assert_response :success
    assert_select "body", text: /Laura Qualificação/
    assert_select "body", text: /Agente Isolado/, count: 0
  end

  test "cria agente" do
    assert_difference "Agent.count", 1 do
      post agents_url, params: {
        agent: {
          name: "Nina Agendamento",
          description: "Agenda retornos autorizados.",
          channel_mode: "outbound",
          language: "pt-BR",
          provider: "openai",
          llm_model: "gpt-realtime",
          voice_name: "marin",
          instructions: "Confirme o melhor período.",
          tools_text: "agendar_retorno",
          collection_fields_text: "melhor_periodo",
          outcome_definitions_text: "agendado"
        }
      }
    end

    agent = Agent.order(:created_at).last
    assert_redirected_to agent_url(agent)
    assert_equal workspaces(:lipepay), agent.workspace
    assert_equal [ "agendar_retorno" ], agent.tools
  end

  test "publica nova versão" do
    assert_difference "AgentVersion.count", 1 do
      post publish_agent_url(@agent)
    end

    assert_redirected_to agent_url(@agent)
    assert @agent.reload.published?
  end

  test "não acessa agente de outro workspace" do
    get agent_url(agents(:other_workspace))

    assert_response :not_found
  end
end

class AnalystAgentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:two)
  end

  test "analista consulta e não cria agentes" do
    get agents_url
    assert_response :success

    get new_agent_url
    assert_redirected_to agents_url
  end
end

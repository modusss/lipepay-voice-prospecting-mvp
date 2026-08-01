require "test_helper"

class CadencesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @cadence = cadences(:qualification)
    sign_in_as @user
  end

  test "lista somente fluxos do workspace atual" do
    get flows_url

    assert_response :success
    assert_select "body", text: /Qualificação e retorno/
    assert_select "body", text: /Fluxo isolado/, count: 0
  end

  test "cria fluxo" do
    assert_difference "Cadence.count", 1 do
      post flows_url, params: {
        cadence: {
          name: "Nova cadência",
          description: "Fluxo criado pelo teste.",
          trigger_type: "manual",
          agent_id: agents(:sales).id
        }
      }
    end

    cadence = Cadence.order(:created_at).last
    assert_redirected_to flow_url(cadence)
    assert_equal workspaces(:lipepay), cadence.workspace
  end

  test "adiciona e reordena etapa" do
    assert_difference "CadenceStep.count", 1 do
      post flow_steps_url(@cadence), params: {
        cadence_step: {
          step_type: "webhook",
          name: "Notificar CRM",
          webhook_url: "https://example.test/webhooks/results"
        }
      }
    end

    step = @cadence.cadence_steps.order(:position).last
    assert_equal "https://example.test/webhooks/results", step.configuration["webhook_url"]

    post move_up_flow_step_url(@cadence, step)
    assert_redirected_to flow_url(@cadence)
    assert_equal 3, step.reload.position
  end

  test "publica fluxo" do
    assert_difference "CadenceVersion.count", 1 do
      post publish_flow_url(@cadence)
    end

    assert_redirected_to flow_url(@cadence)
    assert @cadence.reload.published?
  end

  test "não acessa fluxo de outro workspace" do
    get flow_url(cadences(:other_workspace))

    assert_response :not_found
  end
end

class AnalystCadencesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:two)
  end

  test "analista consulta e não cria fluxos" do
    get flows_url
    assert_response :success

    get new_flow_url
    assert_redirected_to flows_url
  end
end

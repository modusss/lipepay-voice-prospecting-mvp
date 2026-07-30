require "test_helper"

class DashboardControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:one)
  end

  test "exibe apenas métricas do workspace atual" do
    get dashboard_url

    assert_response :success
    assert_select "h1", "Dashboard"
    assert_select "a", text: /Retornar contato/
    assert_select "a", text: /Tarefa isolada/, count: 0
  end
end

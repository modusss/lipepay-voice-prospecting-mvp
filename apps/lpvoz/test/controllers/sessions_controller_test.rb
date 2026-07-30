require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  test "redireciona visitante para o login" do
    get root_url

    assert_redirected_to new_session_url
  end

  test "autentica usuário interno ativo" do
    sign_in_as users(:one)

    assert_redirected_to dashboard_url
    follow_redirect!
    assert_response :success
    assert_select "h1", "Dashboard"
  end

  test "recusa senha inválida" do
    sign_in_as users(:one), password: "senha-incorreta"

    assert_redirected_to new_session_url
  end

  test "recusa usuário inativo" do
    sign_in_as users(:inactive)

    assert_redirected_to new_session_url
  end

  test "encerra a sessão" do
    sign_in_as users(:one)

    delete logout_url

    assert_redirected_to new_session_url
    get dashboard_url
    assert_redirected_to new_session_url
  end
end

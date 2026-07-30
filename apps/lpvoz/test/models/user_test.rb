require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "possui acesso interno quando ativo e associado a workspace ativo" do
    assert users(:one).internal_access?
    assert_not users(:inactive).internal_access?
  end

  test "normaliza o endereço de e-mail" do
    user = User.new(
      name: "Teste",
      email_address: " TESTE@EXAMPLE.COM ",
      password: "password123!"
    )

    assert_equal "teste@example.com", user.email_address
  end
end

require "test_helper"

class ContactsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @contact = contacts(:authorized)
    sign_in_as @user
  end

  test "lista somente contatos do workspace atual" do
    get contacts_url

    assert_response :success
    assert_select "body", text: /Ana Teste/
    assert_select "body", text: /Contato isolado/, count: 0
  end

  test "cria contato" do
    assert_difference "Contact.count", 1 do
      post contacts_url, params: {
        contact: {
          name: "Contato criado",
          phone_e164: "+5571900000400",
          email: "novo@example.test",
          consent_status: "granted",
          source: "Teste"
        }
      }
    end

    assert_redirected_to contact_url(Contact.order(:created_at).last)
  end

  test "não acessa contato de outro workspace" do
    get contact_url(contacts(:other_workspace))

    assert_response :not_found
  end
end

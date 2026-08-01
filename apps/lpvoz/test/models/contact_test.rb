require "test_helper"

class ContactTest < ActiveSupport::TestCase
  test "normaliza telefone e e-mail" do
    contact = workspaces(:lipepay).contacts.new(
      created_by: users(:one),
      name: "Contato novo",
      phone_e164: "+55 (71) 90000-0300",
      email: " CONTATO@EXAMPLE.TEST "
    )

    assert contact.valid?
    assert_equal "+5571900000300", contact.phone_e164
    assert_equal "contato@example.test", contact.email
  end

  test "impede criador de outro workspace" do
    contact = contacts(:authorized)
    contact.created_by = users(:two)

    assert_not contact.valid?
    assert_includes contact.errors[:created_by], "precisa pertencer ao workspace"
  end
end

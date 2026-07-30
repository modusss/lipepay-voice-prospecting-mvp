require "test_helper"

class HomeControllerTest < ActionDispatch::IntegrationTest
  test "exibe a apresentação pública do LPvoz" do
    get about_url

    assert_response :success
    assert_select "title", "LPvoz — Operações conversacionais"
    assert_select "h1", text: /Voz, WhatsApp e automações/
  end
end

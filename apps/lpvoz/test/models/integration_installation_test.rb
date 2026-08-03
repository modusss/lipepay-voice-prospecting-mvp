require "test_helper"

class IntegrationInstallationTest < ActiveSupport::TestCase
  test "issues an encrypted signing secret and rotates it" do
    issued = IntegrationInstallations::Issuer.call(
      workspace: workspaces(:lipepay),
      created_by: users(:one),
      name: "LPÓticas Clínica",
      external_tenant_id: "clinic_tenant_1",
      callback_url: "https://clinic.example.test/api/lpvoz/events"
    )

    installation = issued.installation
    original_secret = issued.signing_secret
    assert_match(/\Alpi_[a-f0-9]{24}\z/, installation.public_id)
    assert_operator original_secret.length, :>=, 48
    assert_not_includes installation.signing_secret_ciphertext, original_secret
    assert_equal original_secret, installation.signing_secret

    rotated_secret = installation.rotate_signing_secret!

    assert_not_equal original_secret, rotated_secret
    assert_equal rotated_secret, installation.reload.signing_secret
  end
end

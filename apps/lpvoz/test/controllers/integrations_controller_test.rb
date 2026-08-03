require "test_helper"

class IntegrationsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    sign_in_as users(:one)
  end

  test "issues an installation and reveals its secret only in the creation response" do
    assert_difference "IntegrationInstallation.count", 1 do
      post integrations_url, params: {
        integration_installation: {
          name: "LPÓticas Clínica",
          external_tenant_id: "clinic_ui_tenant",
          callback_url: "https://clinic.example.test/api/lpvoz/events"
        }
      }
    end

    assert_response :created
    installation = IntegrationInstallation.order(:created_at).last
    assert_select "code", text: installation.signing_secret

    get integration_url(installation)
    assert_response :success
    assert_select "code", text: installation.signing_secret, count: 0
  end

  test "rotates a secret and can revoke the installation" do
    installation = issue_installation("rotate_ui_tenant")
    original_ciphertext = installation.signing_secret_ciphertext

    post rotate_secret_integration_url(installation)

    assert_response :success
    assert_not_equal original_ciphertext, installation.reload.signing_secret_ciphertext

    post revoke_integration_url(installation)
    assert_redirected_to integration_url(installation)
    assert installation.reload.revoked?
  end

  test "requeues a failed callback manually" do
    installation = issue_installation("redelivery_ui_tenant")
    delivery = installation.integration_deliveries.create!(
      workspace: installation.workspace,
      event_id: "evt_manual_redelivery",
      event_type: "call.outcome_ready",
      destination_url: installation.callback_url,
      payload: { event_id: "evt_manual_redelivery" },
      status: :failed,
      attempts: 2,
      last_error: "HTTP 503"
    )
    clear_enqueued_jobs

    assert_enqueued_with(job: IntegrationDeliveryJob, args: [ delivery.id ]) do
      post redeliver_integration_delivery_url(installation, delivery)
    end

    assert_redirected_to integration_url(installation)
    assert delivery.reload.pending?
    assert_nil delivery.next_attempt_at
  end

  private
    def issue_installation(external_tenant_id)
      IntegrationInstallations::Issuer.call(
        workspace: workspaces(:lipepay),
        created_by: users(:one),
        name: "LPÓticas Clínica",
        external_tenant_id:,
        callback_url: "https://clinic.example.test/api/lpvoz/events"
      ).installation
    end
end

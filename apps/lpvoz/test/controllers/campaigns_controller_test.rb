require "test_helper"

class CampaignsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @campaign = campaigns(:pilot)
    sign_in_as @user
  end

  test "lista somente campanhas do workspace atual" do
    get campaigns_url

    assert_response :success
    assert_select "body", text: /Piloto de qualificação/
    assert_select "body", text: /Campanha isolada/, count: 0
  end

  test "cria campanha com contatos do workspace" do
    assert_difference "Campaign.count", 1 do
      assert_difference "CampaignContact.count", 1 do
        post campaigns_url, params: {
          campaign: {
            name: "Nova campanha",
            status: "draft",
            channel_mode: "voice",
            timezone: "America/Bahia",
            agent_id: agents(:sales).id,
            cadence_id: cadences(:qualification).id,
            contact_ids: [ contacts(:pending).id ]
          }
        }
      end
    end

    campaign = Campaign.order(:created_at).last
    assert_redirected_to campaign_url(campaign)
    assert_equal [ contacts(:pending) ], campaign.contacts
  end

  test "não acessa campanha de outro workspace" do
    get campaign_url(campaigns(:other_workspace))

    assert_response :not_found
  end
end

require "test_helper"

class CampaignTest < ActiveSupport::TestCase
  test "campanha ativa exige agente e fluxo publicados" do
    campaign = campaigns(:pilot)
    campaign.agent = agents(:draft)
    campaign.status = :active

    assert_not campaign.valid?
    assert_includes campaign.errors[:agent], "precisa estar publicado"
    assert_includes campaign.errors[:cadence], "precisa estar publicado"
  end

  test "impede associações de outro workspace" do
    campaign = campaigns(:pilot)
    campaign.agent = agents(:other_workspace)

    assert_not campaign.valid?
    assert_includes campaign.errors[:agent], "precisa pertencer ao workspace"
  end
end

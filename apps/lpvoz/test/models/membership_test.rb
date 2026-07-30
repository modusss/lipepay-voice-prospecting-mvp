require "test_helper"

class MembershipTest < ActiveSupport::TestCase
  test "não duplica usuário no mesmo workspace" do
    duplicate = Membership.new(
      user: users(:one),
      workspace: workspaces(:lipepay),
      role: :operator
    )

    assert_not duplicate.valid?
  end
end

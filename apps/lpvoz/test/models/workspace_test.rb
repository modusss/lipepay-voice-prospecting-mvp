require "test_helper"

class WorkspaceTest < ActiveSupport::TestCase
  test "exige slug válido e único" do
    workspace = Workspace.new(name: "Inválido", slug: "Slug Inválido")

    assert_not workspace.valid?
    assert workspace.errors[:slug].any?
  end
end

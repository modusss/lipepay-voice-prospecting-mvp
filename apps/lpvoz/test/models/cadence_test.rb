require "test_helper"

class CadenceTest < ActiveSupport::TestCase
  test "publica fluxo com snapshot das etapas e do agente" do
    cadence = cadences(:qualification)

    version = cadence.publish!(user: users(:one))

    assert cadence.reload.published?
    assert_equal 1, cadence.published_version_number
    assert_equal agents(:sales).id, version.snapshot["agent_id"]
    assert_equal 3, version.snapshot["steps"].size
    assert_equal %w[phone_call wait whatsapp_message], version.snapshot["steps"].map { |step| step["step_type"] }
  end

  test "não publica ligação com agente em rascunho" do
    cadence = cadences(:qualification)
    cadence.update!(agent: agents(:draft))

    error = assert_raises ActiveRecord::RecordInvalid do
      cadence.publish!(user: users(:one))
    end

    assert_includes error.record.errors[:agent], "precisa estar publicado quando o fluxo possui ligação"
  end

  test "reordena etapas sem duplicar posições" do
    step = cadence_steps(:message)

    step.move_up!

    assert_equal 2, step.reload.position
    assert_equal 3, cadence_steps(:wait).reload.position
  end
end

require "test_helper"

class VoiceOperationsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @user = users(:one)
    @workspace = workspaces(:lipepay)
    @contact = contacts(:authorized)
    @agent_version = agent_versions(:sales_v1)
    sign_in_as @user
  end

  test "creates and enqueues one individual voice operation" do
    assert_enqueued_with(job: StartVoiceOperationJob) do
      assert_difference "VoiceOperation.count", 1 do
        post voice_operations_url, params: operation_params
      end
    end

    operation = VoiceOperation.order(:created_at).last
    assert_redirected_to voice_operation_url(operation)
    assert_equal @workspace, operation.workspace
    assert_equal @agent_version, operation.agent_version
    assert_equal @contact.phone_e164, operation.phone_e164
  end

  test "does not enqueue a duplicate form submission" do
    post voice_operations_url, params: operation_params

    assert_no_enqueued_jobs do
      assert_no_difference "VoiceOperation.count" do
        post voice_operations_url, params: operation_params
      end
    end
  end

  test "lists only operations from the current workspace" do
    create_operation

    get voice_operations_url

    assert_response :success
    assert_select "body", text: /appointment_controller_test/
  end

  test "records a reviewed outcome" do
    operation = create_operation
    attempt = CallAttempt.create_for_operation!(operation, provider: "fake")
    operation.transition_to!(:dispatching)
    operation.transition_to!(:awaiting_outcome)

    post outcome_voice_operation_url(operation), params: {
      call_outcome: {
        call_attempt_id: attempt.id,
        classification: "confirmed",
        identity_status: "confirmed",
        summary: "Comparecimento confirmado.",
        needs_review: "0",
        next_action: "end"
      }
    }

    assert_redirected_to voice_operation_url(operation)
    assert operation.reload.completed?
    assert_equal "confirmed", operation.call_outcome.classification
  end

  test "cancels an actionable operation" do
    operation = create_operation

    post cancel_voice_operation_url(operation)

    assert_redirected_to voice_operation_url(operation)
    assert operation.reload.canceled?
  end

  private
    def operation_params
      {
        voice_operation: {
          contact_id: @contact.id,
          agent_version_id: @agent_version.id,
          external_reference: "appointment_controller_test",
          idempotency_key: "voice-operation-controller-test",
          purpose: "appointment_confirmation"
        }
      }
    end

    def create_operation
      VoiceOperations::Creator.call(
        workspace: @workspace,
        agent_version: @agent_version,
        idempotency_key: "controller-direct-operation",
        attributes: {
          external_reference: "appointment_controller_test",
          purpose: "appointment_confirmation",
          phone_e164: @contact.phone_e164,
          contact: @contact,
          contact_snapshot: { display_name: @contact.name }
        }
      ).operation
    end
end

class AnalystVoiceOperationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:two)
  end

  test "allows read access and blocks creation" do
    get voice_operations_url
    assert_response :success

    get new_voice_operation_url
    assert_redirected_to voice_operations_url
  end
end

require "test_helper"

class CallEvents::IngestorTest < ActiveSupport::TestCase
  setup do
    @workspace = workspaces(:lipepay)
    @operation = VoiceOperations::Creator.call(
      workspace: @workspace,
      agent_version: agent_versions(:sales_v1),
      idempotency_key: "event-ingestor-test",
      attributes: {
        external_reference: "appointment_event_ingestor",
        purpose: "appointment_confirmation",
        phone_e164: contacts(:authorized).phone_e164,
        contact: contacts(:authorized)
      }
    ).operation
    @attempt = CallAttempt.create_for_operation!(@operation, provider: "fake")
  end

  test "deduplicates a provider event and applies it once" do
    payload = event_payload(event_id: "evt-ringing-1", event_type: "call.ringing")

    first = ingest(payload)
    second = ingest(payload)

    assert first.created?
    assert_not second.created?
    assert_equal first.event, second.event
    assert_equal 1, CallEvent.where(workspace: @workspace, event_id: "evt-ringing-1").count
    assert @attempt.reload.ringing?
    assert @operation.reload.in_progress?
  end

  test "persists an out of order event without regressing state" do
    ingest(event_payload(event_id: "evt-completed-1", event_type: "call.completed", occurred_at: Time.current))
    ingest(event_payload(event_id: "evt-ringing-late", event_type: "call.ringing", occurred_at: 1.minute.ago))

    assert @attempt.reload.completed?
    assert @operation.reload.awaiting_outcome?
    assert_equal 2, @operation.call_events.processed.count
  end

  test "records a normalized failure" do
    ingest(
      event_payload(
        event_id: "evt-failed-1",
        event_type: "call.failed",
        data: { failure_code: "provider_unavailable", failure_reason: "Gateway indisponível" }
      )
    )

    @attempt.reload
    assert @attempt.failed?
    assert_equal "provider_unavailable", @attempt.failure_code
    assert_equal "Gateway indisponível", @attempt.failure_reason
  end

  test "records a provider cost once from a signed event" do
    payload = event_payload(
      event_id: "evt-cost-1",
      event_type: "call.completed",
      data: {
        duration_seconds: 52,
        cost: {
          amount: "0.82",
          currency: "BRL",
          kind: "voice_minutes",
          quantity: "0.8667",
          unit: "minute",
          provider: "openai"
        }
      }
    )

    assert_difference "CostEntry.count", 1 do
      ingest(payload)
      ingest(payload)
    end

    cost = @attempt.cost_entries.sole
    assert_equal 0.82, cost.amount.to_f
    assert_equal "BRL", cost.currency
    assert_equal "evt-cost-1", cost.call_event.event_id
  end

  test "turns a structured voice agent tool event into a business outcome" do
    payload = event_payload(
      event_id: "evt-outcome-tool-1",
      event_type: "call.outcome_submitted",
      data: {
        classification: "reschedule_requested",
        identity_status: "confirmed",
        summary: "Paciente solicitou outro horário.",
        collected_data: { preferred_period: "morning" },
        confidence: 0.91,
        needs_review: false,
        next_action: "human_handoff"
      }
    )

    ingest(payload)

    outcome = @operation.reload.call_outcome
    assert_equal "reschedule_requested", outcome.classification
    assert_equal "human_handoff", outcome.next_action
    assert @operation.completed?
    assert @operation.call_events.find_by!(event_id: "evt-outcome-tool-1").processed?
  end

  private
    def ingest(payload)
      CallEvents::Ingestor.call(workspace: @workspace, payload:, signature_validated: true)
    end

    def event_payload(event_id:, event_type:, occurred_at: Time.current, data: {})
      {
        event_id:,
        event_type:,
        occurred_at: occurred_at.iso8601(6),
        operation_id: @operation.public_id,
        attempt_id: @attempt.public_id,
        source: "fake_gateway",
        data:
      }
    end
end

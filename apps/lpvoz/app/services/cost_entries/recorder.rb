module CostEntries
  class Recorder
    def self.from_call_event(event)
      attributes = event.payload.dig("data", "cost")
      return unless attributes.is_a?(Hash) && event.call_attempt

      event.create_cost_entry!(
        workspace: event.workspace,
        voice_operation: event.voice_operation,
        call_attempt: event.call_attempt,
        provider: attributes.fetch("provider", event.call_attempt.provider),
        kind: attributes.fetch("kind"),
        amount: attributes.fetch("amount"),
        currency: attributes.fetch("currency", "BRL"),
        quantity: attributes.fetch("quantity", 1),
        unit: attributes.fetch("unit", "operation"),
        occurred_at: event.occurred_at,
        metadata: { source_event_id: event.event_id }
      )
    rescue ActiveRecord::RecordNotUnique
      event.reload.cost_entry
    end
  end
end

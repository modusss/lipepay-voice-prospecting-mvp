module CadenceRuntime
  class Canceler
    def self.call(operation:, reason:)
      operation.cadence_actions.pending_execution.update_all(
        status: "cancelled",
        last_error: reason,
        updated_at: Time.current
      )
      operation.cancel! unless operation.terminal?
      operation
    end
  end
end

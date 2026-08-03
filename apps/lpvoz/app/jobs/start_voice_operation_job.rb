class StartVoiceOperationJob < ApplicationJob
  queue_as :default

  def perform(voice_operation_id)
    operation = VoiceOperation.find(voice_operation_id)
    return if operation.terminal?

    VoiceOperations::Dispatcher.call(operation:)
  end
end

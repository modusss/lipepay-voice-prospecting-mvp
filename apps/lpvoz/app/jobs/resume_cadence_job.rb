class ResumeCadenceJob < ApplicationJob
  queue_as :default

  def perform(cadence_action_id)
    action = CadenceAction.find(cadence_action_id)
    CadenceRuntime::Advancer.resume(action)
  end
end

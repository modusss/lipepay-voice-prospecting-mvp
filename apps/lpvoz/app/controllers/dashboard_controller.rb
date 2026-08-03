class DashboardController < ApplicationController
  def show
    voice_operations = current_workspace.voice_operations
    call_events = current_workspace.call_events
    @voice_funnel = {
      operations: voice_operations.count,
      attempts: current_workspace.call_attempts.count,
      ringing: call_events.where(event_type: "call.ringing").distinct.count(:voice_operation_id),
      answered: call_events.where(event_type: [ "call.answered", "call.in_progress" ]).distinct.count(:voice_operation_id),
      outcomes: current_workspace.call_outcomes.count,
      fallbacks: current_workspace.integration_deliveries.where(event_type: "follow_up.requested").count
    }
    @total_voice_cost = current_workspace.cost_entries.sum(:amount)
    @outcome_counts = current_workspace.call_outcomes.group(:classification).count
    @recent_voice_operations = voice_operations.includes(:call_outcome, :call_attempts).recent_first.limit(6)

    tasks = current_workspace.operation_tasks
    @task_counts = tasks.group(:status).count
    @open_tasks = tasks.actionable.count
    @recent_tasks = tasks.includes(:assignee).recent_first.limit(6)
    @upcoming_tasks = tasks
      .where(status: "scheduled")
      .where(scheduled_at: Time.current..)
      .includes(:assignee)
      .order(:scheduled_at)
      .limit(5)
  end
end

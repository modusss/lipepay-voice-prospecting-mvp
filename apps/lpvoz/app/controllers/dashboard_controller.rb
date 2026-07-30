class DashboardController < ApplicationController
  def show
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

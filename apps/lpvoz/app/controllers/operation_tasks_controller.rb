class OperationTasksController < ApplicationController
  before_action :set_operation_task, only: %i[show edit update destroy start complete cancel reopen]
  before_action :require_task_management, except: %i[index show]

  def index
    scope = current_workspace.operation_tasks.includes(:assignee, :created_by)
    scope = scope.where(status: params[:status]) if OperationTask.statuses.key?(params[:status])
    scope = scope.where(priority: params[:priority]) if OperationTask.priorities.key?(params[:priority])
    scope = scope.search(params[:query]) if params[:query].present?

    @operation_tasks = scope.recent_first.limit(100)
    @status_counts = current_workspace.operation_tasks.group(:status).count
  end

  def show
  end

  def new
    @operation_task = current_workspace.operation_tasks.new(
      priority: :normal,
      task_type: :manual,
      status: :pending
    )
    load_assignees
  end

  def create
    @operation_task = current_workspace.operation_tasks.new(operation_task_params)
    @operation_task.created_by = current_user

    if @operation_task.save
      redirect_to task_path(@operation_task), notice: "Tarefa criada com sucesso."
    else
      load_assignees
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    load_assignees
  end

  def update
    if @operation_task.update(operation_task_params)
      redirect_to task_path(@operation_task), notice: "Tarefa atualizada."
    else
      load_assignees
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @operation_task.destroy!
    redirect_to tasks_path, notice: "Tarefa removida.", status: :see_other
  end

  def start
    transition_task(:start!, "Tarefa iniciada.")
  end

  def complete
    transition_task(:complete!, "Tarefa concluída.")
  end

  def cancel
    transition_task(:cancel!, "Tarefa cancelada.")
  end

  def reopen
    transition_task(:reopen!, "Tarefa reaberta.")
  end

  private
    def set_operation_task
      @operation_task = current_workspace.operation_tasks.find(params[:id])
    end

    def operation_task_params
      params.require(:operation_task).permit(
        :title,
        :description,
        :task_type,
        :status,
        :priority,
        :assignee_id,
        :scheduled_at,
        :due_at
      )
    end

    def load_assignees
      @assignees = current_workspace.users.active.order(:name)
    end

    def require_task_management
      return if can_manage_tasks?

      redirect_to tasks_path, alert: "Seu perfil possui acesso somente para consulta."
    end

    def transition_task(method, message)
      @operation_task.public_send(method)
      redirect_to task_path(@operation_task), notice: message, status: :see_other
    rescue ArgumentError, ActiveRecord::RecordInvalid => error
      redirect_to task_path(@operation_task), alert: error.message, status: :see_other
    end
end

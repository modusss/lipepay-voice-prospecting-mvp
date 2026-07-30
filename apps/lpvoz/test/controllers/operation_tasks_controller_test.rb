require "test_helper"

class OperationTasksControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @task = operation_tasks(:pending)
    sign_in_as @user
  end

  test "lista tarefas do workspace atual" do
    get tasks_url

    assert_response :success
    assert_select "td", text: /Retornar contato/
    assert_select "td", text: /Tarefa isolada/, count: 0
  end

  test "filtra tarefas por status" do
    get tasks_url, params: { status: "scheduled" }

    assert_response :success
    assert_select "td", text: /Enviar confirmação/
    assert_select "td", text: /Retornar contato/, count: 0
  end

  test "cria tarefa" do
    assert_difference "OperationTask.count", 1 do
      post tasks_url, params: {
        operation_task: {
          title: "Revisar resultado",
          description: "Validar o retorno da operação.",
          task_type: "manual",
          status: "pending",
          priority: "normal",
          assignee_id: @user.id
        }
      }
    end

    task = OperationTask.order(:created_at).last
    assert_redirected_to task_url(task)
    assert_equal workspaces(:lipepay), task.workspace
    assert_equal @user, task.created_by
  end

  test "não permite atribuir usuário de outro workspace" do
    assert_no_difference "OperationTask.count" do
      post tasks_url, params: {
        operation_task: {
          title: "Atribuição inválida",
          task_type: "manual",
          status: "pending",
          priority: "normal",
          assignee_id: users(:two).id
        }
      }
    end

    assert_response :unprocessable_entity
  end

  test "atualiza tarefa" do
    patch task_url(@task), params: {
      operation_task: {
        title: "Retornar contato atualizado",
        task_type: @task.task_type,
        status: @task.status,
        priority: "urgent",
        assignee_id: @user.id
      }
    }

    assert_redirected_to task_url(@task)
    assert_equal "urgent", @task.reload.priority
  end

  test "inicia e conclui tarefa" do
    post start_task_url(@task)
    assert_redirected_to task_url(@task)
    assert @task.reload.in_progress?

    post complete_task_url(@task)
    assert_redirected_to task_url(@task)
    assert @task.reload.completed?
    assert_not_nil @task.completed_at
  end

  test "remove tarefa" do
    assert_difference "OperationTask.count", -1 do
      delete task_url(@task)
    end

    assert_redirected_to tasks_url
  end

  test "não acessa tarefa de outro workspace" do
    get task_url(operation_tasks(:other_workspace))

    assert_response :not_found
  end
end

class AnalystOperationTasksControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:two)
  end

  test "analista consulta tarefas do próprio workspace" do
    get tasks_url

    assert_response :success
    assert_select "td", text: /Tarefa isolada/
    assert_select "td", text: /Retornar contato/, count: 0
  end

  test "analista não cria tarefas" do
    get new_task_url

    assert_redirected_to tasks_url
  end
end

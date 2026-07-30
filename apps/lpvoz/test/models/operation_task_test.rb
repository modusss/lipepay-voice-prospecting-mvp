require "test_helper"

class OperationTaskTest < ActiveSupport::TestCase
  test "executa transições operacionais válidas" do
    task = operation_tasks(:pending)

    task.start!
    assert task.in_progress?
    assert_not_nil task.started_at

    task.complete!
    assert task.completed?
    assert_not_nil task.completed_at
  end

  test "recusa transição inválida" do
    task = operation_tasks(:pending)

    assert_raises ArgumentError do
      task.complete!
    end
  end

  test "responsável precisa pertencer ao workspace" do
    task = operation_tasks(:pending)
    task.assignee = users(:two)

    assert_not task.valid?
    assert task.errors[:assignee].any?
  end

  test "tarefa agendada exige data" do
    task = operation_tasks(:pending)
    task.status = :scheduled
    task.scheduled_at = nil

    assert_not task.valid?
    assert task.errors[:scheduled_at].any?
  end
end

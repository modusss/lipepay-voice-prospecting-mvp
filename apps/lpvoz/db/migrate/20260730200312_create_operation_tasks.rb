class CreateOperationTasks < ActiveRecord::Migration[8.0]
  def change
    create_table :operation_tasks do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.references :assignee, null: true, foreign_key: { to_table: :users }
      t.string :title, null: false
      t.text :description
      t.string :task_type, null: false, default: "manual"
      t.string :status, null: false, default: "pending"
      t.string :priority, null: false, default: "normal"
      t.datetime :scheduled_at
      t.datetime :due_at
      t.datetime :started_at
      t.datetime :completed_at
      t.jsonb :metadata, null: false, default: {}

      t.timestamps
    end

    add_index :operation_tasks, [ :workspace_id, :status ]
    add_index :operation_tasks, [ :workspace_id, :priority ]
    add_index :operation_tasks, [ :workspace_id, :scheduled_at ]
  end
end

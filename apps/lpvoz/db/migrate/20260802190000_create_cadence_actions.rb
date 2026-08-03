class CreateCadenceActions < ActiveRecord::Migration[8.0]
  def change
    create_table :cadence_actions do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :voice_operation, null: false, foreign_key: true
      t.string :public_id, null: false
      t.string :action_type, null: false
      t.string :status, null: false, default: "pending"
      t.integer :step_position, null: false
      t.datetime :scheduled_for
      t.datetime :completed_at
      t.jsonb :payload, null: false, default: {}
      t.text :last_error
      t.timestamps
    end

    add_index :cadence_actions, :public_id, unique: true
    add_index :cadence_actions, [ :voice_operation_id, :step_position ], unique: true
    add_index :cadence_actions, [ :workspace_id, :status, :scheduled_for ]
  end
end

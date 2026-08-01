class CreateCadencesAndSteps < ActiveRecord::Migration[8.0]
  def change
    create_table :cadences do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.references :agent, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.text :description
      t.string :status, null: false, default: "draft"
      t.string :trigger_type, null: false, default: "manual"
      t.integer :published_version_number
      t.datetime :published_at

      t.timestamps
    end

    add_index :cadences, [ :workspace_id, :slug ], unique: true
    add_index :cadences, [ :workspace_id, :status ]

    create_table :cadence_steps do |t|
      t.references :cadence, null: false, foreign_key: true
      t.references :workspace, null: false, foreign_key: true
      t.string :name, null: false
      t.text :description
      t.string :step_type, null: false
      t.integer :position, null: false
      t.jsonb :configuration, null: false, default: {}

      t.timestamps
    end

    add_index :cadence_steps, [ :cadence_id, :position ], unique: true
    add_index :cadence_steps, [ :workspace_id, :step_type ]

    create_table :cadence_versions do |t|
      t.references :cadence, null: false, foreign_key: true
      t.references :workspace, null: false, foreign_key: true
      t.references :published_by, null: false, foreign_key: { to_table: :users }
      t.integer :version_number, null: false
      t.jsonb :snapshot, null: false, default: {}
      t.datetime :published_at, null: false

      t.timestamps
    end

    add_index :cadence_versions, [ :cadence_id, :version_number ], unique: true
    add_index :cadence_versions, [ :workspace_id, :published_at ]
  end
end

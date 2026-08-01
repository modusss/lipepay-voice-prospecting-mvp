class CreateAgentsAndAgentVersions < ActiveRecord::Migration[8.0]
  def change
    create_table :agents do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.string :name, null: false
      t.string :slug, null: false
      t.text :description
      t.string :status, null: false, default: "draft"
      t.string :channel_mode, null: false, default: "outbound"
      t.string :language, null: false, default: "pt-BR"
      t.string :provider, null: false, default: "openai"
      t.string :model_name, null: false, default: "gpt-realtime"
      t.string :voice_name, null: false, default: "marin"
      t.text :instructions
      t.text :initial_message
      t.text :script
      t.text :knowledge_base
      t.jsonb :tools, null: false, default: []
      t.jsonb :collection_fields, null: false, default: []
      t.jsonb :outcome_definitions, null: false, default: []
      t.jsonb :settings, null: false, default: {}
      t.integer :published_version_number
      t.datetime :published_at

      t.timestamps
    end

    add_index :agents, [ :workspace_id, :slug ], unique: true
    add_index :agents, [ :workspace_id, :status ]

    create_table :agent_versions do |t|
      t.references :agent, null: false, foreign_key: true
      t.references :workspace, null: false, foreign_key: true
      t.references :published_by, null: false, foreign_key: { to_table: :users }
      t.integer :version_number, null: false
      t.jsonb :snapshot, null: false, default: {}
      t.datetime :published_at, null: false

      t.timestamps
    end

    add_index :agent_versions, [ :agent_id, :version_number ], unique: true
    add_index :agent_versions, [ :workspace_id, :published_at ]
  end
end

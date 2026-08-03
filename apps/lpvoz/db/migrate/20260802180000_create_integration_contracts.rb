class CreateIntegrationContracts < ActiveRecord::Migration[8.0]
  def change
    create_table :integration_installations do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :created_by, null: true, foreign_key: { to_table: :users }
      t.string :public_id, null: false
      t.string :name, null: false
      t.string :external_tenant_id, null: false
      t.string :status, null: false, default: "active"
      t.string :callback_url, null: false
      t.text :signing_secret_ciphertext, null: false
      t.string :contract_version, null: false, default: "2026-08-01"
      t.jsonb :allowed_purposes, null: false, default: []
      t.datetime :last_secret_rotated_at, null: false
      t.timestamps
    end

    add_index :integration_installations, :public_id, unique: true
    add_index :integration_installations, [ :workspace_id, :external_tenant_id ], unique: true, name: "index_integrations_on_external_tenant"

    add_reference :voice_operations, :integration_installation, null: true, foreign_key: true

    create_table :integration_deliveries do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :integration_installation, null: false, foreign_key: true
      t.references :voice_operation, null: true, foreign_key: true
      t.string :public_id, null: false
      t.string :event_id, null: false
      t.string :event_type, null: false
      t.string :destination_url, null: false
      t.jsonb :payload, null: false, default: {}
      t.string :status, null: false, default: "pending"
      t.integer :attempts, null: false, default: 0
      t.datetime :next_attempt_at
      t.integer :response_status
      t.text :response_body_excerpt
      t.text :last_error
      t.datetime :delivered_at
      t.timestamps
    end

    add_index :integration_deliveries, :public_id, unique: true
    add_index :integration_deliveries, [ :integration_installation_id, :event_id ], unique: true, name: "index_integration_deliveries_on_event"
    add_index :integration_deliveries, [ :status, :next_attempt_at ]

    create_table :audit_events do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :actor, polymorphic: true, null: true
      t.references :target, polymorphic: true, null: true
      t.string :action, null: false
      t.string :correlation_id
      t.jsonb :data, null: false, default: {}
      t.timestamps
    end

    add_index :audit_events, [ :workspace_id, :action, :created_at ]
    add_index :audit_events, [ :workspace_id, :correlation_id ]
  end
end

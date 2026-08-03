class CreateDurableVoiceOperations < ActiveRecord::Migration[8.0]
  def change
    create_table :voice_operations do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :contact, null: true, foreign_key: true
      t.references :agent_version, null: false, foreign_key: true
      t.references :cadence_version, null: true, foreign_key: true
      t.string :public_id, null: false
      t.string :external_reference, null: false
      t.string :idempotency_key, null: false
      t.string :request_fingerprint, null: false
      t.string :purpose, null: false
      t.string :status, null: false, default: "accepted"
      t.string :phone_e164, null: false
      t.jsonb :contact_snapshot, null: false, default: {}
      t.jsonb :context_snapshot, null: false, default: {}
      t.jsonb :metadata, null: false, default: {}
      t.integer :current_step_position, null: false, default: 0
      t.datetime :scheduled_for
      t.datetime :requested_at, null: false
      t.datetime :started_at
      t.datetime :completed_at
      t.datetime :canceled_at
      t.timestamps
    end

    add_index :voice_operations, :public_id, unique: true
    add_index :voice_operations, [ :workspace_id, :idempotency_key ], unique: true
    add_index :voice_operations, [ :workspace_id, :external_reference, :purpose ], name: "index_voice_operations_on_external_reference"
    add_index :voice_operations, [ :workspace_id, :status, :scheduled_for ]

    create_table :call_attempts do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :voice_operation, null: false, foreign_key: true
      t.string :public_id, null: false
      t.integer :attempt_number, null: false
      t.string :provider, null: false
      t.string :status, null: false, default: "created"
      t.string :external_call_id
      t.string :gateway_request_id, null: false
      t.datetime :dispatched_at
      t.datetime :queued_at
      t.datetime :ringing_at
      t.datetime :answered_at
      t.datetime :ended_at
      t.integer :duration_seconds
      t.integer :answered_duration_seconds
      t.string :failure_code
      t.text :failure_reason
      t.jsonb :metadata, null: false, default: {}
      t.timestamps
    end

    add_index :call_attempts, :public_id, unique: true
    add_index :call_attempts, [ :voice_operation_id, :attempt_number ], unique: true
    add_index :call_attempts, [ :workspace_id, :gateway_request_id ], unique: true
    add_index :call_attempts, [ :workspace_id, :provider, :external_call_id ], unique: true, where: "external_call_id IS NOT NULL", name: "index_call_attempts_on_provider_external_id"

    create_table :call_events do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :voice_operation, null: false, foreign_key: true
      t.references :call_attempt, null: true, foreign_key: true
      t.string :event_id, null: false
      t.string :event_type, null: false
      t.string :source, null: false
      t.datetime :occurred_at, null: false
      t.datetime :received_at, null: false
      t.jsonb :payload, null: false, default: {}
      t.boolean :signature_validated, null: false, default: false
      t.string :processing_status, null: false, default: "pending"
      t.datetime :processed_at
      t.text :processing_error
      t.timestamps
    end

    add_index :call_events, [ :workspace_id, :event_id ], unique: true
    add_index :call_events, [ :voice_operation_id, :occurred_at ]
    add_index :call_events, [ :call_attempt_id, :occurred_at ]

    create_table :call_outcomes do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :voice_operation, null: false, foreign_key: true, index: { unique: true }
      t.references :call_attempt, null: true, foreign_key: true
      t.string :classification, null: false
      t.string :identity_status, null: false, default: "not_determined"
      t.text :summary
      t.jsonb :collected_data, null: false, default: {}
      t.decimal :confidence, precision: 5, scale: 4
      t.boolean :needs_review, null: false, default: false
      t.string :next_action
      t.datetime :recorded_at, null: false
      t.timestamps
    end

    create_table :cost_entries do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :voice_operation, null: false, foreign_key: true
      t.references :call_attempt, null: true, foreign_key: true
      t.string :provider, null: false
      t.string :kind, null: false
      t.decimal :amount, precision: 14, scale: 6, null: false
      t.string :currency, null: false, default: "BRL"
      t.decimal :quantity, precision: 14, scale: 6, null: false, default: 1
      t.string :unit, null: false, default: "operation"
      t.datetime :occurred_at, null: false
      t.jsonb :metadata, null: false, default: {}
      t.timestamps
    end

    add_index :cost_entries, [ :voice_operation_id, :occurred_at ]

    create_table :suppression_entries do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :contact, null: true, foreign_key: true
      t.references :created_by, null: true, foreign_key: { to_table: :users }
      t.string :phone_e164, null: false
      t.string :channel, null: false
      t.string :purpose
      t.string :source, null: false
      t.text :reason
      t.datetime :starts_at, null: false
      t.datetime :ends_at
      t.timestamps
    end

    add_index :suppression_entries, [ :workspace_id, :phone_e164, :channel, :purpose ], name: "index_suppressions_on_eligibility"
    add_index :suppression_entries, [ :workspace_id, :ends_at ]
  end
end

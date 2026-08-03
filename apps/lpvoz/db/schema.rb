# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.0].define(version: 2026_08_02_210000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "agent_versions", force: :cascade do |t|
    t.bigint "agent_id", null: false
    t.bigint "workspace_id", null: false
    t.bigint "published_by_id", null: false
    t.integer "version_number", null: false
    t.jsonb "snapshot", default: {}, null: false
    t.datetime "published_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["agent_id", "version_number"], name: "index_agent_versions_on_agent_id_and_version_number", unique: true
    t.index ["agent_id"], name: "index_agent_versions_on_agent_id"
    t.index ["published_by_id"], name: "index_agent_versions_on_published_by_id"
    t.index ["workspace_id", "published_at"], name: "index_agent_versions_on_workspace_id_and_published_at"
    t.index ["workspace_id"], name: "index_agent_versions_on_workspace_id"
  end

  create_table "agents", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "created_by_id", null: false
    t.string "name", null: false
    t.string "slug", null: false
    t.text "description"
    t.string "status", default: "draft", null: false
    t.string "channel_mode", default: "outbound", null: false
    t.string "language", default: "pt-BR", null: false
    t.string "provider", default: "openai", null: false
    t.string "llm_model", default: "gpt-realtime", null: false
    t.string "voice_name", default: "marin", null: false
    t.text "instructions"
    t.text "initial_message"
    t.text "script"
    t.text "knowledge_base"
    t.jsonb "tools", default: [], null: false
    t.jsonb "collection_fields", default: [], null: false
    t.jsonb "outcome_definitions", default: [], null: false
    t.jsonb "settings", default: {}, null: false
    t.integer "published_version_number"
    t.datetime "published_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_agents_on_created_by_id"
    t.index ["workspace_id", "slug"], name: "index_agents_on_workspace_id_and_slug", unique: true
    t.index ["workspace_id", "status"], name: "index_agents_on_workspace_id_and_status"
    t.index ["workspace_id"], name: "index_agents_on_workspace_id"
  end

  create_table "audit_events", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.string "actor_type"
    t.bigint "actor_id"
    t.string "target_type"
    t.bigint "target_id"
    t.string "action", null: false
    t.string "correlation_id"
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["actor_type", "actor_id"], name: "index_audit_events_on_actor"
    t.index ["target_type", "target_id"], name: "index_audit_events_on_target"
    t.index ["workspace_id", "action", "created_at"], name: "index_audit_events_on_workspace_id_and_action_and_created_at"
    t.index ["workspace_id", "correlation_id"], name: "index_audit_events_on_workspace_id_and_correlation_id"
    t.index ["workspace_id"], name: "index_audit_events_on_workspace_id"
  end

  create_table "cadence_actions", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "voice_operation_id", null: false
    t.string "public_id", null: false
    t.string "action_type", null: false
    t.string "status", default: "pending", null: false
    t.integer "step_position", null: false
    t.datetime "scheduled_for"
    t.datetime "completed_at"
    t.jsonb "payload", default: {}, null: false
    t.text "last_error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["public_id"], name: "index_cadence_actions_on_public_id", unique: true
    t.index ["voice_operation_id", "step_position"], name: "index_cadence_actions_on_voice_operation_id_and_step_position", unique: true
    t.index ["voice_operation_id"], name: "index_cadence_actions_on_voice_operation_id"
    t.index ["workspace_id", "status", "scheduled_for"], name: "idx_on_workspace_id_status_scheduled_for_2fae579696"
    t.index ["workspace_id"], name: "index_cadence_actions_on_workspace_id"
  end

  create_table "cadence_steps", force: :cascade do |t|
    t.bigint "cadence_id", null: false
    t.bigint "workspace_id", null: false
    t.string "name", null: false
    t.text "description"
    t.string "step_type", null: false
    t.integer "position", null: false
    t.jsonb "configuration", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["cadence_id", "position"], name: "index_cadence_steps_on_cadence_id_and_position", unique: true
    t.index ["cadence_id"], name: "index_cadence_steps_on_cadence_id"
    t.index ["workspace_id", "step_type"], name: "index_cadence_steps_on_workspace_id_and_step_type"
    t.index ["workspace_id"], name: "index_cadence_steps_on_workspace_id"
  end

  create_table "cadence_versions", force: :cascade do |t|
    t.bigint "cadence_id", null: false
    t.bigint "workspace_id", null: false
    t.bigint "published_by_id", null: false
    t.integer "version_number", null: false
    t.jsonb "snapshot", default: {}, null: false
    t.datetime "published_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["cadence_id", "version_number"], name: "index_cadence_versions_on_cadence_id_and_version_number", unique: true
    t.index ["cadence_id"], name: "index_cadence_versions_on_cadence_id"
    t.index ["published_by_id"], name: "index_cadence_versions_on_published_by_id"
    t.index ["workspace_id", "published_at"], name: "index_cadence_versions_on_workspace_id_and_published_at"
    t.index ["workspace_id"], name: "index_cadence_versions_on_workspace_id"
  end

  create_table "cadences", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "created_by_id", null: false
    t.bigint "agent_id"
    t.string "name", null: false
    t.string "slug", null: false
    t.text "description"
    t.string "status", default: "draft", null: false
    t.string "trigger_type", default: "manual", null: false
    t.integer "published_version_number"
    t.datetime "published_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["agent_id"], name: "index_cadences_on_agent_id"
    t.index ["created_by_id"], name: "index_cadences_on_created_by_id"
    t.index ["workspace_id", "slug"], name: "index_cadences_on_workspace_id_and_slug", unique: true
    t.index ["workspace_id", "status"], name: "index_cadences_on_workspace_id_and_status"
    t.index ["workspace_id"], name: "index_cadences_on_workspace_id"
  end

  create_table "call_attempts", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "voice_operation_id", null: false
    t.string "public_id", null: false
    t.integer "attempt_number", null: false
    t.string "provider", null: false
    t.string "status", default: "created", null: false
    t.string "external_call_id"
    t.string "gateway_request_id", null: false
    t.datetime "dispatched_at"
    t.datetime "queued_at"
    t.datetime "ringing_at"
    t.datetime "answered_at"
    t.datetime "ended_at"
    t.integer "duration_seconds"
    t.integer "answered_duration_seconds"
    t.string "failure_code"
    t.text "failure_reason"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "contract_version", default: "2026-08-01", null: false
    t.index ["public_id"], name: "index_call_attempts_on_public_id", unique: true
    t.index ["voice_operation_id", "attempt_number"], name: "index_call_attempts_on_voice_operation_id_and_attempt_number", unique: true
    t.index ["voice_operation_id"], name: "index_call_attempts_on_voice_operation_id"
    t.index ["workspace_id", "gateway_request_id"], name: "index_call_attempts_on_workspace_id_and_gateway_request_id", unique: true
    t.index ["workspace_id", "provider", "external_call_id"], name: "index_call_attempts_on_provider_external_id", unique: true, where: "(external_call_id IS NOT NULL)"
    t.index ["workspace_id"], name: "index_call_attempts_on_workspace_id"
  end

  create_table "call_events", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "voice_operation_id", null: false
    t.bigint "call_attempt_id"
    t.string "event_id", null: false
    t.string "event_type", null: false
    t.string "source", null: false
    t.datetime "occurred_at", null: false
    t.datetime "received_at", null: false
    t.jsonb "payload", default: {}, null: false
    t.boolean "signature_validated", default: false, null: false
    t.string "processing_status", default: "pending", null: false
    t.datetime "processed_at"
    t.text "processing_error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["call_attempt_id", "occurred_at"], name: "index_call_events_on_call_attempt_id_and_occurred_at"
    t.index ["call_attempt_id"], name: "index_call_events_on_call_attempt_id"
    t.index ["voice_operation_id", "occurred_at"], name: "index_call_events_on_voice_operation_id_and_occurred_at"
    t.index ["voice_operation_id"], name: "index_call_events_on_voice_operation_id"
    t.index ["workspace_id", "event_id"], name: "index_call_events_on_workspace_id_and_event_id", unique: true
    t.index ["workspace_id"], name: "index_call_events_on_workspace_id"
  end

  create_table "call_outcomes", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "voice_operation_id", null: false
    t.bigint "call_attempt_id"
    t.string "classification", null: false
    t.string "identity_status", default: "not_determined", null: false
    t.text "summary"
    t.jsonb "collected_data", default: {}, null: false
    t.decimal "confidence", precision: 5, scale: 4
    t.boolean "needs_review", default: false, null: false
    t.string "next_action"
    t.datetime "recorded_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["call_attempt_id"], name: "index_call_outcomes_on_call_attempt_id"
    t.index ["voice_operation_id"], name: "index_call_outcomes_on_voice_operation_id", unique: true
    t.index ["workspace_id"], name: "index_call_outcomes_on_workspace_id"
  end

  create_table "campaign_contacts", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "campaign_id", null: false
    t.bigint "contact_id", null: false
    t.string "status", default: "pending", null: false
    t.integer "attempts_count", default: 0, null: false
    t.string "outcome"
    t.datetime "last_attempt_at"
    t.datetime "next_attempt_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["campaign_id", "contact_id"], name: "index_campaign_contacts_on_campaign_id_and_contact_id", unique: true
    t.index ["campaign_id"], name: "index_campaign_contacts_on_campaign_id"
    t.index ["contact_id"], name: "index_campaign_contacts_on_contact_id"
    t.index ["workspace_id", "next_attempt_at"], name: "index_campaign_contacts_on_workspace_id_and_next_attempt_at"
    t.index ["workspace_id", "status"], name: "index_campaign_contacts_on_workspace_id_and_status"
    t.index ["workspace_id"], name: "index_campaign_contacts_on_workspace_id"
  end

  create_table "campaigns", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "created_by_id", null: false
    t.bigint "agent_id"
    t.bigint "cadence_id"
    t.string "name", null: false
    t.string "slug", null: false
    t.text "description"
    t.string "status", default: "draft", null: false
    t.string "channel_mode", default: "voice", null: false
    t.string "timezone", default: "America/Bahia", null: false
    t.datetime "starts_at"
    t.datetime "ends_at"
    t.jsonb "settings", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["agent_id"], name: "index_campaigns_on_agent_id"
    t.index ["cadence_id"], name: "index_campaigns_on_cadence_id"
    t.index ["created_by_id"], name: "index_campaigns_on_created_by_id"
    t.index ["workspace_id", "slug"], name: "index_campaigns_on_workspace_id_and_slug", unique: true
    t.index ["workspace_id", "starts_at"], name: "index_campaigns_on_workspace_id_and_starts_at"
    t.index ["workspace_id", "status"], name: "index_campaigns_on_workspace_id_and_status"
    t.index ["workspace_id"], name: "index_campaigns_on_workspace_id"
  end

  create_table "contacts", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "created_by_id", null: false
    t.string "name", null: false
    t.string "phone_e164", null: false
    t.string "email"
    t.string "status", default: "active", null: false
    t.string "consent_status", default: "pending", null: false
    t.string "source"
    t.text "notes"
    t.jsonb "tags", default: [], null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "consented_at"
    t.datetime "last_contacted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_contacts_on_created_by_id"
    t.index ["workspace_id", "consent_status"], name: "index_contacts_on_workspace_id_and_consent_status"
    t.index ["workspace_id", "phone_e164"], name: "index_contacts_on_workspace_id_and_phone_e164", unique: true
    t.index ["workspace_id", "status"], name: "index_contacts_on_workspace_id_and_status"
    t.index ["workspace_id"], name: "index_contacts_on_workspace_id"
  end

  create_table "cost_entries", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "voice_operation_id", null: false
    t.bigint "call_attempt_id"
    t.string "provider", null: false
    t.string "kind", null: false
    t.decimal "amount", precision: 14, scale: 6, null: false
    t.string "currency", default: "BRL", null: false
    t.decimal "quantity", precision: 14, scale: 6, default: "1.0", null: false
    t.string "unit", default: "operation", null: false
    t.datetime "occurred_at", null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "call_event_id"
    t.index ["call_attempt_id"], name: "index_cost_entries_on_call_attempt_id"
    t.index ["call_event_id"], name: "index_cost_entries_on_call_event_id", unique: true
    t.index ["voice_operation_id", "occurred_at"], name: "index_cost_entries_on_voice_operation_id_and_occurred_at"
    t.index ["voice_operation_id"], name: "index_cost_entries_on_voice_operation_id"
    t.index ["workspace_id"], name: "index_cost_entries_on_workspace_id"
  end

  create_table "integration_deliveries", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "integration_installation_id", null: false
    t.bigint "voice_operation_id"
    t.string "public_id", null: false
    t.string "event_id", null: false
    t.string "event_type", null: false
    t.string "destination_url", null: false
    t.jsonb "payload", default: {}, null: false
    t.string "status", default: "pending", null: false
    t.integer "attempts", default: 0, null: false
    t.datetime "next_attempt_at"
    t.integer "response_status"
    t.text "response_body_excerpt"
    t.text "last_error"
    t.datetime "delivered_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["integration_installation_id", "event_id"], name: "index_integration_deliveries_on_event", unique: true
    t.index ["integration_installation_id"], name: "index_integration_deliveries_on_integration_installation_id"
    t.index ["public_id"], name: "index_integration_deliveries_on_public_id", unique: true
    t.index ["status", "next_attempt_at"], name: "index_integration_deliveries_on_status_and_next_attempt_at"
    t.index ["voice_operation_id"], name: "index_integration_deliveries_on_voice_operation_id"
    t.index ["workspace_id"], name: "index_integration_deliveries_on_workspace_id"
  end

  create_table "integration_installations", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "created_by_id"
    t.string "public_id", null: false
    t.string "name", null: false
    t.string "external_tenant_id", null: false
    t.string "status", default: "active", null: false
    t.string "callback_url", null: false
    t.text "signing_secret_ciphertext", null: false
    t.string "contract_version", default: "2026-08-01", null: false
    t.jsonb "allowed_purposes", default: [], null: false
    t.datetime "last_secret_rotated_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_integration_installations_on_created_by_id"
    t.index ["public_id"], name: "index_integration_installations_on_public_id", unique: true
    t.index ["workspace_id", "external_tenant_id"], name: "index_integrations_on_external_tenant", unique: true
    t.index ["workspace_id"], name: "index_integration_installations_on_workspace_id"
  end

  create_table "memberships", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "workspace_id", null: false
    t.string "role", default: "operator", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_memberships_on_user_id"
    t.index ["workspace_id", "user_id"], name: "index_memberships_on_workspace_id_and_user_id", unique: true
    t.index ["workspace_id"], name: "index_memberships_on_workspace_id"
  end

  create_table "operation_tasks", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "created_by_id", null: false
    t.bigint "assignee_id"
    t.string "title", null: false
    t.text "description"
    t.string "task_type", default: "manual", null: false
    t.string "status", default: "pending", null: false
    t.string "priority", default: "normal", null: false
    t.datetime "scheduled_at"
    t.datetime "due_at"
    t.datetime "started_at"
    t.datetime "completed_at"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["assignee_id"], name: "index_operation_tasks_on_assignee_id"
    t.index ["created_by_id"], name: "index_operation_tasks_on_created_by_id"
    t.index ["workspace_id", "priority"], name: "index_operation_tasks_on_workspace_id_and_priority"
    t.index ["workspace_id", "scheduled_at"], name: "index_operation_tasks_on_workspace_id_and_scheduled_at"
    t.index ["workspace_id", "status"], name: "index_operation_tasks_on_workspace_id_and_status"
    t.index ["workspace_id"], name: "index_operation_tasks_on_workspace_id"
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_sessions_on_created_at"
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "suppression_entries", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "contact_id"
    t.bigint "created_by_id"
    t.string "phone_e164", null: false
    t.string "channel", null: false
    t.string "purpose"
    t.string "source", null: false
    t.text "reason"
    t.datetime "starts_at", null: false
    t.datetime "ends_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["contact_id"], name: "index_suppression_entries_on_contact_id"
    t.index ["created_by_id"], name: "index_suppression_entries_on_created_by_id"
    t.index ["workspace_id", "ends_at"], name: "index_suppression_entries_on_workspace_id_and_ends_at"
    t.index ["workspace_id", "phone_e164", "channel", "purpose"], name: "index_suppressions_on_eligibility"
    t.index ["workspace_id"], name: "index_suppression_entries_on_workspace_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "name", null: false
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
  end

  create_table "voice_operations", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "contact_id"
    t.bigint "agent_version_id", null: false
    t.bigint "cadence_version_id"
    t.string "public_id", null: false
    t.string "external_reference", null: false
    t.string "idempotency_key", null: false
    t.string "request_fingerprint", null: false
    t.string "purpose", null: false
    t.string "status", default: "accepted", null: false
    t.string "phone_e164", null: false
    t.jsonb "contact_snapshot", default: {}, null: false
    t.jsonb "context_snapshot", default: {}, null: false
    t.jsonb "metadata", default: {}, null: false
    t.integer "current_step_position", default: 0, null: false
    t.datetime "scheduled_for"
    t.datetime "requested_at", null: false
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "canceled_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "integration_installation_id"
    t.index ["agent_version_id"], name: "index_voice_operations_on_agent_version_id"
    t.index ["cadence_version_id"], name: "index_voice_operations_on_cadence_version_id"
    t.index ["contact_id"], name: "index_voice_operations_on_contact_id"
    t.index ["integration_installation_id"], name: "index_voice_operations_on_integration_installation_id"
    t.index ["public_id"], name: "index_voice_operations_on_public_id", unique: true
    t.index ["workspace_id", "external_reference", "purpose"], name: "index_voice_operations_on_external_reference"
    t.index ["workspace_id", "idempotency_key"], name: "index_voice_operations_on_workspace_id_and_idempotency_key", unique: true
    t.index ["workspace_id", "status", "scheduled_for"], name: "idx_on_workspace_id_status_scheduled_for_31896017b0"
    t.index ["workspace_id"], name: "index_voice_operations_on_workspace_id"
  end

  create_table "workspaces", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_workspaces_on_slug", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "agent_versions", "agents"
  add_foreign_key "agent_versions", "users", column: "published_by_id"
  add_foreign_key "agent_versions", "workspaces"
  add_foreign_key "agents", "users", column: "created_by_id"
  add_foreign_key "agents", "workspaces"
  add_foreign_key "audit_events", "workspaces"
  add_foreign_key "cadence_actions", "voice_operations"
  add_foreign_key "cadence_actions", "workspaces"
  add_foreign_key "cadence_steps", "cadences"
  add_foreign_key "cadence_steps", "workspaces"
  add_foreign_key "cadence_versions", "cadences"
  add_foreign_key "cadence_versions", "users", column: "published_by_id"
  add_foreign_key "cadence_versions", "workspaces"
  add_foreign_key "cadences", "agents"
  add_foreign_key "cadences", "users", column: "created_by_id"
  add_foreign_key "cadences", "workspaces"
  add_foreign_key "call_attempts", "voice_operations"
  add_foreign_key "call_attempts", "workspaces"
  add_foreign_key "call_events", "call_attempts"
  add_foreign_key "call_events", "voice_operations"
  add_foreign_key "call_events", "workspaces"
  add_foreign_key "call_outcomes", "call_attempts"
  add_foreign_key "call_outcomes", "voice_operations"
  add_foreign_key "call_outcomes", "workspaces"
  add_foreign_key "campaign_contacts", "campaigns"
  add_foreign_key "campaign_contacts", "contacts"
  add_foreign_key "campaign_contacts", "workspaces"
  add_foreign_key "campaigns", "agents"
  add_foreign_key "campaigns", "cadences"
  add_foreign_key "campaigns", "users", column: "created_by_id"
  add_foreign_key "campaigns", "workspaces"
  add_foreign_key "contacts", "users", column: "created_by_id"
  add_foreign_key "contacts", "workspaces"
  add_foreign_key "cost_entries", "call_attempts"
  add_foreign_key "cost_entries", "call_events"
  add_foreign_key "cost_entries", "voice_operations"
  add_foreign_key "cost_entries", "workspaces"
  add_foreign_key "integration_deliveries", "integration_installations"
  add_foreign_key "integration_deliveries", "voice_operations"
  add_foreign_key "integration_deliveries", "workspaces"
  add_foreign_key "integration_installations", "users", column: "created_by_id"
  add_foreign_key "integration_installations", "workspaces"
  add_foreign_key "memberships", "users"
  add_foreign_key "memberships", "workspaces"
  add_foreign_key "operation_tasks", "users", column: "assignee_id"
  add_foreign_key "operation_tasks", "users", column: "created_by_id"
  add_foreign_key "operation_tasks", "workspaces"
  add_foreign_key "sessions", "users"
  add_foreign_key "suppression_entries", "contacts"
  add_foreign_key "suppression_entries", "users", column: "created_by_id"
  add_foreign_key "suppression_entries", "workspaces"
  add_foreign_key "voice_operations", "agent_versions"
  add_foreign_key "voice_operations", "cadence_versions"
  add_foreign_key "voice_operations", "contacts"
  add_foreign_key "voice_operations", "integration_installations"
  add_foreign_key "voice_operations", "workspaces"
end

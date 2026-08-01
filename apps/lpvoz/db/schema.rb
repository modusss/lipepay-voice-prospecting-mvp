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

ActiveRecord::Schema[8.0].define(version: 2026_08_01_123000) do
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

  create_table "users", force: :cascade do |t|
    t.string "name", null: false
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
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
  add_foreign_key "cadence_steps", "cadences"
  add_foreign_key "cadence_steps", "workspaces"
  add_foreign_key "cadence_versions", "cadences"
  add_foreign_key "cadence_versions", "users", column: "published_by_id"
  add_foreign_key "cadence_versions", "workspaces"
  add_foreign_key "cadences", "agents"
  add_foreign_key "cadences", "users", column: "created_by_id"
  add_foreign_key "cadences", "workspaces"
  add_foreign_key "campaign_contacts", "campaigns"
  add_foreign_key "campaign_contacts", "contacts"
  add_foreign_key "campaign_contacts", "workspaces"
  add_foreign_key "campaigns", "agents"
  add_foreign_key "campaigns", "cadences"
  add_foreign_key "campaigns", "users", column: "created_by_id"
  add_foreign_key "campaigns", "workspaces"
  add_foreign_key "contacts", "users", column: "created_by_id"
  add_foreign_key "contacts", "workspaces"
  add_foreign_key "memberships", "users"
  add_foreign_key "memberships", "workspaces"
  add_foreign_key "operation_tasks", "users", column: "assignee_id"
  add_foreign_key "operation_tasks", "users", column: "created_by_id"
  add_foreign_key "operation_tasks", "workspaces"
  add_foreign_key "sessions", "users"
end

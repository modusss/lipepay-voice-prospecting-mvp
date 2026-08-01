class CreateContactsAndCampaigns < ActiveRecord::Migration[8.0]
  def change
    create_table :contacts do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.string :name, null: false
      t.string :phone_e164, null: false
      t.string :email
      t.string :status, null: false, default: "active"
      t.string :consent_status, null: false, default: "pending"
      t.string :source
      t.text :notes
      t.jsonb :tags, null: false, default: []
      t.jsonb :metadata, null: false, default: {}
      t.datetime :consented_at
      t.datetime :last_contacted_at
      t.timestamps
    end

    add_index :contacts, %i[workspace_id phone_e164], unique: true
    add_index :contacts, %i[workspace_id status]
    add_index :contacts, %i[workspace_id consent_status]

    create_table :campaigns do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.references :agent, foreign_key: true
      t.references :cadence, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.text :description
      t.string :status, null: false, default: "draft"
      t.string :channel_mode, null: false, default: "voice"
      t.string :timezone, null: false, default: "America/Bahia"
      t.datetime :starts_at
      t.datetime :ends_at
      t.jsonb :settings, null: false, default: {}
      t.timestamps
    end

    add_index :campaigns, %i[workspace_id slug], unique: true
    add_index :campaigns, %i[workspace_id status]
    add_index :campaigns, %i[workspace_id starts_at]

    create_table :campaign_contacts do |t|
      t.references :workspace, null: false, foreign_key: true
      t.references :campaign, null: false, foreign_key: true
      t.references :contact, null: false, foreign_key: true
      t.string :status, null: false, default: "pending"
      t.integer :attempts_count, null: false, default: 0
      t.string :outcome
      t.datetime :last_attempt_at
      t.datetime :next_attempt_at
      t.timestamps
    end

    add_index :campaign_contacts, %i[campaign_id contact_id], unique: true
    add_index :campaign_contacts, %i[workspace_id status]
    add_index :campaign_contacts, %i[workspace_id next_attempt_at]
  end
end

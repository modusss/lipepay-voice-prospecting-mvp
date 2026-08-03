class VersionCallAttemptContract < ActiveRecord::Migration[8.0]
  def change
    add_column :call_attempts, :contract_version, :string, null: false, default: "2026-08-01"
  end
end

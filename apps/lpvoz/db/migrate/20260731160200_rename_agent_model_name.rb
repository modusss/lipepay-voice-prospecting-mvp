class RenameAgentModelName < ActiveRecord::Migration[8.0]
  def change
    rename_column :agents, :model_name, :llm_model
  end
end

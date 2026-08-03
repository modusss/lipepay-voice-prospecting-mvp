class LinkCostEntriesToEvents < ActiveRecord::Migration[8.0]
  def change
    add_reference :cost_entries, :call_event, null: true, foreign_key: true, index: { unique: true }
  end
end

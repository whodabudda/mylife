# Story 1.4: where each entry came from, and the provider's key for it, so a
# re-sync updates an entry instead of adding a duplicate. Existing rows become
# "manual". Manual entries have no external_id; MySQL treats NULLs as distinct
# in a unique index, so they never collide.
class AddSourceAndExternalIdToDuserMetrics < ActiveRecord::Migration[7.2]
  def change
    add_column :duser_metrics, :source, :string, null: false, default: "manual"
    add_column :duser_metrics, :external_id, :string
    add_index :duser_metrics, [:duser_id, :metric_id, :source, :external_id],
              unique: true, name: "index_duser_metrics_on_source_key"
  end
end

# Links a user's metric to the catalog metric it tracks, so imports can find
# where to save a value even if the user renames the metric. NULL for the
# user's own (non-catalog) metrics and after they stop tracking.
class AddCatalogMetricToMetrics < ActiveRecord::Migration[7.2]
  def change
    add_reference :metrics, :catalog_metric, null: true, foreign_key: true, index: false
    # One tracked metric per user per catalog metric (MySQL allows many NULLs).
    add_index :metrics, [:duser_id, :catalog_metric_id], unique: true,
              name: "index_metrics_on_duser_and_catalog_metric"
  end
end

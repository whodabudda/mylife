# Story 1.3: entries need decimals (weight 182.4, HRV 41.7 ms, GMI 6.4 %).
# Existing integer values are unchanged (7 becomes 7.000).
# The down migration is lossy: fractions are rounded by MySQL.
class ChangeDuserMetricsValueToDecimal < ActiveRecord::Migration[7.2]
  def up
    change_column :duser_metrics, :value, :decimal, precision: 10, scale: 3, null: false
  end

  def down
    change_column :duser_metrics, :value, :integer, null: false
  end
end

# Catalog of supported measuring devices and the metrics each one can supply.
# Rows here are system-wide set-up data (seeded from db/seeds/devices/).
# A user's own `metrics` row is created only when they choose to track a
# device metric in Settings.
class CreateDevicesAndDeviceMetrics < ActiveRecord::Migration[7.2]
  def change
    create_table :devices do |t|
      t.string  :key,            null: false              # stable identifier, e.g. "kardia_6l"
      t.string  :name,           null: false              # shown to users
      t.string  :manufacturer
      t.string  :import_method,  null: false              # "pdf_upload", "health_connect", "oauth", ...
      t.boolean :premium,        null: false, default: false
      t.boolean :active,         null: false, default: true
      t.timestamps
    end
    add_index :devices, :key, unique: true

    create_table :device_metrics do |t|
      t.references :device, null: false, foreign_key: true
      t.string  :key,          null: false                # stable catalog key, matches the extractor output
      t.string  :name,         null: false                # default name for the user's metric
      t.string  :description
      t.references :unit,   null: false, foreign_key: true
      t.string  :series_type,  null: false, default: "metric", limit: 45
      t.boolean :experimental, null: false, default: false
      t.integer :position,     null: false, default: 0    # display order in Settings
      t.timestamps
    end
    add_index :device_metrics, [:device_id, :key], unique: true
    add_index :device_metrics, [:device_id, :name], unique: true
  end
end

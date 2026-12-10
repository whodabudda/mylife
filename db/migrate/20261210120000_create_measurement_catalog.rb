# System-wide catalog of what can be measured, the summary metrics computed
# from each kind of measurement, and the devices that supply them.
#
#   measurement_types  what was measured ("ecg", "glucose")
#   catalog_metrics    summary numbers computed from a measurement type,
#                      device-independent ("ecg" + "qrs_ms" => "ecg.qrs_ms")
#   devices            who produced the data; mostly a label plus how it arrives
#   device_measurement_types  which measurement types a device supplies
#
# Any device supplying a measurement type gets all of that type's catalog
# metrics, so a new CGM needs a device row and a connector, not new metrics.
# Rows are set-up data, seeded by `rails catalog:seed` (db/seeds/catalog/,
# db/seeds/devices/). A user's own `metrics` row is created only when they
# choose to track a catalog metric.
class CreateMeasurementCatalog < ActiveRecord::Migration[7.2]
  def change
    create_table :measurement_types do |t|
      t.string :key,         null: false               # stable, e.g. "ecg", "glucose"
      t.string :name,        null: false
      t.string :aggregation, null: false               # "per_recording" or "daily"
      t.string :description
      t.timestamps
    end
    add_index :measurement_types, :key, unique: true

    create_table :catalog_metrics do |t|
      t.references :measurement_type, null: false, foreign_key: true
      t.string  :key,          null: false             # e.g. "qrs_ms"; full key "ecg.qrs_ms"
      t.string  :name,         null: false             # default name for the user's metric
      t.string  :description
      t.references :unit,      null: false, foreign_key: true
      t.string  :series_type,  null: false, default: "metric", limit: 45
      t.boolean :experimental, null: false, default: false
      t.integer :position,     null: false, default: 0 # display order in Settings
      t.timestamps
    end
    add_index :catalog_metrics, [:measurement_type_id, :key], unique: true
    add_index :catalog_metrics, :name, unique: true    # becomes the user's metric name

    create_table :devices do |t|
      t.string  :key,           null: false            # stable, e.g. "kardia_6l"
      t.string  :name,          null: false            # shown to users
      t.string  :manufacturer
      t.string  :import_method, null: false            # "pdf_upload", "csv_upload", "health_connect", "vendor_oauth"
      t.boolean :premium,       null: false, default: false
      t.boolean :verified,      null: false, default: true  # false when created automatically from unknown data
      t.boolean :active,        null: false, default: true
      t.timestamps
    end
    add_index :devices, :key, unique: true

    create_table :device_measurement_types do |t|
      t.references :device,           null: false, foreign_key: true
      t.references :measurement_type, null: false, foreign_key: true
      t.timestamps
    end
    add_index :device_measurement_types, [:device_id, :measurement_type_id],
              unique: true, name: "index_device_measurement_types_unique"
  end
end

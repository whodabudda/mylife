# A measuring device or source app (system set-up data; see db/seeds/devices/).
# It supplies one or more measurement types and gets all of their catalog
# metrics. Devices found in incoming data but not yet reviewed are
# `verified: false`.
class Device < ActiveRecord::Base
  # How the data reaches My Life, with the label shown in Settings.
  IMPORT_METHODS = {
    "pdf_upload"     => "PDF upload",
    "csv_upload"     => "File upload (CSV)",
    "health_connect" => "Health Connect (Android)",
    "vendor_oauth"   => "Connect your account",
  }.freeze

  has_many :device_measurement_types, dependent: :destroy
  has_many :measurement_types, through: :device_measurement_types
  has_many :catalog_metrics, through: :measurement_types

  validates :key, presence: true, uniqueness: true
  validates :name, presence: true
  validates :import_method, inclusion: { in: IMPORT_METHODS.keys }

  scope :active, -> { where(active: true) }

  def import_method_label
    IMPORT_METHODS.fetch(import_method, import_method)
  end
end

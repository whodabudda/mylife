# A measuring device or source app (system set-up data; see db/seeds/devices/).
# It supplies one or more measurement types and gets all of their catalog
# metrics. Devices found in incoming data but not yet reviewed are
# `verified: false`.
class Device < ActiveRecord::Base
  IMPORT_METHODS = %w(pdf_upload csv_upload health_connect vendor_oauth).freeze

  has_many :device_measurement_types, dependent: :destroy
  has_many :measurement_types, through: :device_measurement_types
  has_many :catalog_metrics, through: :measurement_types

  validates :key, presence: true, uniqueness: true
  validates :name, presence: true
  validates :import_method, inclusion: { in: IMPORT_METHODS }

  scope :active, -> { where(active: true) }
end

# What was measured, e.g. an EKG recording or a continuous glucose stream.
# System set-up data; see db/seeds/catalog/.
class MeasurementType < ActiveRecord::Base
  AGGREGATIONS = %w(per_recording daily).freeze

  has_many :catalog_metrics, -> { order(:position) }, dependent: :destroy
  has_many :device_measurement_types, dependent: :destroy
  has_many :devices, through: :device_measurement_types

  validates :key, presence: true, uniqueness: true,
                  format: { with: /\A[a-z][a-z0-9_]*\z/ }
  validates :name, presence: true
  validates :aggregation, inclusion: { in: AGGREGATIONS }
end

# One metric a device can supply, identified by a stable catalog key that
# matches the extractor's output (e.g. "qrs_ms"). A user's Metric is created
# from this when they choose to track it.
class DeviceMetric < ActiveRecord::Base
  belongs_to :device
  belongs_to :unit

  validates :key, presence: true, uniqueness: { scope: :device_id }
  validates :name, presence: true, uniqueness: { scope: :device_id }
  validates :series_type, presence: true, inclusion: { in: %w(metric event) }
end

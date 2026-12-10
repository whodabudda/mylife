# One summary number computed from a measurement type, the same for every
# device that supplies that type. Its key matches the extractor or summary
# calculator output (e.g. "qrs_ms"); full_key adds the type ("ecg.qrs_ms").
# A user's Metric is created from this when they choose to track it.
class CatalogMetric < ActiveRecord::Base
  belongs_to :measurement_type
  belongs_to :unit
  # Users' metrics that track this one; unlinked (not deleted) if it goes.
  has_many :metrics, dependent: :nullify

  validates :key, presence: true, uniqueness: { scope: :measurement_type_id },
                  format: { with: /\A[a-z][a-z0-9_]*\z/ }
  validates :name, presence: true, uniqueness: true
  validates :series_type, presence: true, inclusion: { in: %w(metric event) }

  # Looks up "ecg.qrs_ms".
  def self.find_by_full_key(full_key)
    type_key, key = full_key.to_s.split(".", 2)
    joins(:measurement_type).find_by(measurement_types: { key: type_key }, key: key)
  end

  def full_key
    "#{measurement_type.key}.#{key}"
  end
end
